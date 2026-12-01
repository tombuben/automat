extends CanvasLayer

@onready var animation_player: AnimationPlayer = $AnimationPlayer


func _enter_tree():
	# Lets the camera, teleports etc. find this without a NodePath.
	add_to_group("fade_manager")


func fade_out():

	animation_player.play("fade_out")

	await animation_player.animation_finished


func fade_in():

	animation_player.play("fade_in")

	await animation_player.animation_finished
