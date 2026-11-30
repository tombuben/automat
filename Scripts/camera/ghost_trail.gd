class_name GhostTrail extends TextureRect
## A glowing trail behind anything that moves in the world view.
## Sits on top of the world view's container. Each frame a small buffer compares the view's
## image with the last one and keeps a fading trail where it changed
## (GhostTrailAccumulate.gdshader); this node adds that trail as glow (GhostTrailGlow.gdshader).

const ACCUMULATE_SHADER := preload("res://Materials/shaders/GhostTrailAccumulate.gdshader")
const GLOW_SHADER := preload("res://Materials/shaders/GhostTrailGlow.gdshader")

## Off = no glow and no extra work.
@export var enabled := true
## Glow only while the aim frame (the automat UI) is up, fading in and out with it.
@export var only_while_aim_ui_is_up := true
@export var glow_color := Color(0.31, 0.99, 0.0)
## Overall glow brightness. 0 = off.
@export_range(0.0, 3.0, 0.05) var intensity := 1.0
## How strongly a change counts as movement. Higher = more of the picture glows.
@export_range(0.0, 50.0, 0.1) var gain := 6.0
## How long the trail lasts. 0 = no trail, 0.99 = very long. Same feel at any frame rate.
@export_range(0.0, 0.99, 0.01) var length := 0.9
## The trail buffer's size compared to the view. Smaller = softer glow and cheaper.
@export_range(0.1, 1.0, 0.05) var resolution := 0.5

var source : SubViewport
var buffer : SubViewport
var buffer_rect : ColorRect


## source: the view whose movement leaves trails.
func setup(source_viewport : SubViewport) -> void:
	source = source_viewport
	name = "GhostTrail"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch_mode = TextureRect.STRETCH_SCALE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE

	buffer = SubViewport.new()
	buffer.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	buffer.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(buffer)

	buffer_rect = ColorRect.new()
	buffer_rect.material = ShaderMaterial.new()
	buffer_rect.material.shader = ACCUMULATE_SHADER
	buffer_rect.material.set_shader_parameter("scene_tex", source.get_texture())
	buffer.add_child(buffer_rect)

	texture = buffer.get_texture()
	material = ShaderMaterial.new()
	material.shader = GLOW_SHADER


func _process(delta : float) -> void:
	if source == null:
		return
	visible = enabled
	buffer.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED
	if not enabled:
		return
	var size_now := Vector2i((Vector2(source.size) * resolution).max(Vector2.ONE))
	if buffer.size != size_now:
		buffer.size = size_now
	buffer_rect.size = Vector2(size_now)

	# length is the trail kept per frame at 60 fps; scaled so other frame rates feel the same.
	buffer_rect.material.set_shader_parameter("decay", pow(length, delta * 60.0))
	buffer_rect.material.set_shader_parameter("gain", gain)
	material.set_shader_parameter("glow_color", glow_color)
	material.set_shader_parameter("intensity", intensity * _aim_ui_amount())


## 1 while the aim frame is fully up, 0 when it's gone, in between while it fades.
func _aim_ui_amount() -> float:
	if not only_while_aim_ui_is_up:
		return 1.0
	var aim_frame := source.get_node_or_null("AimFrame") as AimFrame
	return aim_frame.amount if aim_frame else 0.0
