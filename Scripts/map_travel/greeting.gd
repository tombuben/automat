extends "res://Scenes/DialogueBubble/balloon.gd"
## PROTOTYPE. The usual dialogue box, but it never stops the player: whoever is in the room calls out
## by themselves until an item hits them. The words are on the Board, the pace is on each place.

const MapPlace := preload("res://Scripts/map_travel/map_place.gd")

@export var travel : Control
@export var dialogue : Node
## Pause before they carry on after an item's line had the box.
@export var pause_after_item := 0.6
## Also quiet while an item is in the hands, not only while it's hovered or dragged.
@export var quiet_while_aiming := true

## The place whose character is calling out now.
var location : MapPlace
## The encounter the greeting belongs to.
var encounter : Encounter
## Where to continue in the encounter's dialogue file.
var next_key := ""
var rounds_done := 0
var wait_left := 0.0
var fetching := false


func _ready() -> void:
	super()
	# Clicks go through to the game.
	for part in find_children("*", "Control", true, false):
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.focus_mode = Control.FOCUS_NONE
	progress.hide()
	character_label.hide()
	responses_menu.hide()


## The usual box blocks all input here.
func _unhandled_input(_event : InputEvent) -> void:
	pass


## The usual box hides itself here.
func _on_mutated(_mutation : Dictionary) -> void:
	pass


func _process(delta : float) -> void:
	var place : MapPlace = travel.current if can_greet() else null
	if place != location:
		_start_at(place)
	if location == null or fetching:
		return
	if is_box_taken():
		_stop_line()
		wait_left = pause_after_item
		return
	if balloon.visible and dialogue_label.is_typing:
		return

	wait_left -= delta
	if wait_left > 0.0:
		return
	if balloon.visible:
		_stop_line()
		wait_left = location.greeting_silence
	elif location.greeting_rounds == 0 or rounds_done < location.greeting_rounds:
		_say_next()


func can_greet() -> bool:
	return travel.current != null and not travel.travelling \
		and travel.is_someone_at(travel.current) and not dialogue.in_interaction() and not dialogue.in_conversation \
		and dialogue.get_next_encounter(travel.current.character.person_name).greeting_title != ""


## Item lines use the same box and go first.
func is_box_taken() -> bool:
	var view := GlobalManager.world_view
	return GlobalManager.dialogue_preview.visible or GlobalManager.cursor_body.dragging \
		or view.throw_in_flight or (quiet_while_aiming and view.object_to_shoot != null)


func _start_at(place : MapPlace) -> void:
	_stop_line()
	location = place
	if location:
		encounter = dialogue.get_next_encounter(location.character.person_name)
		next_key = encounter.greeting_title
		rounds_done = 0
		wait_left = location.greeting_delay


func _say_next() -> void:
	var speaking_at := location
	fetching = true
	var line : DialogueLine = await DialogueManager.get_next_dialogue_line(encounter.dialogue, next_key, [dialogue])
	fetching = false
	if location != speaking_at:
		return
	if line == null or line.next_id.get_slice("|", 0) in ["", DMConstants.ID_NULL, DMConstants.ID_END, DMConstants.ID_END_CONVERSATION]:
		rounds_done += 1
		next_key = encounter.greeting_title
	else:
		next_key = line.next_id
	if line == null:
		wait_left = location.greeting_silence
	elif not is_box_taken():
		_show_line(line)
		wait_left = location.greeting_stays


func _show_line(line : DialogueLine) -> void:
	# Not through dialogue_line, which would grab the focus and wait for a click.
	dialogue_label.dialogue_line = line
	var character_data := GlobalManager.get_character_data(line.character)
	voice_beeps.speaker_samples = character_data.voice_sounds if character_data else ([] as Array[AudioStream])
	if line.has_tag("anim"):
		GlobalManager.play_animation.emit(line.character, line.get_tag_value("anim"))
	balloon.show()
	dialogue_label.type_out()


func _stop_line() -> void:
	if balloon.visible:
		balloon.hide()
		dialogue_label.is_typing = false


func _on_dialogue_label_spoke(letter : String, letter_index : int, _speed : float) -> void:
	if letters_per_squish > 0 and letter_index % letters_per_squish == 0 and letter not in [" ", ".", ",", "!", "?", ":", ";"]:
		squish_speaker()


func squish_speaker() -> void:
	location.character.squish()
