extends Node
## One place on the map: its point, who is there and how they greet.
## In a level this sits on a stop (Prefabs/Level/stop.tscn), and the automat stands exactly there.

@export var title := "Somewhere"
## Where the point is on the map: 0,0 is the middle, 1,0 one step right, 0,-1 one step up.
@export var map_point := Vector2.ZERO
## The map draws a line to this place.
@export var connected_to : Node
## Locked until these characters (by name) are finished. Empty = open from the start.
@export var opens_after : Array[String] = []

@export_group("Character")
## Who talks to the player here. Empty = nobody.
@export var character : RandomPerson

@export_group("Greeting")
## The words are on the Board, in the character's "Greeting" window.
## How many times they go through their lines. 0 = again and again until you react.
@export var greeting_rounds := 1
## Seconds before the first line.
@export var greeting_delay := 1.0
## How long a line stays after it's typed out, in seconds.
@export var greeting_stays := 3.0
## Seconds of silence between lines.
@export var greeting_silence := 4.0
