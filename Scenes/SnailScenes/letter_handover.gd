extends CanvasLayer
## Close-up where the player drags the letter out of the snail's shell into
## the Lady's hands. The feel is copied from the automat's item dragging.
##
## Opened from a dialogue by the cue {Give: letter} (see SnailDialogueTrigger):
## the text box closes, this opens, and the dialogue goes on once she has it.
##
## Everything visible is a real node in letter_handover.tscn. Move or resize
## things there; the script only adds motion on top of where you put them:
##   ShellSpot / LetterSpot  <- where the letter waits
##   HandsSpot / GivenSpot   <- where it ends up, between her hands

signal opened
signal letter_given

## Hidden for good once the letter is handed over (the letter on the snail's back).
@export var letter_on_snail: Node3D

@export_group("Dragging")
## How tightly the letter follows the mouse (same as the automat's items).
@export var follow_speed := 25.0
@export var hover_scale := 1.1
## Letter size while it's close enough to be dropped into her hands.
@export var over_hands_scale := 1.2
## How close to her hands the letter has to be dropped, in pixels.
@export var drop_radius := 480.0

@export_group("Hands")
## How far the hands rise while the letter is being dragged, like the automat's.
@export var reach_raise := 30.0
@export var reach_speed := 6.0

@export_group("Timing")
@export var open_time := 0.5
## How long she holds the letter before the close-up disappears.
@export var hold_time := 0.7

enum State { CLOSED, WAITING, DRAGGING, GIVEN }

@onready var dim: ColorRect = $Dim
@onready var dark_side: ColorRect = $DarkSide
@onready var shell_spot: Control = $ShellSpot
@onready var letter_spot: Node2D = $ShellSpot/LetterSpot
@onready var hands_spot: Control = $HandsSpot
@onready var left_hand: Node2D = $HandsSpot/LeftHand
@onready var right_hand: Node2D = $HandsSpot/RightHand
@onready var given_spot: Node2D = $HandsSpot/GivenSpot
@onready var letter: Sprite2D = $Letter

@onready var _left_base := left_hand.position
@onready var _right_base := right_hand.position
@onready var _shell_children_base := _child_positions(shell_spot)
@onready var _letter_base_scale := letter.scale

var state := State.CLOSED
var _mouse := Vector2.ZERO
var _hovered := false
var _over_hands := false

var _shown := 0.0          # 0 = off screen, 1 = in place
var _reach := 0.0          # 0 = resting, 1 = reaching for the letter
var _hands_offset := Vector2.ZERO
var _letter_away := 0.0    # 1 = where it was let go, 0 = back in the shell
var _letter_from := Vector2.ZERO
var _letter_zoom := 1.0

var _move_tween: Tween
var _zoom_tween: Tween


func _ready():
	hide()
	set_process(false)


## Runs the whole close-up. Await it: it returns when the letter is handed
## over and the close-up is gone.
func play():
	if state != State.CLOSED:
		return
	_mouse = get_viewport().get_mouse_position()
	_reach = 0.0
	_letter_away = 0.0
	_letter_zoom = 1.0
	hands_spot.z_index = 0
	_shown = 0.0
	set_process(true)
	_process(0.0)
	show()
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "_shown", 1.0, open_time)
	await tween.finished

	state = State.WAITING
	_update_hover()
	opened.emit()
	await letter_given

	await get_tree().create_timer(hold_time).timeout
	hide()
	set_process(false)
	state = State.CLOSED


# =====================================================
# DRAGGING
# =====================================================
func _input(event):
	if state == State.CLOSED:
		return
	if event is InputEventMouseMotion:
		_mouse = event.position
		_update_hover()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse = event.position
		get_viewport().set_input_as_handled()
		if event.pressed:
			_update_hover()
			if _hovered:
				_grab()
		elif state == State.DRAGGING:
			_let_go()


func _notification(what):
	# Alt-tabbing away mid-drag would swallow the mouse release
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == State.DRAGGING:
		_return_to_shell()


func _update_hover():
	var hovered := state == State.WAITING \
		and letter.get_rect().grow(-20.0).has_point(letter.to_local(_mouse))
	if hovered == _hovered:
		return
	_hovered = hovered
	if state == State.WAITING:
		_zoom_letter(hover_scale if hovered else 1.0)
	_update_cursor()


func _update_cursor():
	var hand := _hovered or state == State.DRAGGING
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if hand else Input.CURSOR_ARROW)


func _grab():
	if _move_tween:
		_move_tween.kill()
	state = State.DRAGGING
	_hovered = false
	_over_hands = false
	_letter_away = 0.0
	_update_cursor()


func _let_go():
	if _is_over_hands():
		_give()
	else:
		_return_to_shell()


func _is_over_hands() -> bool:
	return _mouse.distance_to(given_spot.global_position) <= drop_radius


func _return_to_shell():
	state = State.WAITING
	_letter_from = letter.global_position
	_letter_away = 1.0
	_zoom_letter(1.0)
	_move_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(self, "_letter_away", 0.0, 0.3)
	_move_tween.tween_callback(_update_hover)
	_update_cursor()


## The letter is simply in her hands from here on; nothing moves any more.
func _give():
	state = State.GIVEN
	_update_cursor()
	if _zoom_tween:
		_zoom_tween.kill()
	_letter_zoom = 1.0
	hands_spot.z_index = 1   # her fingers go in front of the letter
	if is_instance_valid(letter_on_snail):
		letter_on_snail.hide()
	letter_given.emit()


func _zoom_letter(to: float):
	if _zoom_tween:
		_zoom_tween.kill()
	_zoom_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_zoom_tween.tween_property(self, "_letter_zoom", to, 0.2)


# =====================================================
# MOTION
# =====================================================
func _process(delta: float):
	var fade := clampf(_shown, 0.0, 1.0)
	dim.modulate.a = fade
	dark_side.modulate.a = fade
	_place_shell()
	_place_hands(delta)
	_place_letter(delta)


## Slides in from the left edge.
func _place_shell():
	var away := Vector2(-(1.0 - _shown) * get_viewport().get_visible_rect().size.x * 0.5, 0.0)
	for child: Node2D in _shell_children_base:
		child.position = _shell_children_base[child] + away


## Come up from below; rise a little while the letter is dragged.
func _place_hands(delta: float):
	if state == State.GIVEN:
		return   # stay exactly where they took the letter
	_reach = lerpf(_reach, 1.0 if state == State.DRAGGING else 0.0, 1.0 - exp(-reach_speed * delta))
	_hands_offset = Vector2(0.0, -reach_raise * _reach + (1.0 - _shown) * 600.0)
	left_hand.position = _left_base + _hands_offset
	right_hand.position = _right_base + _hands_offset


func _place_letter(delta: float):
	if state == State.DRAGGING:
		letter.global_position = letter.global_position.lerp(_mouse, 1.0 - exp(-follow_speed * delta))
		if _is_over_hands() != _over_hands:
			_over_hands = not _over_hands
			_zoom_letter(over_hands_scale if _over_hands else hover_scale)
	elif state == State.GIVEN:
		letter.global_position = given_spot.global_position + _hands_offset
	else:
		letter.global_position = letter_spot.global_position.lerp(_letter_from, _letter_away)
	letter.scale = _letter_base_scale * _letter_zoom


func _child_positions(parent: Node) -> Dictionary:
	var positions := {}
	for child in parent.get_children():
		if child is Node2D:
			positions[child] = child.position
	return positions
