extends "res://Scripts/map_travel/map_place.gd"
## PROTOTYPE. A place in main_scene0_map, where every place is the same room dressed differently.
## Add another as a child of World/Locations to get a new point.

@export_group("Character")
## Where they stand, inside World/Characters.
@export var stand_at := Vector3.ZERO

@export_group("Scenery")
## Colours the whole room.
@export var tint := Color.WHITE
## Flips the room left to right.
@export var mirrored := false
## Parts of World/OfficeBG that are not in this room.
@export var hidden_scenery : Array[Node3D] = []
