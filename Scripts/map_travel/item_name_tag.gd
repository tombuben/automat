extends PanelContainer
## PROTOTYPE. The name of the item under the mouse, shown just above it.

@export var gap := 8.0
@onready var label : Label = $Label


func _process(_delta : float) -> void:
	var cursor := GlobalManager.cursor_body
	var item : RandomItem = null
	if not cursor.in_dialogue and not cursor.dragging:
		item = cursor.moused_over_item
	visible = item != null and item.item_name != ""
	if not visible:
		return

	var words := item.item_name.replace("_", " ")
	label.text = words.left(1).to_upper() + words.substr(1)
	size = get_combined_minimum_size()

	var view := cursor.get_viewport()
	var container := view.get_parent() as SubViewportContainer
	var camera := view.get_camera_3d()
	var to_pixels := container.size / view.get_visible_rect().size
	var area := Rect2(camera.unproject_position(item.global_position) * to_pixels, Vector2.ZERO)
	for part in item.find_children("*", "MeshInstance3D", true, false):
		var box : AABB = part.global_transform * part.get_aabb()
		for i in 8:
			area = area.expand(camera.unproject_position(box.get_endpoint(i)) * to_pixels)
	var place := Vector2(area.get_center().x - size.x / 2.0, area.position.y - size.y - gap)
	if place.y < 0.0:
		# No room above (the map item hangs near the top): goes underneath.
		place.y = area.end.y + gap
	place.x = clampf(place.x, 0.0, container.size.x - size.x)
	global_position = container.global_position + place
