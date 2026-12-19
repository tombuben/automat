@tool
class_name WindTrails
extends MeshInstance3D
## Wind trails for the Compatibility renderer (no real particles needed).
##
## Thin ribbons appear somewhere inside the area box, fly with the wind on a
## wavy path (some make a curl), then shrink away and come back somewhere else.
## All the movement runs in wind_trails.gdshader, so many trails cost almost
## nothing. Change the settings below; the editor previews them live.
##
## The area box is centred on this node (move the node to move the area).
## Trails start inside the box and fly downwind from there.
## Layering: use Sorting Offset like on the sprites (SpriteLayerSorter treats
## this node like any sprite).

const SHADER := preload("res://Scenes/SnailScenes/wind_trails.gdshader")

@export_group("Amount")
## How many trails exist. Only some are visible at a time (see Gap).
@export_range(1, 1000) var trail_count := 60:
	set(v): trail_count = v; _queue_rebuild()
## Points along each trail. More = smoother curls.
@export_range(2, 64) var segments := 24:
	set(v): segments = v; _queue_rebuild()
## Box (centred on this node) where trails start.
@export var area_size := Vector3(110.0, 5.0, 1.5):
	set(v): area_size = v; _queue_rebuild()

@export_group("Look")
@export var color := Color(1.0, 1.0, 1.0, 0.75):
	set(v): color = v; _push()
## Thickness in world units.
@export_range(0.001, 1.0, 0.001, "or_greater") var width := 0.07:
	set(v): width = v; _queue_rebuild()
## 0 = all equally thick, 1 = very different.
@export_range(0.0, 1.0) var width_random := 0.4:
	set(v): width_random = v; _push()
## Soft edges across the ribbon. 0 = hard.
@export_range(0.0, 1.0) var edge_softness := 0.6:
	set(v): edge_softness = v; _push()
## Part of each trail's life spent fading in and out.
@export_range(0.0, 0.5) var fade := 0.15:
	set(v): fade = v; _push()

@export_group("Motion")
## Wind direction on screen (x = right, y = up).
@export var wind_direction := Vector2(1.0, 0.08):
	set(v): wind_direction = v; _queue_rebuild()
## Units per second.
@export_range(0.0, 50.0, 0.01, "or_greater") var speed := 3.0:
	set(v): speed = v; _queue_rebuild()
## 0 = all equally fast, 1 = very different.
@export_range(0.0, 1.0) var speed_random := 0.3:
	set(v): speed_random = v; _queue_rebuild()
## Length of a trail in world units.
@export_range(0.01, 50.0, 0.01, "or_greater") var trail_length := 2.0:
	set(v): trail_length = v; _queue_rebuild()
## Seconds the head of a trail flies before the trail shrinks away.
@export_range(0.1, 30.0, 0.01, "or_greater") var travel_time := 2.5:
	set(v): travel_time = v; _queue_rebuild()
## Average pause in seconds before a trail comes back. Bigger = fewer at once.
@export_range(0.0, 30.0, 0.01, "or_greater") var gap := 2.0:
	set(v): gap = v; _push()

@export_group("Waves")
## How far trails swing up and down.
@export_range(0.0, 5.0, 0.01, "or_greater") var wave_height := 0.2:
	set(v): wave_height = v; _queue_rebuild()
## Distance of one full wave.
@export_range(0.1, 50.0, 0.01, "or_greater") var wave_length := 4.0:
	set(v): wave_length = v; _push()

@export_group("Curls")
## Share of trails that make a curl (0 = none, 1 = all).
@export_range(0.0, 1.0) var loop_chance := 0.35:
	set(v): loop_chance = v; _push()
## Size of a curl. If curls look like bumps, make this bigger or Loop Duration shorter.
@export_range(0.0, 5.0, 0.01, "or_greater") var loop_radius := 0.3:
	set(v): loop_radius = v; _queue_rebuild()
## Seconds a curl takes.
@export_range(0.05, 5.0, 0.01, "or_greater") var loop_duration := 0.6:
	set(v): loop_duration = v; _push()

var _rebuild_queued := false


func _ready():
	_rebuild()


## The mesh and material are made from the settings above, so they are not
## saved into the scene and not shown in the Inspector.
func _validate_property(property: Dictionary):
	if property.name in ["mesh", "material_override", "custom_aabb"]:
		property.usage = PROPERTY_USAGE_NONE


func _queue_rebuild():
	if _rebuild_queued or not is_inside_tree():
		return
	_rebuild_queued = true
	_rebuild.call_deferred()


func _rebuild():
	_rebuild_queued = false
	_build_mesh()
	_push()


## One strip per trail. The shader places every point, the mesh only says
## which trail (UV2.x) and where along / across it (UV) a point is.
func _build_mesh():
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()
	var rows := segments + 1
	for i in trail_count:
		var base := verts.size()
		for r in rows:
			var t := float(r) / segments
			for side in 2:
				verts.append(Vector3.ZERO)
				normals.append(Vector3.BACK)
				uvs.append(Vector2(t, side))
				uv2s.append(Vector2(i, 0))
		for r in segments:
			var a := base + r * 2
			indices.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	if trail_count > 0:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.custom_aabb = _bounds()
	mesh = m


## Everything a trail can reach, so it is never culled while on screen.
func _bounds() -> AABB:
	var dir := wind_direction.normalized() if wind_direction.length() > 0.0 else Vector2.RIGHT
	var reach := dir * speed * (1.0 + speed_random) * travel_time
	var extra := wave_height * 1.5 + loop_radius * 2.0 + width
	var lo := -area_size * 0.5 + Vector3(minf(reach.x, 0.0), minf(reach.y, 0.0), 0.0)
	var hi := area_size * 0.5 + Vector3(maxf(reach.x, 0.0), maxf(reach.y, 0.0), 0.0)
	lo -= Vector3(extra, extra, 0.01)
	hi += Vector3(extra, extra, 0.01)
	return AABB(lo, hi - lo)


func _push():
	if not is_inside_tree():
		return
	# SpriteLayerSorter may swap in its own copy of the material; keep using it.
	var mat := material_override as ShaderMaterial
	if mat == null or mat.shader != SHADER:
		mat = ShaderMaterial.new()
		mat.shader = SHADER
		material_override = mat
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("area_size", area_size)
	mat.set_shader_parameter("wind_direction", wind_direction)
	mat.set_shader_parameter("speed", speed)
	mat.set_shader_parameter("speed_random", speed_random)
	mat.set_shader_parameter("travel_time", travel_time)
	mat.set_shader_parameter("trail_length", trail_length)
	mat.set_shader_parameter("gap", gap)
	mat.set_shader_parameter("width", width)
	mat.set_shader_parameter("width_random", width_random)
	mat.set_shader_parameter("edge_softness", edge_softness)
	mat.set_shader_parameter("fade", fade)
	mat.set_shader_parameter("wave_height", wave_height)
	mat.set_shader_parameter("wave_length", wave_length)
	mat.set_shader_parameter("loop_chance", loop_chance)
	mat.set_shader_parameter("loop_radius", loop_radius)
	mat.set_shader_parameter("loop_duration", loop_duration)
