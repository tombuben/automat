extends "res://Scripts/core/global_animation_player.gd"
## The automat's shared animations, plus the ones that belong to one level.

## Animations made for this level, like characters leaving. Played by name from dialogue, as usual.
@export var level_animations : AnimationPlayer


func play_animation(arg1, arg2 = null):
	if arg2 == null and level_animations.has_animation(arg1):
		level_animations.play(arg1, 0.1)
		GlobalManager.current_animation_length = level_animations.current_animation_length
		return
	super(arg1, arg2)
