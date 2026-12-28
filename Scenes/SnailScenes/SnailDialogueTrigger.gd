extends Area3D
## Interactable zone (Kentucky Route Zero style).
## Needs a CollisionShape3D child — that shape is the "radius".
##
## Start mode
##   On Enter : the action starts as soon as the snail walks in.
##   On Click : a button (your AnimatedSprite3D) appears while the snail is
##              inside; clicking it starts the action.
## Action
##   Dialogue   : shows dialogue_lines in the TextBox.
##   Next Scene : fades out and loads target_scene.
##   Dialogue Then Next Scene : shows the dialogue; when it closes the snail
##              stays frozen, the screen fades to black and target_scene loads
##              (and fades back in). No second click needed.
##
## Snail animation: set player_animation to give the frozen snail its own
## animation, or switch it from a line with a cue: {Player: shiver}.
##
## On Click: the snail first walks to the spot under the button (or walk_target),
## pauses for pause_before_action, then the action starts. Clicking somewhere
## else while it walks cancels.
##
## Button animations (all optional — any that exist on the sprite are used):
##   "appear" (plays once, then "idle"), "idle", "hover", "click"

signal interaction_started
signal dialogue_done

enum StartMode { ON_ENTER, ON_CLICK }
enum Action { DIALOGUE, NEXT_SCENE, DIALOGUE_THEN_NEXT_SCENE }

@export var start_mode: StartMode = StartMode.ON_ENTER
@export var action: Action = Action.DIALOGUE
## Optional. If empty, any body in the "player" group counts.
@export var player: CharacterBody3D
## Off = can be used again after walking out and back in.
@export var one_shot := true
## Stop the snail from walking while the dialogue / scene change runs.
@export var freeze_player := true
## Animation the frozen snail plays instead of idle (e.g. "scared").
## Empty = its normal idle. Needs freeze_player. It can also be switched
## mid-dialogue with a cue: {Player: scared}.
@export var player_animation := ""

@export_group("Dialogue")
@export var dialogue_ui: CanvasLayer
## Characters the dialogue can animate. In a line write {Name: animation}
## where Name is the sprite's name or its parent's (e.g. "Lady"):
##   {Lady: read} Here is the poem:      -> starts "read" as the line opens
##   Oh hello! {Lady: turn > idle} Hi.   -> mid-line; "turn" once, then "idle"
##   {Lady: read}                        -> a line with only the cue (no box)
## With just one actor the name can be left out: {read}
## The camera can be cued too:
##   {Camera: zoom 1.4 over 25}  -> slowly show 40% more, taking 25 seconds
##   {Camera: zoom 1 over 4}     -> back to the normal framing in 4 seconds
## And the letter can be handed over (needs letter_handover below):
##   {Give: letter}  -> the box closes, the player drags the letter into the
##                      character's hands, then the next line continues
@export var actors: Array[AnimatedSprite3D] = []
@export_multiline var dialogue_lines: Array[String] = []
## Played when the dialogue box closes, same format as a cue: "Lady: idle".
@export var cue_after_dialogue := ""
## The LetterHandover close-up opened by the cue {Give: letter}.
@export var letter_handover: CanvasLayer

@export_group("Next Scene")
@export_file("*.tscn") var target_scene: String
## Switching characters? Shows this "change of perspective" screen first,
## then goes on to target_scene.
@export_enum("None:", "Snail:snail", "Automat:automat") var perspective_screen: String = ""
## Optional. If empty, the trigger fades to black on its own (times below).
@export var fade_manager: CanvasLayer
## Dialogue Then Next Scene: seconds to hold on the frozen snail after the
## box closes, before the fade starts.
@export var hold_before_fade := 0.6
## Built-in fade (used when no fade_manager is set).
@export var fade_out_time := 1.5
## Built-in fade: how long the new scene takes to fade in from black.
## 0 = it just appears.
@export var fade_in_time := 1.0

@export_group("Button (On Click)")
## The clickable icon. Place it in the scene where it should float.
@export var button: AnimatedSprite3D
## Extra clickable margin around the sprite, in screen pixels.
@export var click_padding := 8.0
@export var appear_time := 0.25
@export var hover_scale := 1.15

@export_group("Walk Over (On Click)")
## Walk the snail to the button before starting.
@export var walk_to_button := true
## Optional: walk here instead of under the button (only its X is used).
@export var walk_target: Node3D
## Pause after arriving, before the dialogue / scene change starts.
@export var pause_before_action := 0.25
## Give up walking after this many seconds (e.g. something blocks the way)
## and start the action anyway.
@export var max_walk_time := 6.0

var used := false
var busy := false
var _player_inside: Node = null
var _button_shown := false
var _hovered := false
var _button_base_scale := Vector3.ONE
var _button_tween: Tween
var _approach_id := 0


func _ready():
	monitoring = true
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	if button:
		_button_base_scale = button.scale
		button.visible = false
		button.animation_finished.connect(_on_button_anim_finished)
	_check_cues.call_deferred()


func _is_player(body: Node) -> bool:
	if player:
		return body == player
	return body.is_in_group("player")


# =====================================================
# ENTER / EXIT
# =====================================================
func _on_body_entered(body: Node):
	if not _is_player(body):
		return
	_player_inside = body
	if not _can_interact():
		return
	if start_mode == StartMode.ON_ENTER:
		_interact()
	else:
		_show_button()


func _on_body_exited(body: Node):
	if body != _player_inside:
		return
	_player_inside = null
	_hide_button()
	if not one_shot and not busy:
		used = false


func _can_interact() -> bool:
	return not busy and not (one_shot and used)


# =====================================================
# CLICKING THE BUTTON
# =====================================================
# _input runs before the snail's click-to-move (_unhandled_input), and the
# click is marked handled, so clicking the button never makes the snail walk.
func _input(event):
	if not _button_shown:
		return
	if event is InputEventMouseMotion:
		_set_hovered(_mouse_over_button(event.position))
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and _mouse_over_button(event.position):
		get_viewport().set_input_as_handled()
		_play_if_exists("click")
		_approach_then_interact()


func _mouse_over_button(screen_pos: Vector2) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null or button == null:
		return false
	# Project the sprite's 3D bounding box onto the screen
	var aabb := button.get_aabb()
	var xf := button.global_transform
	var rect := Rect2()
	var first := true
	for i in 8:
		var world := xf * aabb.get_endpoint(i)
		if cam.is_position_behind(world):
			return false
		var p := cam.unproject_position(world)
		if first:
			rect = Rect2(p, Vector2.ZERO)
			first = false
		else:
			rect = rect.expand(p)
	return rect.grow(click_padding).has_point(screen_pos)


func _set_hovered(h: bool):
	if h == _hovered:
		return
	_hovered = h
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if h else Input.CURSOR_ARROW)
	if h:
		_play_if_exists("hover")
	else:
		_play_if_exists("idle")
	_tween_button_scale(hover_scale if h else 1.0, 0.12)


# =====================================================
# BUTTON SHOW / HIDE
# =====================================================
func _show_button():
	if button == null:
		push_warning("%s: start mode is On Click but no 'button' is assigned." % name)
		return
	_button_shown = true
	button.visible = true
	button.scale = _button_base_scale * 0.01
	if not _play_if_exists("appear"):
		_play_if_exists("idle")
	_tween_button_scale(1.0, appear_time, Tween.TRANS_BACK)


func _hide_button():
	if button == null or not _button_shown:
		return
	_button_shown = false
	if _hovered:
		_set_hovered(false)
	_tween_button_scale(0.01, appear_time * 0.6, Tween.TRANS_BACK, Tween.EASE_IN)
	_button_tween.tween_callback(func(): if not _button_shown: button.visible = false)


func _tween_button_scale(mult: float, time: float,
		trans := Tween.TRANS_SINE, ease_type := Tween.EASE_OUT):
	if _button_tween:
		_button_tween.kill()
	_button_tween = create_tween().set_trans(trans).set_ease(ease_type)
	_button_tween.tween_property(button, "scale", _button_base_scale * mult, time)


func _play_if_exists(anim: String) -> bool:
	if button and button.sprite_frames and button.sprite_frames.has_animation(anim):
		button.play(anim)
		return true
	return false


func _on_button_anim_finished():
	if button.animation in ["appear", "click"]:
		_play_if_exists("hover" if _hovered else "idle")


# =====================================================
# WALK OVER, THEN ACT
# =====================================================
func _approach_then_interact():
	var body := _player_inside
	if not walk_to_button or body == null or not ("auto_move_x" in body):
		_interact()
		return
	busy = true            # no double clicks while walking
	_hide_button()
	_approach_id += 1
	var my_id := _approach_id
	var target_node: Node3D = walk_target if walk_target else button
	var target_x: float = target_node.global_position.x

	body.auto_move_x = target_x
	body.is_auto_walking = true

	var t := 0.0
	while true:
		await get_tree().physics_frame
		if my_id != _approach_id or not is_instance_valid(body):
			return
		t += get_physics_process_delta_time()
		# Player clicked somewhere else -> cancel
		var new_target = body.auto_move_x
		if body.is_auto_walking and (typeof(new_target) != TYPE_FLOAT
				or is_nan(new_target) or absf(new_target - target_x) > 0.001):
			busy = false
			if _player_inside and _can_interact():
				_show_button()
			return
		if not body.is_auto_walking or t >= max_walk_time:
			break

	# Arrived: stop, settle, then act
	body.is_auto_walking = false
	body.auto_move_x = NAN
	if freeze_player and "can_move" in body:
		body.can_move = false
	if pause_before_action > 0.0:
		await get_tree().create_timer(pause_before_action).timeout
	busy = false
	_interact(body)


# =====================================================
# THE ACTION
# =====================================================
func _interact(body: Node = null):
	if not _can_interact():
		return
	busy = true
	used = true
	_hide_button()
	interaction_started.emit()
	if body == null:
		body = _player_inside
	if freeze_player and body and "can_move" in body:
		body.can_move = false
		if not player_animation.strip_edges().is_empty() \
				and body.has_method("play_locked_animation"):
			body.play_locked_animation(player_animation.strip_edges())

	match action:
		Action.DIALOGUE:
			await _run_dialogue()
		Action.NEXT_SCENE:
			await _change_scene()
			return
		Action.DIALOGUE_THEN_NEXT_SCENE:
			await _run_dialogue()
			if hold_before_fade > 0.0:
				await get_tree().create_timer(hold_before_fade).timeout
			await _change_scene()
			return

	# Wait one physics frame so the click that closed the box
	# can't also be read as a "walk here" click.
	await get_tree().physics_frame
	if is_instance_valid(body) and body.has_method("unlock_animation"):
		body.unlock_animation()
	if freeze_player and is_instance_valid(body) and "can_move" in body:
		body.can_move = true
	busy = false
	dialogue_done.emit()

	# Repeatable and still standing here -> offer the button again
	if not one_shot:
		used = false
		if _player_inside and start_mode == StartMode.ON_CLICK:
			_show_button()


func _run_dialogue():
	if dialogue_ui == null:
		push_error("%s: assign 'dialogue_ui' (the TextBox) in the Inspector." % name)
		return
	if dialogue_lines.is_empty():
		push_warning("%s: 'dialogue_lines' is empty." % name)
		return
	var listen: bool = dialogue_ui.has_signal("cue") \
		and not dialogue_ui.cue.is_connected(_on_cue)
	if listen:
		dialogue_ui.cue.connect(_on_cue)
	dialogue_ui.start(dialogue_lines)
	await dialogue_ui.dialogue_finished
	if listen and dialogue_ui.cue.is_connected(_on_cue):
		dialogue_ui.cue.disconnect(_on_cue)
	if not cue_after_dialogue.strip_edges().is_empty():
		_on_cue(cue_after_dialogue)


# =====================================================
# CHARACTER ANIMATION CUES
# =====================================================
var _chain_ids := {}   # sprite -> id of its latest cue (newer cues cancel older chains)


func _on_cue(text: String):
	var res := _resolve_cue(text)
	if res.has("error"):
		push_warning("%s: cue {%s}: %s" % [name, text, res.error])
		return
	if res.has("zoom"):
		var cam := get_tree().get_first_node_in_group("snail_camera")
		if cam and cam.has_method("cinematic_zoom"):
			cam.cinematic_zoom(res.zoom, res.time)
		return
	if res.has("give"):
		if dialogue_ui.active:
			dialogue_ui.play_interlude(letter_handover.play)
		return
	_play_chain(res.sprite, res.anims)


## "Lady: turn > idle" -> { sprite, anims: ["turn", "idle"] } or { error }
## "Camera: zoom 1.4 over 25" -> { zoom: 1.4, time: 25.0 } or { error }
## "Give: letter" -> { give: "letter" } or { error }
func _resolve_cue(text: String) -> Dictionary:
	var actor_name := ""
	var anims_text := text
	var colon := text.find(":")
	if colon != -1:
		actor_name = text.left(colon).strip_edges()
		anims_text = text.substr(colon + 1)
	if actor_name.to_lower() == "camera":
		return _parse_camera_cue(anims_text)
	if actor_name.to_lower() == "give":
		if anims_text.strip_edges().to_lower() != "letter":
			return {"error": "only {Give: letter} exists"}
		if letter_handover == null:
			return {"error": "assign 'letter_handover' in the Inspector"}
		return {"give": "letter"}
	var sprite := _find_actor(actor_name)
	if sprite == null:
		if actor_name.is_empty():
			return {"error": "no name given and there isn't exactly one actor in 'actors'"}
		return {"error": "no actor called '%s' in 'actors'" % actor_name}
	var anims: Array[String] = []
	for a in anims_text.split(">"):
		a = a.strip_edges()
		if a.is_empty():
			continue
		if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(a):
			return {"error": "'%s' has no animation '%s'" % [actor_name, a]}
		anims.append(a)
	if anims.is_empty():
		return {"error": "no animation given"}
	return {"sprite": sprite, "anims": anims}


func _parse_camera_cue(text: String) -> Dictionary:
	var words := text.strip_edges().to_lower().split(" ", false)
	if words.size() == 4 and words[0] == "zoom" and words[2] == "over" \
			and words[1].is_valid_float() and words[1].to_float() > 0.0 \
			and words[3].is_valid_float():
		return {"zoom": words[1].to_float(), "time": words[3].to_float()}
	return {"error": "camera cues look like {Camera: zoom 1.4 over 25}"}


const PLAYER_NAMES := ["player", "snail"]


func _player_body() -> Node:
	if player:
		return player
	if _player_inside:
		return _player_inside
	return get_tree().get_first_node_in_group("player")


func _player_sprite() -> AnimatedSprite3D:
	var body := _player_body()
	if body and "sprite" in body and body.sprite is AnimatedSprite3D:
		return body.sprite
	return null


func _find_actor(actor_name: String) -> AnimatedSprite3D:
	# {Player: anim} / {Snail: anim} -> the snail itself, no need to list it
	if actor_name.to_lower() in PLAYER_NAMES:
		return _player_sprite()
	var valid := actors.filter(func(s): return is_instance_valid(s))
	if actor_name.is_empty():
		return valid[0] if valid.size() == 1 else null
	for s: AnimatedSprite3D in valid:
		if s.name.nocasecmp_to(actor_name) == 0 \
				or s.get_parent().name.nocasecmp_to(actor_name) == 0:
			return s
	return null


## Plays each animation once in turn; the last one keeps going.
func _play_chain(sprite: AnimatedSprite3D, anims: Array[String]):
	var my_id: int = _chain_ids.get(sprite, 0) + 1
	_chain_ids[sprite] = my_id
	# The snail picks its own idle/run animation every frame; lock it so
	# the cue's animation stays (unlocked again when the snail is unfrozen).
	if sprite == _player_sprite():
		var body := _player_body()
		if body and "animation_locked" in body:
			body.animation_locked = true
	for i in anims.size():
		sprite.play(anims[i])
		if i == anims.size() - 1:
			return
		# Wait for one full run (looping animations only send animation_looped)
		var done := [false]
		var on_done := func(): done[0] = true
		sprite.animation_finished.connect(on_done)
		sprite.animation_looped.connect(on_done)
		while not done[0]:
			await get_tree().process_frame
			if not is_instance_valid(sprite) or _chain_ids.get(sprite) != my_id \
					or sprite.animation != anims[i]:
				break
		if is_instance_valid(sprite):
			sprite.animation_finished.disconnect(on_done)
			sprite.animation_looped.disconnect(on_done)
		if not done[0]:
			return   # a newer cue (or something else) took over


## Warn about typos in cues when the scene starts, not mid-dialogue.
func _check_cues():
	if action == Action.NEXT_SCENE or dialogue_ui == null \
			or not dialogue_ui.has_method("parse_cues"):
		return
	var all: Array = []
	for line in dialogue_lines:
		for c in dialogue_ui.parse_cues(line).cues:
			all.append(c[1])
	if not cue_after_dialogue.strip_edges().is_empty():
		all.append(cue_after_dialogue)
	for text in all:
		var res := _resolve_cue(text)
		if res.has("error"):
			push_warning("%s: cue {%s}: %s" % [name, text, res.error])


func _change_scene():
	if target_scene.is_empty():
		push_error("%s: set 'target_scene' in the Inspector." % name)
		busy = false
		return
	if fade_manager:
		await fade_manager.fade_out()
		GlobalManager.load_scene(target_scene, perspective_screen)
		return

	# Built-in fade: a black overlay on the root window, so it survives the
	# scene change and can fade the new scene in afterwards.
	var overlay := CanvasLayer.new()
	overlay.layer = 128
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.modulate.a = 0.0
	black.mouse_filter = Control.MOUSE_FILTER_STOP   # no clicks while fading
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(black)
	get_tree().root.add_child(overlay)

	if fade_out_time > 0.0:
		var t_out := overlay.create_tween()
		t_out.tween_property(black, "modulate:a", 1.0, fade_out_time)
		await t_out.finished
	black.modulate.a = 1.0

	# This trigger is freed with the old scene, so the fade-in runs on the
	# overlay itself and starts once the new scene is in the tree.
	var t_in := overlay.create_tween()
	t_in.pause()
	# The perspective screen is there at once, together with its sound.
	if perspective_screen.is_empty():
		t_in.tween_interval(0.1)
		t_in.tween_property(black, "modulate:a", 0.0, maxf(fade_in_time, 0.0))
	t_in.tween_callback(overlay.queue_free)
	get_tree().scene_changed.connect(t_in.play, CONNECT_ONE_SHOT)
	GlobalManager.load_scene(target_scene, perspective_screen)
