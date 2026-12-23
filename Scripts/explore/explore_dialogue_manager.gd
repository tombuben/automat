extends SceneDialogueManager
## PROTOTYPE. Runs the same chapter, but nobody talks until the player clicks them, and every
## character keeps their own place in their own encounters, so they can be met in any order.

@export var level : Node3D
## Seconds a character takes to walk off.
@export var leave_time := 1.2
## What someone says when they're clicked again and their encounter has no intro
## (encounter file name : dialogue title). Not listed = their "any other item" line.
@export var repeat_titles : Dictionary[String, String] = {}

## Something worth telling the player, shown at the top of the view.
signal announced(text : String)

## Encounters left for each character, in order.
var encounters_left : Dictionary[String, Array] = {}
var greeted : Dictionary[Encounter, bool] = {}
var default_sayings : Dictionary[String, String] = {}


func _ready() -> void:
	for each in chapter.encounters:
		encounters_left.get_or_add(each.character.id, []).append(each)
	for slot in GlobalManager.slots.values():
		if is_instance_valid(slot):
			default_sayings[slot.item_backup.item_name] = slot.item_backup.saying
	super()


## The original starts talking right away here. Now it waits for a click.
func _start_encounter(_index : int) -> void:
	pass


## The player clicked this character.
func talk_to(person_name : String) -> void:
	if in_conversation or not _face(person_name):
		return
	if not greeted.has(encounter):
		_greet()
	elif encounter.intro_title != "":
		_say(encounter.intro_title)
	else:
		_say(repeat_titles.get(encounter.resource_path.get_file().get_basename(), encounter.other_title))


## The player stepped or turned away: items go back to their own lines.
func walk_off() -> void:
	encounter = null
	for item_name in default_sayings:
		GlobalManager.set_item_preview(item_name, default_sayings[item_name])


func character_hit(person_name : String, item : RandomItem) -> void:
	if in_conversation or not _face(person_name):
		return
	if not greeted.has(encounter) and encounter.intro_title != "":
		# Shot before saying hello: they flinch and introduce themselves.
		play(person_name, "hit")
		_greet()
		return
	super(person_name, item)


func _face(person_name : String) -> bool:
	var left : Array = encounters_left.get(person_name, [])
	if left.is_empty():
		return false
	encounter = left[0]
	return true


func _greet() -> void:
	greeted[encounter] = true
	if encounter.intro_title != "":
		_say(encounter.intro_title)
	else:
		_apply_previews()


func _on_dialogue_ended(_resource : DialogueResource) -> void:
	if not in_conversation:
		return
	in_conversation = false

	if not move_on_after_conversation:
		_apply_previews()
		return
	move_on_after_conversation = false
	var person_name := encounter.character.id
	encounters_left[person_name].pop_front()
	if _face(person_name):
		_greet()
		return
	walk_off()
	_check_everyone_done()


func _check_everyone_done() -> void:
	for person_name in encounters_left:
		if not encounters_left[person_name].is_empty() and not _is_waiting(person_name):
			return
	if level.bring_in_last():
		announced.emit("Someone just walked in...")


func _is_waiting(person_name : String) -> bool:
	return level.waiting_cells.values().any(func(person): return person.person_name == person_name)


# -----------------------------
# SHORTCUTS FOR .dialogue FILES
# -----------------------------
## The scene's enter / idle / leave animations move characters to fixed spots of the old stage.
## Here they already stand in their own spots, so only leaving does something.
func play(animation_or_character : String, character_animation : String = "") -> void:
	if character_animation != "" or not _stage_move(animation_or_character):
		super(animation_or_character, character_animation)


func play_and_wait(animation_name : String) -> void:
	if not _stage_move(animation_name):
		await super(animation_name)
	elif animation_name.ends_with("_leave"):
		await get_tree().create_timer(leave_time).timeout


func _stage_move(animation_name : String) -> bool:
	for ending in ["_enter", "_idle", "_leave"]:
		var person_name := animation_name.trim_suffix(ending)
		if person_name != animation_name and level.has_person(person_name):
			if ending == "_leave":
				level.walk_away(person_name, leave_time)
			return true
	return false
