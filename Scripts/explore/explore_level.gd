extends Node3D
## PROTOTYPE. Builds a small walkable office from a text map and puts the characters in it.
##
## # = wall, . = floor, @ = where the player starts, letters = characters (see `people`).
## A character faces the open cell next to them, so give each one a dead end.

@export_multiline var map := """#########
####B####
#P.....M#
##.###.##
#S.....D#
####.####
####@####
#########"""
## Which character node each letter in the map stands for.
@export var people : Dictionary[String, NodePath] = {}
## Not there at first; they show up when everybody else is done.
@export var arrives_last : Array[String] = ["B"]

@export_group("Size")
@export var cell_size := 5.0
@export var wall_height := 5.0
@export var floor_y := -0.37
## How far characters stand towards the player from the middle of their cell.
@export var character_forward := 1.6

@export_group("Look")
@export var wall_texture : Texture2D
@export var desk_textures : Array[Texture2D] = []
@export var wall_color := Color(0.62, 0.66, 0.85)
@export var side_wall_color := Color(0.4, 0.43, 0.58)
@export var floor_color := Color(0.17, 0.17, 0.215)
@export var ceiling_color := Color(0.04, 0.045, 0.06)
@export var desk_color := Color(0.55, 0.55, 0.55)

const DIRECTIONS : Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const LINE_WIDTH := 0.12

var start_cell := Vector2i.ZERO
var rows : PackedStringArray
## Characters that can be talked to right now, by cell.
var person_cells : Dictionary[Vector2i, RandomPerson] = {}
## Characters that haven't arrived yet, by cell.
var waiting_cells : Dictionary[Vector2i, RandomPerson] = {}
var body : StaticBody3D


func _ready() -> void:
	rows = map.strip_edges().split("\n")
	body = StaticBody3D.new()
	add_child(body)
	for y in rows.size():
		for x in rows[y].length():
			var cell := Vector2i(x, y)
			var letter := rows[y][x]
			if letter == "#":
				_build_wall_collider(cell)
				continue
			_build_cell(cell)
			if letter == "@":
				start_cell = cell
			elif people.has(letter):
				_place_person(letter, cell)
	_build_corner_lines()
	_build_floor_and_ceiling_colliders()


# -----------------------------
# QUESTIONS
# -----------------------------
func letter_at(cell : Vector2i) -> String:
	if cell.y < 0 or cell.y >= rows.size() or cell.x < 0 or cell.x >= rows[cell.y].length():
		return "#"
	return rows[cell.y][cell.x]


## Characters' cells stay closed after they leave, so nobody walks behind their desk.
func can_walk_to(cell : Vector2i) -> bool:
	return letter_at(cell) in [".", "@"]


func person_at(cell : Vector2i) -> RandomPerson:
	return person_cells.get(cell)


func cell_to_world(cell : Vector2i) -> Vector3:
	var center := Vector2(rows[0].length() - 1, rows.size() - 1) / 2.0
	return Vector3((cell.x - center.x) * cell_size, 0.0, (cell.y - center.y) * cell_size)


func has_person(person_name : String) -> bool:
	for person in person_cells.values() + waiting_cells.values():
		if person.person_name == person_name:
			return true
	return false


# -----------------------------
# CHARACTERS
# -----------------------------
func _place_person(letter : String, cell : Vector2i) -> void:
	var person := get_node(people[letter]) as RandomPerson
	var toward := Vector2i.DOWN
	for direction in DIRECTIONS:
		if can_walk_to(cell + direction):
			toward = direction
			break
	var forward := Vector3(toward.x, 0.0, toward.y)
	var spot := cell_to_world(cell) + forward * character_forward
	person.global_position = Vector3(spot.x, person.global_position.y, spot.z)
	person.rotation.y = atan2(forward.x, forward.z)
	_build_desks(cell, forward)
	if letter in arrives_last:
		waiting_cells[cell] = person
		_set_present(person, false)
	else:
		person_cells[cell] = person


func _set_present(person : RandomPerson, present : bool) -> void:
	person.visible = present
	person.rigidbody.process_mode = Node.PROCESS_MODE_INHERIT if present else Node.PROCESS_MODE_DISABLED


## Brings in the characters that arrive last. Returns whether anyone came.
func bring_in_last() -> bool:
	if waiting_cells.is_empty():
		return false
	for cell in waiting_cells:
		person_cells[cell] = waiting_cells[cell]
		_set_present(waiting_cells[cell], true)
	waiting_cells.clear()
	return true


## The character slides off sideways, behind the wall.
func walk_away(person_name : String, time : float) -> void:
	for cell in person_cells.keys():
		var person := person_cells[cell]
		if person.person_name != person_name:
			continue
		person_cells.erase(cell)
		var tween := person.create_tween()
		tween.tween_property(person, "global_position", person.global_position - person.global_basis.x * cell_size, time)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tween.tween_callback(_set_present.bind(person, false))
		return


# -----------------------------
# BUILDING
# -----------------------------
func _build_cell(cell : Vector2i) -> void:
	var center := cell_to_world(cell)
	# A little smaller than the cell, so the dark gaps read as floor tiles.
	_add_quad(Vector2.ONE * (cell_size - 0.07), center + Vector3.UP * (floor_y + 0.005), Vector3(-PI / 2, 0, 0), floor_color)
	_add_quad(Vector2.ONE * cell_size, center + Vector3.UP * floor_y, Vector3(-PI / 2, 0, 0), Color.BLACK)
	_add_quad(Vector2.ONE * cell_size, center + Vector3.UP * (floor_y + wall_height), Vector3(PI / 2, 0, 0), ceiling_color)

	for direction in DIRECTIONS:
		if letter_at(cell + direction) != "#":
			continue
		var outward := Vector3(direction.x, 0, direction.y)
		var at := center + outward * cell_size / 2.0
		var turn := Vector3(0, atan2(-outward.x, -outward.z), 0)
		var color := wall_color if direction.x == 0 else side_wall_color
		_add_quad(Vector2(cell_size, wall_height), at + Vector3.UP * (floor_y + wall_height / 2.0), turn, color, wall_texture)
		_add_quad(Vector2(cell_size, LINE_WIDTH), at - outward * 0.01 + Vector3.UP * (floor_y + LINE_WIDTH / 2.0), turn, Color.BLACK)


## Thick black outlines wherever a wall starts, ends or turns.
func _build_corner_lines() -> void:
	for y in range(1, rows.size()):
		for x in range(1, rows[0].length()):
			var a := letter_at(Vector2i(x - 1, y - 1)) == "#"
			var b := letter_at(Vector2i(x, y - 1)) == "#"
			var c := letter_at(Vector2i(x - 1, y)) == "#"
			var d := letter_at(Vector2i(x, y)) == "#"
			if (a == b and c == d) or (a == c and b == d):
				continue
			var line := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(LINE_WIDTH, wall_height, LINE_WIDTH)
			line.mesh = box
			line.material_override = _material(Color.BLACK)
			line.position = (cell_to_world(Vector2i(x - 1, y - 1)) + cell_to_world(Vector2i(x, y))) / 2.0 + Vector3.UP * (floor_y + wall_height / 2.0)
			add_child(line)


func _build_desks(cell : Vector2i, forward : Vector3) -> void:
	if desk_textures.is_empty():
		return
	for side : float in [-1.0, 1.0]:
		var desk := Sprite3D.new()
		desk.texture = desk_textures[(cell.x + cell.y + int(side)) % desk_textures.size()]
		desk.flip_h = side > 0.0
		desk.modulate = desk_color
		desk.scale = Vector3.ONE * 0.45
		desk.rotation.y = atan2(forward.x, forward.z)
		var right := Vector3(forward.z, 0, -forward.x)
		desk.position = cell_to_world(cell) + right * side * 1.45 + forward * 0.6 + Vector3.UP * (floor_y + 0.9)
		add_child(desk)


func _add_quad(size : Vector2, at : Vector3, turn : Vector3, color : Color, texture : Texture2D = null) -> void:
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	quad.mesh = mesh
	quad.material_override = _material(color, texture)
	quad.position = at
	quad.rotation = turn
	add_child(quad)


var _materials := {}

func _material(color : Color, texture : Texture2D = null) -> StandardMaterial3D:
	var key := [color, texture]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = color
		if texture:
			material.albedo_texture = texture
			# Only the middle of the picture, without its rounded see-through edges.
			material.uv1_offset = Vector3(0.14, 0.08, 0)
			material.uv1_scale = Vector3(0.72, 0.84, 1)
		_materials[key] = material
	return _materials[key]


func _build_wall_collider(cell : Vector2i) -> void:
	_add_box(Vector3(cell_size, wall_height, cell_size), cell_to_world(cell) + Vector3.UP * (floor_y + wall_height / 2.0))


func _build_floor_and_ceiling_colliders() -> void:
	var size := Vector3(rows[0].length() * cell_size, 1.0, rows.size() * cell_size)
	_add_box(size, Vector3.UP * (floor_y - 0.5))
	_add_box(size, Vector3.UP * (floor_y + wall_height + 0.5))


func _add_box(size : Vector3, at : Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	body.add_child(shape)
