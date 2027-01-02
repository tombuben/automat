extends "res://Scripts/map_travel/map_travel.gd"
## The map for levels with real rooms. Every child of Locations is a room, and the stops inside
## them are the places. Behind the black fade the automat's view jumps to the stop.


func _ready() -> void:
	if start_location == null and not get_locations().is_empty():
		start_location = get_locations()[0]
	super()


## Every stop, whichever room it is in.
func get_locations() -> Array[MapPlace]:
	var found : Array[MapPlace] = []
	for child in locations.find_children("*", "Marker3D", true, false):
		if child is MapPlace:
			found.append(child)
	return found


func get_room(node : Node) -> Node3D:
	for room in locations.get_children():
		if room == node or room.is_ancestor_of(node):
			return room
	return null


func _show_place(location : MapPlace) -> void:
	var here := get_room(location)
	for room in locations.get_children():
		room.visible = room == here
	for each in get_locations():
		if each.character:
			_set_present(each.character, get_room(each.character) == here and is_someone_at(each))
	_move_view_to(location)


## Only the position counts: the automat always looks straight ahead.
func _move_view_to(stop : Node) -> void:
	var view := GlobalManager.world_view
	var holder := view.get_parent() as Node3D
	var move : Vector3 = (stop as Node3D).global_position - view.base_position - holder.global_position
	holder.global_position += move
	if view.shoot_particles_root:
		view.shoot_particles_root.global_position += move


## Rooms are built as they should look, so there is nothing to recolour.
func _remember_scenery() -> void:
	pass
