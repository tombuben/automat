extends Label3D
## A hint like "Click to move" that fades out once the player has done it:
## clicked somewhere the snail can go, and the snail really walked there a bit.
## Clicks that don't move the snail leave the hint on screen.

## Optional. If empty, the first node in the "player" group is used.
@export var player: CharacterBody3D
## How far the snail has to walk after a click before the hint fades.
@export var move_distance := 0.5
@export var fade_time := 1.5

var _walking := false
var _start_x := 0.0
var _tween: Tween


func _physics_process(_delta):
	if player == null:
		player = get_tree().get_first_node_in_group("player") as CharacterBody3D
		if player == null:
			return
	if not player.is_auto_walking:
		_walking = false
		return
	if not _walking:
		_walking = true
		_start_x = player.global_position.x
	elif absf(player.global_position.x - _start_x) >= move_distance:
		_fade_out()


## Fades the hint in (used by snail_intro.gd).
func appear(time: float):
	modulate.a = 0.0
	show()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, time)


func _fade_out():
	set_physics_process(false)
	if _tween:
		_tween.kill()   # still fading in
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	t.tween_property(self, "modulate:a", 0.0, fade_time)
	t.tween_property(self, "outline_modulate:a", 0.0, fade_time)
	t.chain().tween_callback(hide)
