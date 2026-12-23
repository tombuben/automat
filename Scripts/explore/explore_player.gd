extends Node3D
## PROTOTYPE. Moves the world view's camera one cell or one quarter turn at a time.
## W / S or up / down = step, A / D or left / right = turn, Q / E = sidestep.

enum Move { FORWARD, BACK, TURN_LEFT, TURN_RIGHT, STEP_LEFT, STEP_RIGHT }

@export var level : Node3D
@export var dialogue : Node
## Seconds per step. 0 = jump straight to the next spot, like an old adventure game.
@export var step_time := 0.38
## Seconds per quarter turn. 0 = cut.
@export var turn_time := 0.3
## How much the view bobs on each step. 0 = glide.
@export var step_bob := 0.07

var cell : Vector2i
## 0 = north, 1 = east, 2 = south, 3 = west.
var facing := 0
var moving := false
var moves_made := 0

@onready var eye_height := position.y


func _ready() -> void:
	cell = level.start_cell
	_apply_spot(level.cell_to_world(cell), 0.0)


func _process(_delta : float) -> void:
	if not can_move():
		return
	if _held(&"move_up", KEY_UP):
		move(Move.FORWARD)
	elif _held(&"move_down", KEY_DOWN):
		move(Move.BACK)
	elif _held(&"move_left", KEY_LEFT):
		move(Move.TURN_LEFT)
	elif _held(&"move_right", KEY_RIGHT):
		move(Move.TURN_RIGHT)
	elif Input.is_physical_key_pressed(KEY_Q):
		move(Move.STEP_LEFT)
	elif Input.is_physical_key_pressed(KEY_E):
		move(Move.STEP_RIGHT)


func _held(action : StringName, key : Key) -> bool:
	return Input.is_action_pressed(action) or Input.is_physical_key_pressed(key)


## No walking while talking, dragging, charging, or while a thrown item is in the air.
func can_move() -> bool:
	var view := GlobalManager.world_view
	var cursor := GlobalManager.cursor_body
	return not (moving or dialogue.in_conversation or cursor.in_dialogue or cursor.dragging or view.charging or view.throw_in_flight)


func direction(quarter_turns := 0) -> Vector2i:
	return level.DIRECTIONS[posmod(facing + quarter_turns, 4)]


## The character right in front of the player, or null.
func person_in_front() -> RandomPerson:
	return null if moving else level.person_at(cell + direction())


func can_step(quarter_turns := 0) -> bool:
	return level.can_walk_to(cell + direction(quarter_turns))


func move(what : Move) -> void:
	if not can_move():
		return
	match what:
		Move.FORWARD: _step(direction())
		Move.BACK: _step(direction(2))
		Move.STEP_LEFT: _step(direction(-1))
		Move.STEP_RIGHT: _step(direction(1))
		Move.TURN_LEFT: _turn(-1)
		Move.TURN_RIGHT: _turn(1)


func _step(toward : Vector2i) -> void:
	var from := position
	if not level.can_walk_to(cell + toward):
		# Bump: lean in and come back.
		var lean := from + Vector3(toward.x, 0, toward.y) * 0.25
		await _animate(0.2, func(t : float): position = from.lerp(lean, sin(t * PI)))
		return
	cell += toward
	_moved_on()
	var to := _spot(level.cell_to_world(cell))
	await _animate(step_time, func(t : float):
		position = from.lerp(to, ease(t, -1.6)) + Vector3.UP * sin(t * TAU) * step_bob * -1.0)


func _turn(quarter_turns : int) -> void:
	facing = posmod(facing + quarter_turns, 4)
	_moved_on()
	var from := rotation.y
	var to := from - quarter_turns * PI / 2.0
	await _animate(turn_time, func(t : float): rotation.y = lerpf(from, to, ease(t, -1.8)))
	# Exactly on the quarter turn, so small errors never add up.
	rotation.y = -facing * PI / 2.0


func _moved_on() -> void:
	moves_made += 1
	dialogue.walk_off()


func _animate(time : float, apply : Callable) -> void:
	moving = true
	if time > 0.0:
		var tween := create_tween()
		tween.tween_method(apply, 0.0, 1.0, time)
		await tween.finished
	else:
		apply.call(1.0)
		# So a held key doesn't fly through the whole map.
		await get_tree().create_timer(0.2).timeout
	moving = false


func _spot(at : Vector3) -> Vector3:
	return Vector3(at.x, eye_height, at.z)


func _apply_spot(at : Vector3, yaw : float) -> void:
	position = _spot(at)
	rotation.y = yaw
