extends Node3D
## Shifts flat picture layers with the cursor so they look like a deep 3D space.
## Near layers slide away from the cursor, far layers slide a little with it,
## and layers with amount 0 (the clock) stay still, like the point you look at.

## The layers to move. Anything parented to a layer (labels) moves with it.
@export var layers: Array[Node3D] = []
## How far each layer moves (world units) when the cursor is at the screen edge.
## Same order as Layers. Above 0 = nearer than the clock, below 0 = farther away.
@export var amounts: Array[float] = []
## Makes the whole effect stronger or weaker. 0 turns it off.
@export_range(0.0, 2.0, 0.05) var strength := 1.0
## Up/down movement compared to left/right (there is less spare art above and below).
@export_range(0.0, 1.0, 0.05) var vertical_amount := 0.5
## How quickly the layers catch up with the cursor. Lower = floatier.
@export var follow_speed := 4.0

var _base: Array[Vector3] = []
var _look := Vector2.ZERO # smoothed cursor: (0, 0) = middle, 1 = screen edge


func _ready() -> void:
	if layers.size() != amounts.size():
		push_warning("%s: Layers and Amounts need the same number of entries." % name)
	for layer in layers:
		_base.append(layer.position if layer else Vector3.ZERO)


func _process(delta: float) -> void:
	# exp() keeps the smoothing the same at any frame rate.
	_look = _look.lerp(_cursor(), 1.0 - exp(-follow_speed * delta))
	_apply(_look)


## Cursor in the game window from -1 to 1, y up. Uses the main window, because
## this node lives inside a SubViewport.
func _cursor() -> Vector2:
	var window := get_tree().root
	var size := window.get_visible_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return Vector2.ZERO
	var p := window.get_mouse_position() / size * 2.0 - Vector2.ONE
	return Vector2(clampf(p.x, -1.0, 1.0), clampf(-p.y, -1.0, 1.0))


func _apply(look: Vector2) -> void:
	for i in mini(_base.size(), amounts.size()):
		if layers[i]:
			var shift := look * -amounts[i] * strength
			layers[i].position = _base[i] + Vector3(shift.x, shift.y * vertical_amount, 0.0)
