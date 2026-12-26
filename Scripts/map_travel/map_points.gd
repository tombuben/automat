extends Control
## PROTOTYPE. Draws the places and the lines between them, and reports the one that's clicked.
## Ring with a dot = you are here. X = locked. Green outline = new, or something left to do there.
## Gray green = already visited and nothing left to do.

const MapLocation := preload("res://Scripts/map_travel/map_location.gd")

signal picked(location : MapLocation)

@export var travel : Control
@export var hint : Label
@export var color := Color(0.31, 0.99, 0.0)
@export var line_color := Color(0.043, 0.333, 0.11)
## Inside of a place with something to do.
@export var new_fill_color := Color(0.039, 0.098, 0.016)
@export var locked_color := Color(0.114, 0.259, 0.047)
@export var visited_color := Color(0.247, 0.345, 0.2)
## Distance between neighbouring points, in pixels.
@export var spacing := Vector2(98, 101)
@export var point_radius := 18.0
@export var ring_radius := 31.0
## Thickness of the locked and visited rings. The green outline is thinner.
@export var thick_line := 5.0
@export var thin_line := 3.5
@export var dash_length := 24.0
## Where the middle point is, as a fraction of the frame.
@export var middle := Vector2(0.5, 0.47)

var buttons : Dictionary[MapLocation, Button] = {}
var default_hint : String


func _ready() -> void:
	default_hint = hint.text
	for location in travel.get_locations():
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		for style in ["normal", "hover", "pressed", "disabled"]:
			button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
		button.size = Vector2.ONE * ring_radius * 2.0
		button.pressed.connect(func(): picked.emit(location))
		button.mouse_entered.connect(_on_hover.bind(location, true))
		button.mouse_exited.connect(_on_hover.bind(location, false))
		button.draw.connect(_draw_point.bind(location, button))
		add_child(button)
		buttons[location] = button
	resized.connect(_place_buttons)
	visibility_changed.connect(queue_redraw_all)
	_place_buttons()


func _place_buttons() -> void:
	for location in buttons:
		buttons[location].position = _spot(location) - buttons[location].size / 2.0
	queue_redraw()


func _spot(location : MapLocation) -> Vector2:
	return size * middle + location.map_point * spacing


func queue_redraw_all() -> void:
	queue_redraw()
	hint.text = default_hint
	for location in buttons:
		buttons[location].disabled = not travel.is_open(location)
		buttons[location].queue_redraw()


func _on_hover(location : MapLocation, inside : bool) -> void:
	buttons[location].queue_redraw()
	if not inside:
		hint.text = default_hint
	elif not travel.is_open(location):
		hint.text = "Not open yet"
	else:
		hint.text = location.title + (" (you are here)" if location == travel.current else "")


func _draw() -> void:
	for location in buttons:
		if location.connected_to == null:
			continue
		var from := _spot(location)
		var to := _spot(location.connected_to)
		var along := from.direction_to(to) * dash_length / 2.0
		draw_line((from + to) / 2.0 - along, (from + to) / 2.0 + along, line_color, 8.0)


func _draw_point(location : MapLocation, button : Button) -> void:
	var at := button.size / 2.0
	var is_open : bool = travel.is_open(location)
	var radius := point_radius * (1.15 if button.is_hovered() and is_open else 1.0)
	if location == travel.current:
		button.draw_circle(at, point_radius + 2.0, color, true, -1.0, true)
		button.draw_circle(at, ring_radius - 2.0, color, false, 4.0, true)
	elif not is_open:
		button.draw_circle(at, radius, locked_color, false, thick_line, true)
		var corner := Vector2.ONE * radius * sqrt(0.5)
		var other_corner := Vector2(corner.x, -corner.y)
		button.draw_line(at - corner, at + corner, locked_color, thick_line, true)
		button.draw_line(at - other_corner, at + other_corner, locked_color, thick_line, true)
	elif travel.has_something_new(location):
		button.draw_circle(at, radius, new_fill_color, true, -1.0, true)
		button.draw_circle(at, radius, color, false, thin_line, true)
	else:
		button.draw_circle(at, radius, visited_color, false, thick_line, true)
