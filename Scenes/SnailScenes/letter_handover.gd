extends CanvasLayer
## Close-up where the player drags the letter out of the snail's shell into
## the Lady's hands.
##
## Opened from a dialogue by the cue {Give: letter} (see SnailDialogueTrigger).
##
## There is no motion in this script. It is the main scene's own setup:
##   Left viewport   <- the automat view; the letter is an item in an ItemSlot
##   Right viewport  <- WorldView with ShootingHands (Lady's art, lady_hands.tscn)
##   DragGhost       <- the item while it's dragged
## So the feel is set in the Inspector on the same nodes as in main_scene0:
## WorldView (Mouse tilt, Load), ShootingHands, LetterSlot, DragGhost.

signal letter_given

## Hidden for good once the letter is handed over (the letter on the snail's back).
@export var letter_on_snail: Node3D
## Seconds from dropping the letter into her hands until the close-up closes.
@export var hold_time := 1.0

@onready var left_view: SubViewportContainer = $"Views/Left viewport"
@onready var right_view: SubViewportContainer = $"Views/Right viewport"
@onready var cursor_body: CursorBody = $"Views/Left viewport/SubViewport/CursorBody"
@onready var world_view: WorldView = $"Views/Right viewport/SubViewport/Node3D/WorldView"


func _ready():
	cursor_body.stopped_dragging.connect(_on_stopped_dragging)
	# Nothing is aimed here, so the held letter stays solid instead of dithering.
	world_view.held_item_view.aim_fade_speed = 0.0
	_close()


## Runs the whole close-up. Await it: it returns when it has closed again.
func play():
	process_mode = Node.PROCESS_MODE_INHERIT
	_render_views(SubViewport.UPDATE_ALWAYS)
	cursor_body.in_dialogue = false
	world_view.set_process_input(true)
	show()
	await letter_given

	# The letter is hers now: no picking it up again, no throwing it.
	cursor_body.in_dialogue = true
	world_view.set_process_input(false)
	if is_instance_valid(letter_on_snail):
		letter_on_snail.hide()
	await get_tree().create_timer(hold_time).timeout
	_close()


func _close():
	hide()
	_set_cursor(Input.CURSOR_ARROW)
	_render_views(SubViewport.UPDATE_DISABLED)
	process_mode = Node.PROCESS_MODE_DISABLED


## Dropped over the right view = the WorldView took the letter into the hands.
## Anywhere else its slot takes it back by itself.
func _on_stopped_dragging(item: RandomItem):
	if world_view.loaded_item == item:
		letter_given.emit()


func _process(_delta):
	var clickable := not cursor_body.in_dialogue \
		and (cursor_body.dragging or cursor_body.moused_over_item != null)
	_set_cursor(Input.CURSOR_POINTING_HAND if clickable else Input.CURSOR_ARROW)


func _set_cursor(shape: Input.CursorShape):
	if Input.get_current_cursor_shape() != shape:
		Input.set_default_cursor_shape(shape)
	left_view.mouse_default_cursor_shape = shape as Control.CursorShape
	right_view.mouse_default_cursor_shape = shape as Control.CursorShape


func _render_views(mode: SubViewport.UpdateMode):
	for view: SubViewport in find_children("*", "SubViewport", true, false):
		view.render_target_update_mode = mode
	world_view.held_item_view.viewport.render_target_update_mode = mode
