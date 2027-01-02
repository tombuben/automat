extends SceneDialogueManager
## PROTOTYPE. Runs the same encounters, but each character has their own list and waits until the
## player shoots them with an item. From then until their list is done, it's an interaction.

## Encounters left for each character, in order.
var encounters_left : Dictionary[String, Array] = {}
var default_sayings : Dictionary[String, String] = {}


func _ready() -> void:
	for each in chapter.encounters:
		encounters_left.get_or_add(each.character.id, []).append(each)
	for slot in GlobalManager.slots.values():
		if is_instance_valid(slot):
			default_sayings[slot.item_backup.item_name] = slot.item_backup.saying
	super()


## The original starts talking right away here. Now it waits for the player.
func _start_encounter(_index : int) -> void:
	pass


func in_interaction() -> bool:
	return encounter != null


func is_finished(person_name : String) -> bool:
	return encounters_left.get(person_name, []).is_empty()


## What this character has to say next, or null when they're done.
func get_next_encounter(person_name : String) -> Encounter:
	return null if is_finished(person_name) else encounters_left[person_name][0]


func start_interaction(person_name : String) -> void:
	if in_conversation or in_interaction() or is_finished(person_name):
		return
	_begin(encounters_left[person_name][0])


func character_hit(person_name : String, item : RandomItem) -> void:
	if in_interaction():
		super(person_name, item)
	elif not is_finished(person_name):
		play(person_name, "hit")
		start_interaction(person_name)


func _begin(next : Encounter) -> void:
	encounter = next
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
	if not is_finished(person_name):
		_begin(encounters_left[person_name][0])
		return
	encounter = null
	for item_name in default_sayings:
		GlobalManager.set_item_preview(item_name, default_sayings[item_name])


# -----------------------------
# SHORTCUTS FOR .dialogue FILES
# -----------------------------
## Characters are already standing in their room, so they don't walk in. Leaving works as usual.
func play(animation_or_character : String, character_animation : String = "") -> void:
	if character_animation != "" or not _is_arrival(animation_or_character):
		super(animation_or_character, character_animation)


func play_and_wait(animation_name : String) -> void:
	if not _is_arrival(animation_name):
		await super(animation_name)


func _is_arrival(animation_name : String) -> bool:
	for ending in ["_enter", "_idle"]:
		if animation_name.ends_with(ending) and encounters_left.has(animation_name.trim_suffix(ending)):
			return true
	return false
