extends Node
## PROTOTYPE. One place on the map. Add another as a child of World/Locations to get a new point.

@export var title := "Somewhere"
## Where the point is on the map: 0,0 is the middle, 1,0 one step right, 0,-1 one step up.
@export var map_point := Vector2.ZERO
## The map draws a line to this place.
@export var connected_to : Node
## Locked until these characters (by name) are finished. Empty = open from the start.
@export var opens_after : Array[String] = []

@export_group("Character")
## Who is here. Empty = an empty room.
@export var character : RandomPerson
## Where they stand, inside World/Characters.
@export var stand_at := Vector3.ZERO

@export_group("Scenery")
## Colours the whole room.
@export var tint := Color.WHITE
## Flips the room left to right.
@export var mirrored := false
## Parts of World/OfficeBG that are not in this room.
@export var hidden_scenery : Array[Node3D] = []
