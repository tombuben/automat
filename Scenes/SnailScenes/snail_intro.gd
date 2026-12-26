extends Node3D
## Short intro at the start of a snail scene:
##   1. the view starts close up, exactly as the IntroCamera child sees it,
##   2. the snail plays `intro_animation` (e.g. coming out of its shell),
##   3. the camera zooms out to the normal game camera,
##   4. the "Click to move" hint fades in and the player can play.
##
## To change the close-up: select the IntroCamera child, tick Preview in the
## 3D view, and move it or change its Fov (smaller = closer).
## To change the snail's animation: open SnailPlayer.tscn, select
## Visual/AnimatedSprite3D and edit "come_out" in the SpriteFrames panel.

signal intro_finished

## Turn off to skip the intro and play right away (handy while testing).
@export var play_intro := true

@export_group("Snail")
## Animation on the snail's AnimatedSprite3D. Should not loop.
@export var intro_animation := "come_out"
## Close-up on the animation's first frame before it starts playing (seconds).
@export var wait_before_animation := 1.0
## Pause after the animation, before the camera zooms out (seconds).
@export var wait_after_animation := 0.3

@export_group("Camera")
## How long the zoom out takes (seconds).
@export var zoom_time := 2.5
@export var zoom_transition: Tween.TransitionType = Tween.TRANS_SINE
@export var zoom_ease: Tween.EaseType = Tween.EASE_IN_OUT

@export_group("Hint")
@export var hint_fade_time := 0.8

@export_group("Nodes")
@export var player: CharacterBody3D
@export var intro_camera: Camera3D
## The normal camera the intro ends on.
@export var game_camera: Camera3D
## The "Click to move" label (fade_on_first_move.gd).
@export var hint: Label3D

var _from_transform: Transform3D
var _from_view := 0.0   # half the view height at distance 1


func _ready():
	if not play_intro:
		return
	if player == null or intro_camera == null or game_camera == null:
		push_warning("SnailIntro: player, intro_camera or game_camera is not set, intro skipped.")
		return
	_run()


func _run():
	# Only clicks are blocked: the snail still settles on the ground, and the
	# game camera moves to its resting place while nobody sees it.
	_set_clicks_enabled(false)
	if hint:
		hint.modulate.a = 0.0
	intro_camera.make_current()

	var length := _prepare_animation()
	await _wait(wait_before_animation)
	if length > 0.0:
		player.sprite.play()
		await _wait(length)
	await _wait(wait_after_animation)
	player.unlock_animation()   # back to idle

	await _zoom_out()

	_set_clicks_enabled(true)
	if hint:
		hint.appear(hint_fade_time)
	intro_finished.emit()


## Holds the snail on the first frame of the intro animation.
## Returns how long the animation lasts, 0 if there is none.
func _prepare_animation() -> float:
	var sprite: AnimatedSprite3D = player.sprite
	var frames := sprite.sprite_frames if sprite else null
	if frames == null or not frames.has_animation(intro_animation):
		push_warning("SnailIntro: the snail has no animation '%s'." % intro_animation)
		return 0.0
	player.play_locked_animation(intro_animation)
	sprite.pause()
	sprite.set_frame_and_progress(0, 0.0)
	var total := 0.0
	for i in frames.get_frame_count(intro_animation):
		total += frames.get_frame_duration(intro_animation, i)
	var fps := frames.get_animation_speed(intro_animation) * absf(sprite.speed_scale)
	return total / fps if fps > 0.0 else 0.0


func _zoom_out():
	_from_transform = intro_camera.global_transform
	_from_view = tan(deg_to_rad(intro_camera.fov) * 0.5)
	if zoom_time > 0.0:
		var t := create_tween()
		t.tween_method(_blend, 0.0, 1.0, zoom_time).set_trans(zoom_transition).set_ease(zoom_ease)
		await t.finished
	game_camera.make_current()


## 0 = the close-up, 1 = exactly what the game camera sees right now.
func _blend(weight: float):
	intro_camera.global_transform = _from_transform.interpolate_with(game_camera.global_transform, weight)
	var view := lerpf(_from_view, tan(deg_to_rad(game_camera.fov) * 0.5), weight)
	intro_camera.fov = rad_to_deg(2.0 * atan(view))


func _set_clicks_enabled(on: bool):
	if player.click_to_move:
		player.click_to_move.set_process_unhandled_input(on)


func _wait(seconds: float):
	if seconds > 0.0:
		await get_tree().create_timer(seconds, false).timeout
