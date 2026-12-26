extends Control
## PROTOTYPE. The map: slides in from the right while the map item is in the hands, squeezing the
## world view, and takes the automat to another place with a fade to black.

const MapLocation := preload("res://Scripts/map_travel/map_location.gd")

@export var dialogue : Node
@export var view_container : SubViewportContainer
## Its children are the places.
@export var locations : Node
@export var scenery : Node3D
@export var start_location : MapLocation
## Shown over the head of someone who can be talked to.
@export var talk_bubble : AnimatedSprite3D
@export var map_item_name := "map"

@export_group("Timing")
@export var slide_time := 0.35
@export var fade_out_time := 0.4
## How long it stays black.
@export var black_time := 0.25
@export var fade_in_time := 0.5
@export var message_time := 2.5

@export_group("Texts")
@export var rude_message := "(It would be rude to open the map while talking)"

@export_group("Talk bubble")
@export var bubble_gap := 0.05
@export var bubble_hover_scale := 1.12

@onready var panel : Control = $MapPanel
@onready var points : Control = $MapPanel/Frame/Points
@onready var fade : ColorRect = $Fade
@onready var message : Label = $Message
@onready var talk_button : Button = $TalkButton

var current : MapLocation
## Places the automat has been to.
var visited : Array[MapLocation] = []
var travelling := false
## 0 = closed, 1 = open.
var open_amount := 0.0
var was_rude := false
var view_right_edge : float
var bubble_scale : Vector3
## Every picture and block of the room with its own colour, so tints never pile up.
var scenery_colors := {}
var scenery_visible := {}
var scenery_position : Vector3
var message_tween : Tween


func _ready() -> void:
	view_right_edge = view_container.offset_right
	bubble_scale = talk_bubble.scale
	talk_bubble.visible = false
	fade.color.a = 0.0
	message.modulate.a = 0.0
	view_container.resized.connect(func(): GlobalManager.world_view._set_ui_size())
	talk_button.pressed.connect(_on_talk_pressed)
	points.picked.connect(travel_to)

	_remember_scenery()
	_arrive_at.call_deferred(start_location)
	_place_panel()


func _process(delta : float) -> void:
	var has_map := has_map_in_hands()
	var is_rude : bool = has_map and dialogue.in_interaction()
	if is_rude and not was_rude:
		show_message(rude_message, true)
	elif was_rude and not is_rude and message.text == rude_message:
		hide_message()
	was_rude = is_rude

	var target := 1.0 if is_map_allowed() else 0.0
	if open_amount != target:
		open_amount = move_toward(open_amount, target, delta / maxf(slide_time, 0.001))
		_place_panel()
	_hide_aim_boxes(target > 0.0)
	_update_talk_bubble()


# -----------------------------
# QUESTIONS
# -----------------------------
func has_map_in_hands() -> bool:
	var item := GlobalManager.world_view.loaded_item
	return item != null and item.item_name == map_item_name


func is_map_allowed() -> bool:
	return has_map_in_hands() and not travelling and not dialogue.in_interaction()


func is_open(location : MapLocation) -> bool:
	return location.opens_after.all(dialogue.is_finished)


func is_someone_at(location : MapLocation) -> bool:
	return location.character != null and not dialogue.is_finished(location.character.person_name)


## Not visited yet, or someone there still has something to say.
func has_something_new(location : MapLocation) -> bool:
	return location not in visited or is_someone_at(location)


func get_locations() -> Array[MapLocation]:
	var found : Array[MapLocation] = []
	for child in locations.get_children():
		if child is MapLocation:
			found.append(child)
	return found


# -----------------------------
# PANEL
# -----------------------------
func _place_panel() -> void:
	var slide := ease(open_amount, -2.0)
	panel.visible = open_amount > 0.0
	panel.position.x = size.x - panel.size.x * slide
	view_container.offset_right = view_right_edge - panel.size.x * slide


## The aim frame's boxes don't fit next to the map. They come back while charging a throw.
func _hide_aim_boxes(map_open : bool) -> void:
	var aim_frame := GlobalManager.world_view.get_viewport().get_node_or_null("AimFrame")
	if aim_frame == null:
		return
	var show_boxes : bool = not map_open or GlobalManager.world_view.charging
	for part in ["Corners", "ChargeBar"]:
		aim_frame.get_node(part).modulate.a = 1.0 if show_boxes else 0.0
	for part in ["SerialBox", "SideBox", "RotationBox", "StatusBox", "BottomBox"]:
		var box := aim_frame.get_node_or_null(part) as CanvasItem
		if box:
			box.modulate.a = 0.0 if map_open else 1.0


## stay = until hide_message, otherwise it fades by itself.
func show_message(text : String, stay := false) -> void:
	message.text = text
	if message_tween:
		message_tween.kill()
	message_tween = create_tween()
	message_tween.tween_property(message, "modulate:a", 1.0, 0.15)
	if not stay:
		message_tween.tween_interval(message_time)
		message_tween.tween_property(message, "modulate:a", 0.0, 0.4)


func hide_message() -> void:
	if message_tween:
		message_tween.kill()
	message_tween = create_tween()
	message_tween.tween_property(message, "modulate:a", 0.0, 0.4)


# -----------------------------
# TRAVEL
# -----------------------------
func travel_to(location : MapLocation) -> void:
	if location == current or not is_map_allowed() or not is_open(location):
		return
	travelling = true
	# Blocks clicks on the view until we're there.
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	GlobalManager.world_view.cancel_shot()

	var tween := create_tween()
	tween.tween_property(fade, "color:a", 1.0, fade_out_time)
	tween.tween_interval(black_time / 2.0)
	tween.tween_callback(_arrive_at.bind(location))
	tween.tween_interval(black_time / 2.0)
	tween.tween_property(fade, "color:a", 0.0, fade_in_time)
	await tween.finished

	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	travelling = false


func _arrive_at(location : MapLocation) -> void:
	current = location
	if location not in visited:
		visited.append(location)
	# Items lying on the floor stay behind.
	for child in GlobalManager.world_view.get_parent().get_children():
		if child is RandomItem:
			child.queue_free()
	for each in get_locations():
		if each.character:
			_set_present(each.character, false)
	_dress_room(location)
	if is_someone_at(location):
		location.character.position = location.stand_at
		_set_present(location.character, true)
		_place_bubble(location.character)
	points.queue_redraw_all()


func _set_present(person : RandomPerson, present : bool) -> void:
	person.visible = present
	person.rigidbody.process_mode = Node.PROCESS_MODE_INHERIT if present else Node.PROCESS_MODE_DISABLED


# -----------------------------
# ROOMS
# -----------------------------
func _remember_scenery() -> void:
	scenery_position = scenery.position
	for part in scenery.find_children("*", "Node3D", true, false):
		scenery_visible[part] = part.visible
		if part is SpriteBase3D:
			scenery_colors[part] = part.modulate
		elif part is MeshInstance3D:
			part.material_override = part.mesh.surface_get_material(0).duplicate()
			scenery_colors[part] = part.material_override.albedo_color


func _dress_room(location : MapLocation) -> void:
	for part in scenery_visible:
		part.visible = scenery_visible[part] and part not in location.hidden_scenery
	for part in scenery_colors:
		var color : Color = scenery_colors[part] * location.tint
		if part is SpriteBase3D:
			part.modulate = color
		else:
			part.material_override.albedo_color = color
	# Mirrored around the camera, not around the world's middle.
	var middle : float = GlobalManager.world_view.get_parent().global_position.x
	scenery.scale.x = -1.0 if location.mirrored else 1.0
	scenery.position.x = 2.0 * middle - scenery_position.x if location.mirrored else scenery_position.x


# -----------------------------
# TALK BUBBLE
# -----------------------------
## Right above the drawn head, whatever empty space the picture has around it.
func _place_bubble(person : RandomPerson) -> void:
	var sprite := person.squish_target
	var texture : Texture2D = sprite.texture if sprite is Sprite3D else sprite.sprite_frames.get_frame_texture(&"idle", 0)
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	var drawn := image.get_used_rect()
	var head := Vector2(drawn.get_center().x - image.get_width() / 2.0, image.get_height() / 2.0 - drawn.position.y) * sprite.pixel_size
	var bubble_image := talk_bubble.sprite_frames.get_frame_texture(talk_bubble.animation, 0).get_image()
	if bubble_image.is_compressed():
		bubble_image.decompress()
	var bubble_bottom := (bubble_image.get_used_rect().end.y - bubble_image.get_height() / 2.0) * talk_bubble.pixel_size * bubble_scale.y
	talk_bubble.global_position = sprite.global_transform * Vector3(head.x, head.y, 0.0) + Vector3.UP * (bubble_bottom + bubble_gap)
	talk_bubble.play()


func _update_talk_bubble() -> void:
	var view := GlobalManager.world_view
	var hands_free := view.object_to_shoot == null and not view.throw_in_flight and not GlobalManager.cursor_body.dragging
	var can_talk : bool = current != null and is_someone_at(current) and not dialogue.in_interaction() and not dialogue.in_conversation
	talk_bubble.visible = can_talk and hands_free
	talk_button.visible = talk_bubble.visible and not travelling
	if not talk_button.visible:
		return

	# An unseen button over the bubble, so the cursor reacts and the click never charges a throw.
	var to_pixels := view_container.size / view.get_viewport().get_visible_rect().size
	var middle := view.unproject_position(talk_bubble.global_position) * to_pixels
	var above := view.unproject_position(talk_bubble.global_position + Vector3.UP * talk_bubble.pixel_size * bubble_scale.y * 130.0) * to_pixels
	var half := middle.distance_to(above)
	talk_button.size = Vector2.ONE * half * 2.0
	talk_button.position = middle - Vector2.ONE * half
	talk_bubble.scale = bubble_scale * (bubble_hover_scale if talk_button.is_hovered() else 1.0)


func _on_talk_pressed() -> void:
	if not travelling and is_someone_at(current):
		dialogue.start_interaction(current.character.person_name)
