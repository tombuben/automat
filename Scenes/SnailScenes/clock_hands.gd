extends Node3D
## Turns the clock hands forward each time the dialogue moves to a new line.
## The minute hand goes from one drawn mark on the clock face to the next.

## The hands are turning for the first time.
signal started

@export var minute_hand: Node3D
@export var hour_hand: Node3D
## The dialogue box (SnailDialogue.gd) to listen to.
@export var dialogue_ui: CanvasLayer

@export_group("When")
## The clock first moves when this line appears, then again on every line after.
## Use the number shown next to the line in Dialogue Lines (the first line is 0).
@export_range(0, 100, 1, "or_greater") var start_line := 1

@export_group("Movement")
## How many marks the minute hand moves per line. Negative turns it backwards.
@export var marks_per_line := 1
## Where the minute hand stops, in degrees clockwise from straight up, in order.
## Measured from the drawn marks (they are not evenly spaced).
@export var mark_angles: Array[float] = [-1.5, 45.2, 87.5, 143.9, 180.0, 225.4, 268.8, 310.3]
## Seconds one turn takes.
@export var turn_time := 0.6
## Back, Elastic and Spring swing past the mark; the others stop right on it.
@export var turn_trans: Tween.TransitionType = Tween.TRANS_CUBIC
@export var turn_ease: Tween.EaseType = Tween.EASE_OUT

var _started := false
var _mark := 0          # mark the hand is heading to; keeps counting past a full turn
var _start_angle := 0.0 # minute hand angle at the start
var _angle := 0.0       # minute hand angle drawn right now
var _hour_start := 0.0
var _tween: Tween


func _ready() -> void:
	if minute_hand == null or hour_hand == null or dialogue_ui == null or mark_angles.is_empty():
		push_warning("%s: assign Minute Hand, Hour Hand, Dialogue Ui and Mark Angles in the Inspector." % name)
		return
	_hour_start = hour_hand.rotation.z
	# Begin on the mark closest to how the hand is rotated in the editor.
	var editor_angle := -minute_hand.rotation.z
	for i in mark_angles.size():
		if _distance(editor_angle, i) < _distance(editor_angle, _mark):
			_mark = i
	_start_angle = _angle_of(_mark)
	_show_angle(_start_angle)
	dialogue_ui.line_started.connect(_on_line_started)


func _on_line_started(line_index: int) -> void:
	if line_index >= start_line:
		advance(marks_per_line)


## Moves the minute hand by this many marks. Can also be called from other scripts.
func advance(marks: int) -> void:
	# Counted from the target mark, so clicking quickly never loses a turn.
	_mark += marks
	if not _started:
		_started = true
		started.emit()
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(turn_trans).set_ease(turn_ease)
	_tween.tween_method(_show_angle, _angle, _angle_of(_mark), turn_time)


## Clockwise angle of a mark in radians, including the full turns made so far.
func _angle_of(mark: int) -> float:
	var count := mark_angles.size()
	var full_turns := floori(float(mark) / count)
	return deg_to_rad(mark_angles[posmod(mark, count)]) + TAU * full_turns


func _distance(angle: float, mark: int) -> float:
	return absf(angle_difference(angle, _angle_of(mark)))


func _show_angle(angle: float) -> void:
	_angle = angle
	minute_hand.rotation.z = -angle
	# The hour hand moves 1/12 as far, like on a real clock.
	hour_hand.rotation.z = _hour_start - (angle - _start_angle) / 12.0
