extends Node
## Moves the camera a bit further out (or in) each time the dialogue moves to a
## new line. The zoom starts from the camera zone's normal framing and arrives
## at End Zoom on the last line, however many lines there are.
##
## You can change these values in the Inspector while the game is running;
## the camera moves to the new zoom right away.
##
## Don't mix this with {Camera: zoom ...} cues in the same dialogue.

## The dialogue box (SnailDialogue.gd) to listen to.
@export var dialogue_ui: CanvasLayer

@export_group("Zoom")
## How much fits on screen at the last line, compared to the start.
## 1.4 = 40% more (zoomed out), 1 = no change, 0.7 = closer.
@export_range(0.3, 2.0, 0.01, "or_greater") var end_zoom := 1.4:
	set(value):
		end_zoom = value
		_apply()
## How the zoom is spread over the dialogue. Left = first zoom, right = last line,
## bottom = start framing, top = End Zoom. Empty = the same step on every line.
## A curve that stays low and rises late keeps the big moves for the end.
@export var pacing: Curve
## The camera first moves when this line appears, then again on every line after.
## Use the number shown next to the line in Dialogue Lines (the first line is 0).
@export_range(0, 100, 1, "or_greater") var start_line := 1:
	set(value):
		start_line = value
		_apply()

@export_group("Movement")
## Seconds one step takes. Longer than the time between clicks = the steps melt
## into one slow continuous move.
@export_range(0.0, 20.0, 0.1, "or_greater") var step_time := 2.5
@export var step_trans: Tween.TransitionType = Tween.TRANS_SINE
@export var step_ease: Tween.EaseType = Tween.EASE_OUT
## On = the bottom edge of the picture stays put and only the top and sides open up.
## Off = zooms around the middle of the picture.
@export var keep_bottom_edge := false

var _line := -1 # line on screen, -1 = the dialogue hasn't started


func _ready() -> void:
	if dialogue_ui == null:
		push_warning("%s: assign Dialogue Ui in the Inspector." % name)
		return
	dialogue_ui.line_started.connect(_on_line_started)


func _on_line_started(line_index: int) -> void:
	_line = line_index
	if _line >= start_line:
		_apply()


func _apply() -> void:
	if _line < 0 or not is_inside_tree():
		return
	var cam := get_tree().get_first_node_in_group("snail_camera")
	if cam:
		cam.cinematic_zoom(zoom_at(_line), step_time, keep_bottom_edge, step_trans, step_ease)


## The zoom for a line. Each step widens the view by the same percentage, which
## looks more even than adding the same amount every time.
func zoom_at(line: int) -> float:
	var steps: int = maxi(dialogue_ui.lines.size() - start_line, 1)
	var progress := clampf(float(line - start_line + 1) / steps, 0.0, 1.0)
	if pacing:
		progress = pacing.sample_baked(progress)
	return pow(end_zoom, progress)
