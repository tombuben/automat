extends Node
## Counts the times on the monitors down, past zero into the negatives.
## Starts when the clock hands turn for the first time (see clock_hands.gd).
##
## Each monitor starts from the text of its own Label3D, e.g. "0:30" or "-0:05",
## so to change a start number just edit the label.

## The clock face (clock_hands.gd). The countdown starts with its first turn.
@export var clock: Node
## Every Label3D anywhere under this node counts down.
@export var labels_root: Node
## Real seconds between counts. Lower = faster.
@export_range(0.05, 5.0, 0.05, "or_greater") var seconds_per_count := 1.0

var _labels: Array[Label3D] = []
var _starts: Array[int] = []
var _elapsed := 0.0
var _counted := 0


func _ready() -> void:
	set_process(false)
	if clock == null or labels_root == null:
		push_warning("%s: assign Clock and Labels Root in the Inspector." % name)
		return
	for label: Label3D in labels_root.find_children("*", "Label3D", true, false):
		_labels.append(label)
		_starts.append(_to_seconds(label.text))
	clock.started.connect(start)


## Can also be called from other scripts.
func start() -> void:
	set_process(true)


func _process(delta: float) -> void:
	_elapsed += delta
	var count := int(_elapsed / seconds_per_count)
	if count == _counted:
		return
	_counted = count
	for i in _labels.size():
		_labels[i].text = _to_text(_starts[i] - count)


## "0:30" -> 30, "-1:05" -> -65
func _to_seconds(text: String) -> int:
	var clean := text.strip_edges()
	var parts := clean.trim_prefix("-").split(":")
	var total := 0
	for part in parts:
		total = total * 60 + part.to_int()
	return -total if clean.begins_with("-") else total


## 30 -> "0:30", -65 -> "-1:05"
func _to_text(total: int) -> String:
	var seconds := absi(total)
	return "%s%d:%02d" % ["-" if total < 0 else "", seconds / 60, seconds % 60]
