extends Control
## "Change of perspective" screen: plays a sound, shows the picture, fades it
## to black, then loads the next scene.
##
## Normally opened through GlobalManager.load_scene(scene, "snail" / "automat"),
## which tells it where to go. next_scene is only used when it is opened
## directly (F6, or set as someone's target scene).

@export_file("*.tscn") var next_scene: String
## Seconds the picture stays before it starts to fade.
@export var hold_time := 2.5
@export var fade_out_time := 1.0

@onready var picture: TextureRect = $Picture


func _ready() -> void:
	var target: String = GlobalManager.scene_after_perspective
	GlobalManager.scene_after_perspective = ""
	if target.is_empty():
		target = next_scene

	var tween := create_tween()
	tween.tween_interval(hold_time)
	tween.tween_property(picture, "modulate:a", 0.0, fade_out_time)
	await tween.finished

	if target.is_empty():
		push_error("%s: set 'next_scene' in the Inspector." % name)
		return
	GlobalManager.load_scene(target)
