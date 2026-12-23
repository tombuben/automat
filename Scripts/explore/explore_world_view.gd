extends WorldView
## PROTOTYPE. The usual world view, but aiming also works after the player has turned around:
## the original mixes up world and camera directions, which only match while facing north.


func handle_object_aim_rotation(delta : float) -> void:
	spawn_position.rotate_z(charge_duration * charge_spin * delta)
	charge_duration = clamp(charge_duration + delta * charge_speed, 0, max_charge_duration)

	var direction := global_basis.inverse() * project_ray_normal(screen_position)
	var target := Basis.looking_at(direction, Vector3.UP).get_rotation_quaternion()
	var current : Quaternion = aim_rotation.basis.get_rotation_quaternion()
	aim_rotation.transform.basis = Basis(current.slerp(target, clamp(delta * aim_follow_speed, 0.0, 1.0)))

	if not rotated_fast and charge_duration > max_charge_duration * charge_flip_at:
		rotate_object_tween = get_tree().create_tween()
		rotate_object_tween.tween_property(object_to_shoot, "rotation", Vector3(deg_to_rad(charge_flip_angle), 0, 0), charge_flip_time)
		rotated_fast = true


## Thrown items hang under the player, so they'd come along on the next step and could hit someone
## again. Here they stay where they are in the world, and are cleaned up a moment after a hit.
func shoot(mouse_position : Vector2) -> void:
	var thrown := object_to_shoot if charging else null
	super(mouse_position)
	if thrown == null:
		return
	thrown.top_level = true
	var hit : bool = await throw_resolved
	if not hit:
		return
	await get_tree().create_timer(1.0).timeout
	if is_instance_valid(thrown):
		_vanish(thrown)
