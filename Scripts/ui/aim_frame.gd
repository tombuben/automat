@tool
class_name AimFrame extends Control
## The shooting frame in the world view: gradients, four corners and the charge bar.
## Shown while an item is in the hands; the corners tighten while charging.
## The corners are placed by this script as a square, also in the editor.

@export_group("Frame")
## Side of the square, as a fraction of the view's height.
@export_range(0.1, 1.0, 0.01) var frame_size := 0.78
## Centre of the square, as a fraction of the view (0.5, 0.5 = middle).
@export var frame_center := Vector2(0.5, 0.5)
## Size of each corner sprite, as a fraction of the view's height.
@export_range(0.01, 0.3, 0.005) var corner_size := 0.07

@export_group("Animation")
## How long the frame takes to appear: the corners fly out from the middle in this time.
@export var fade_time := 0.15
## Where the corners start when the frame appears: 0 = a small bracket in the middle, 1 = in place.
@export_range(0.0, 1.0, 0.05) var appear_spread := 0.0
## How far in the corners pull at full charge (1 = no change).
@export var charge_scale := 0.94
## How quickly the corners and the bar follow the charge.
@export var charge_follow_speed := 10.0

@export_group("Charge bar")
## The fill never gets shorter than this, so an empty bar still shows a small pill.
@export var fill_min_height := 24.0

@export_group("Status flash")
## Shown one after another in the status box when an item lands in the hands, then it hides.
@export var status_words : PackedStringArray = ["RECEIVED", "CONFIRMED", "ANALYZED"]
## How long each word stays up.
@export var status_word_time := 0.12
## How long the box blinks off between words.
@export var status_blink_time := 0.04

@export_group("Side word")
## Shows the held item's name (rubber_duck becomes RUBBER DUCK). Off = the text typed in SideBox/Word.
@export var side_word_from_item := true
## The letters of SideBox/Word appear one by one in random order when the frame appears.
## Time between letters appearing.
@export var side_letter_time := 0.05

@export_group("Rotation readout")
## Text in the rotation box; the two numbers are the camera's up/down and left/right turn in degrees.
@export var rotation_format := "X%+06.2f\nY%+06.2f"

@onready var corners : Control = $Corners
@onready var status_box : Control = get_node_or_null("StatusBox")
@onready var status_label : Label = get_node_or_null("StatusBox/Status")
@onready var rotation_label : Label = get_node_or_null("RotationBox/Rotation")
@onready var side_word_label : RichTextLabel = get_node_or_null("SideBox/Word")
var status_tween : Tween
var side_word_tween : Tween
## The side word as written in the editor; used when there's no item name.
var editor_side_word := ""
## The word being revealed now.
var side_word := ""
var was_active := false
## True once a throw has hit or missed, until the next item is in the hands.
var throw_done := false
@onready var charge_bar : Control = $ChargeBar
@onready var charge_fill : Control = $ChargeBar/Fill
@onready var charge_number : Label = $ChargeBar/Number

## 0 = hidden, 1 = shown.
var amount := 0.0
var charge_amount := 0.0


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	modulate.a = 0.0
	visible = false
	if status_box:
		status_box.visible = false
	if side_word_label:
		editor_side_word = side_word_label.get_parsed_text()
		side_word = editor_side_word
	if GlobalManager.world_view:
		GlobalManager.world_view.throw_resolved.connect(_on_throw_resolved)


func _process(delta : float) -> void:
	corners.scale = Vector2.ONE
	if Engine.is_editor_hint():
		_place_corners(1.0)
		_update_charge_bar()
		return

	var world_view := GlobalManager.world_view
	var cursor := GlobalManager.cursor_body
	var aiming := world_view != null and world_view.object_to_shoot != null and world_view.aim_ui_ready and not (cursor and cursor.in_dialogue)
	# Stays up while the throw is in the air, and closes once it hits or misses.
	if aiming:
		throw_done = false
	var active := aiming or (world_view != null and world_view.throw_in_flight and not throw_done)
	if active and not was_active:
		_flash_status()
		side_word = _get_side_word(world_view)
		_reveal_side_word()
	was_active = active
	_update_rotation_readout(world_view)
	# Real time, so the frame still opens and closes while a hitstop freezes the game.
	var real_delta := _real_delta()
	amount = move_toward(amount, 1.0 if active else 0.0, real_delta / max(fade_time, 0.001))
	# Fully visible early, so the corners are seen flying out rather than fading in.
	modulate.a = clamp(amount * 4.0, 0.0, 1.0)
	visible = amount > 0.0

	var charge := 0.0
	if world_view and world_view.charging:
		charge = clamp(world_view.charge_duration / world_view.max_charge_duration, 0.0, 1.0)
	charge_amount = lerp(charge_amount, charge, 1.0 - exp(-charge_follow_speed * delta))

	# Ease out: the corners cover most of the way at once, then settle.
	var fly_out := 1.0 - pow(1.0 - amount, 3.0)
	var spread : float = lerp(appear_spread, 1.0, fly_out) * lerp(1.0, charge_scale, charge_amount)
	_place_corners(spread)
	_update_charge_bar()


## Puts the four corners on a square around frame_center.
## spread: 0 = squeezed into a small bracket in the middle, 1 = the full square.
func _place_corners(spread : float) -> void:
	var view := size
	var center := view * frame_center
	var corner := Vector2.ONE * view.y * corner_size
	var half : float = lerp(corner.x, view.y * frame_size / 2.0, spread)
	corners.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var places := {
		"TopLeft": center + Vector2(-half, -half),
		"TopRight": center + Vector2(half - corner.x, -half),
		"BottomLeft": center + Vector2(-half, half - corner.y),
		"BottomRight": center + Vector2(half - corner.x, half - corner.y),
	}
	for corner_name in places:
		var sprite := corners.get_node_or_null(corner_name) as Control
		if sprite == null:
			continue
		sprite.set_anchors_preset(Control.PRESET_TOP_LEFT)
		sprite.scale = Vector2.ONE
		sprite.position = places[corner_name]
		sprite.size = corner


## Flashes each status word in turn, with a short blink between, then hides the box.
func _flash_status() -> void:
	if status_box == null or status_label == null or status_words.is_empty():
		return
	if status_tween:
		status_tween.kill()
	status_tween = create_tween()
	for word in status_words:
		status_tween.tween_callback(func():
			status_label.text = word
			status_box.visible = true)
		status_tween.tween_interval(status_word_time)
		status_tween.tween_callback(func(): status_box.visible = false)
		status_tween.tween_interval(status_blink_time)


var last_frame_usec := 0

## Time since the last frame, ignoring Engine.time_scale.
func _real_delta() -> float:
	var now := Time.get_ticks_usec()
	var real_delta := 0.0 if last_frame_usec == 0 else minf((now - last_frame_usec) / 1000000.0, 0.1)
	last_frame_usec = now
	return real_delta


## Hit or miss: the frame closes the usual way, right away.
func _on_throw_resolved(_hit : bool) -> void:
	throw_done = true
	if status_tween:
		status_tween.kill()
	if status_box:
		status_box.visible = false


## The held item's name in capitals with spaces, or the editor text.
func _get_side_word(world_view : WorldView) -> String:
	if side_word_from_item and world_view and world_view.loaded_item and world_view.loaded_item.item_name != "":
		return world_view.loaded_item.item_name.capitalize().to_upper()
	return editor_side_word


## Shows the side word's letters one at a time in a random order.
## Hidden letters are drawn see-through, so the shown ones don't shift around.
func _reveal_side_word() -> void:
	if side_word_label == null:
		return
	if side_word_tween:
		side_word_tween.kill()
	var order : Array[int] = []
	for i in side_word.length():
		if side_word[i] != " ":
			order.append(i)
	order.shuffle()
	var shown := {}
	side_word_label.text = _side_word_bbcode(shown)
	side_word_tween = create_tween()
	for index in order:
		side_word_tween.tween_interval(side_letter_time)
		side_word_tween.tween_callback(func():
			shown[index] = true
			side_word_label.text = _side_word_bbcode(shown))


func _side_word_bbcode(shown : Dictionary) -> String:
	var bbcode := ""
	for i in side_word.length():
		var letter := side_word[i]
		bbcode += letter if shown.has(i) or letter == " " else "[color=#00000000]%s[/color]" % letter
	return bbcode


func _update_rotation_readout(world_view : WorldView) -> void:
	if rotation_label == null or world_view == null:
		return
	var turn := world_view.global_rotation_degrees
	rotation_label.text = rotation_format % [turn.x, turn.y]


## The fill grows out from the middle of the bar; the number stays put.
func _update_charge_bar() -> void:
	var fill_height : float = lerp(fill_min_height, charge_bar.size.y, charge_amount)
	charge_fill.offset_top = -fill_height / 2.0
	charge_fill.offset_bottom = fill_height / 2.0
	charge_number.text = "%03d" % roundi(charge_amount * 100.0)
