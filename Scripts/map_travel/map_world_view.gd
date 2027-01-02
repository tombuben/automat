extends WorldView
## PROTOTYPE. The usual world view, but the map item has its own size in the hands.

@export var map_item_name := "map"
## Like Spawn Scale, only for the map item.
@export var map_item_scale := 0.75


func load_item(item : RandomItem, drop_position : Vector2) -> void:
	var usual_scale := spawn_scale
	if item.item_name == map_item_name:
		spawn_scale = map_item_scale
	super(item, drop_position)
	spawn_scale = usual_scale
	# Fast throws would otherwise fly through CSG walls, their colliders are hollow.
	object_to_shoot.continuous_cd = true
