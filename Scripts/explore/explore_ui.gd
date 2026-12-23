extends Control
## PROTOTYPE. Mouse controls on top of the world view: arrows for walking, and a "Talk" spot over
## whoever is in front. They sit outside the view, so clicking them never shoots.

@export var player : Node3D
@export var dialogue : Node
@export var view_container : SubViewportContainer
@export var font : Font
@export var color := Color(0.58, 0.83, 0.64)
@export var hover_color := Color(1, 1, 1)
@export var arrow_size := 54.0

var arrows : Array[Button] = []
var talk : Button
var talk_tag : Label
var hint : Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add_arrow(player.Move.FORWARD, Vector2(0.5, 0.68), 0.0)
	_add_arrow(player.Move.BACK, Vector2(0.5, 0.93), PI)
	_add_arrow(player.Move.TURN_LEFT, Vector2(0.06, 0.5), -PI / 2)
	_add_arrow(player.Move.TURN_RIGHT, Vector2(0.94, 0.5), PI / 2)

	talk = Button.new()
	talk.flat = true
	talk.focus_mode = Control.FOCUS_NONE
	for style in ["normal", "hover", "pressed", "disabled"]:
		talk.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	talk.pressed.connect(_on_talk_pressed)
	add_child(talk)
	talk_tag = _add_label(34)
	talk_tag.text = "TALK"
	hint = _add_label(26)
	hint.text = "WASD, arrow keys or the arrows on screen to walk.  Click a person to talk."


func _add_label(font_size : int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 12)
	add_child(label)
	return label


func _add_arrow(what : int, place : Vector2, angle : float) -> void:
	var arrow := Button.new()
	arrow.flat = true
	arrow.focus_mode = Control.FOCUS_NONE
	for style in ["normal", "hover", "pressed", "disabled"]:
		arrow.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	arrow.set_meta("move", what)
	arrow.set_meta("place", place)
	arrow.size = Vector2.ONE * arrow_size * 1.6
	arrow.pressed.connect(player.move.bind(what))
	arrow.draw.connect(_draw_arrow.bind(arrow, angle))
	arrow.mouse_entered.connect(arrow.queue_redraw)
	arrow.mouse_exited.connect(arrow.queue_redraw)
	add_child(arrow)
	arrows.append(arrow)


func _draw_arrow(arrow : Button, angle : float) -> void:
	var half := arrow_size / 2.0
	var points := PackedVector2Array([Vector2(0, -half * 0.8), Vector2(half, half * 0.6), Vector2(-half, half * 0.6)])
	points = Transform2D(angle, arrow.size / 2.0) * points
	var outline := points.duplicate()
	outline.append(points[0])
	outline.append(points[1])
	arrow.draw_polyline(outline, Color.BLACK, 14.0, true)
	arrow.draw_colored_polygon(points, hover_color if arrow.is_hovered() else color)


func _on_talk_pressed() -> void:
	var person : RandomPerson = player.person_in_front()
	if person and player.can_move():
		dialogue.talk_to(person.person_name)


func _process(_delta : float) -> void:
	var view := GlobalManager.world_view
	# With an item in the hands a click shoots, so the mouse controls step aside. Keys still work.
	var hands_free := view.object_to_shoot == null and not view.throw_in_flight
	var free : bool = hands_free and not dialogue.in_conversation and not GlobalManager.cursor_body.dragging

	for arrow in arrows:
		var what : int = arrow.get_meta("move")
		var open := true
		if what == player.Move.FORWARD:
			open = player.can_step()
		elif what == player.Move.BACK:
			open = player.can_step(2)
		arrow.visible = free and open
		arrow.position = size * (arrow.get_meta("place") as Vector2) - arrow.size / 2.0

	var person : RandomPerson = player.person_in_front()
	talk.visible = free and person != null
	talk_tag.visible = talk.visible
	if talk.visible:
		var area := _area_on_screen(person)
		talk.position = area.position
		talk.size = area.size
		talk_tag.size = talk_tag.get_minimum_size()
		talk_tag.position = Vector2(area.get_center().x - talk_tag.size.x / 2.0, maxf(area.position.y - talk_tag.size.y, 54.0))
		talk_tag.modulate = hover_color if talk.is_hovered() else color

	hint.size = Vector2(size.x, 0)
	hint.position = Vector2(0, 14)
	hint.visible = hint.modulate.a > 0.0 and not dialogue.in_conversation
	if player.moves_made >= 4 and not hint.has_meta("fading"):
		_fade_hint(0.0)


## Text at the top of the view for a few seconds.
func announce(text : String) -> void:
	hint.text = text
	hint.modulate.a = 1.0
	_fade_hint(4.0)


func _fade_hint(delay : float) -> void:
	hint.set_meta("fading", true)
	var tween := hint.create_tween()
	tween.tween_interval(delay)
	tween.tween_property(hint, "modulate:a", 0.0, 0.6)


## Where the character's picture is in the view, in this control's pixels.
func _area_on_screen(person : RandomPerson) -> Rect2:
	var view := GlobalManager.world_view
	var to_pixels := view_container.size / view.get_viewport().get_visible_rect().size
	var sprite := person.squish_target
	var box := sprite.get_aabb()
	var area := Rect2(view.unproject_position(sprite.global_transform * box.get_center()) * to_pixels, Vector2.ZERO)
	for i in 8:
		area = area.expand(view.unproject_position(sprite.global_transform * box.get_endpoint(i)) * to_pixels)
	return area
