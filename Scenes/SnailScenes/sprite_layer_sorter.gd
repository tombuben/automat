extends Node
## Locks the draw order of see-through 3D sprites, like layers in 2D.
##
## Godot sorts see-through 3D objects by their straight-line distance to the
## camera (minus Sorting Offset). When the camera pans sideways, things off to
## the side get farther away than things in front of it, so sprites that sit at
## almost the same depth keep swapping order ("popping").
##
## When the scene starts, this:
##   1. looks from where the camera rests in every camera zone (and from
##      points along the pans between zones) and notes which sprites overlap
##      on screen,
##   2. decides for each overlapping pair which is in front, exactly the way
##      Godot would with the camera resting in the zone where the two meet,
##   3. turns that into fixed render priorities (sprites that never overlap
##      may share one). Render priority always wins over distance, so the
##      order never changes while the camera moves.
## Scenes without camera zones get imagined resting cameras every 10 units.
##
## Keep layering things the way you do now: higher Sorting Offset (or closer
## to the camera) draws in front. The editor viewport still sorts the old way;
## the locked order shows when you run the game.

## Optional. Everything under this node is sorted. Empty = the whole scene.
@export var root: Node
## Optional. Camera used as the reference. Empty = the active Camera3D.
@export var camera: Camera3D

## The sort is spread over several frames so the scene never freezes; until
## it finishes, Godot's normal order applies (the camera is still at rest
## then, so it looks the same). Milliseconds of work per frame; 0 = all at once.
@export var frame_budget_ms := 3.0

## How "in front" is decided.
## Sorting Offset: like 2D layers. A sprite is in front when its Z plus its
##   Sorting Offset is bigger (sprites at the same Z: bigger Sorting Offset
##   wins, always). Where the camera is never matters, so nothing pops.
##   Best when you layer by Sorting Offset.
## Camera View: Godot's own rule (distance to the camera minus Sorting
##   Offset), taken from where the camera rests in each camera zone. Keeps
##   layering that only works because of where the camera stands.
@export_enum("Sorting Offset", "Camera View") var order_by := 1

const MIN_PRIORITY := -128   # Material.RENDER_PRIORITY_MIN
const MAX_PRIORITY := 127    # Material.RENDER_PRIORITY_MAX
const DUPLICATED_META := &"_layer_sorter_own_material"

## Filled by apply(): how many sprites, overlapping pairs and layers it found.
var last_stats := {}

var _pending: Array[GeometryInstance3D] = []
var _slots := []        # [x_lo, x_hi, key, priority] of every sorted sprite
var _zones := []
var _sorted_once := false


func _ready():
	# Let the camera controller place the camera first.
	await get_tree().process_frame
	await get_tree().process_frame
	apply()
	get_tree().node_added.connect(_on_node_added)


## Sprites added while the game runs are slotted into the existing layers
## (cheap) instead of re-sorting the whole scene (takes a few frames' time).
## Call apply() yourself if you add a lot of art at once.
func _on_node_added(node: Node):
	if not (node is GeometryInstance3D):
		return
	if _pending.is_empty():
		_slot_pending.call_deferred()
	_pending.append(node)


func _slot_pending():
	var scope: Node = root if root else get_tree().current_scene
	var nodes := _pending.duplicate()
	_pending.clear()
	if not _sorted_once or scope == null:
		return
	for gi in nodes:
		if not is_instance_valid(gi) or not gi.is_inside_tree() or not _is_sortable(gi):
			continue
		if not scope.is_ancestor_of(gi):
			continue
		# A duplicate() of a sorted sprite copies the "has its own material"
		# mark but still shares the material: make it get its own copy.
		gi.remove_meta(DUPLICATED_META)
		_set_priority(gi, _slot_priority(gi))


## A priority above every sorted sprite it lies in front of and, where
## possible, below every one it lies behind (sharing a priority hands the
## pair back to Godot's own distance sort).
func _slot_priority(gi: GeometryInstance3D) -> int:
	var b: AABB = gi.global_transform * gi.get_aabb()
	var c := b.get_center()
	var v = _zone_camera_for(_zones, c.x)
	var key: float = _key(v, c, gi.sorting_offset) if v != null else -c.z - gi.sorting_offset
	var far_max := MIN_PRIORITY - 1
	var near_min := MAX_PRIORITY + 1
	for s in _slots:
		if s[1] < b.position.x or s[0] > b.end.x:
			continue
		if s[2] > key:
			far_max = maxi(far_max, s[3])
		else:
			near_min = mini(near_min, s[3])
	var p := far_max + 1
	if p > near_min:
		p = maxi(far_max, MIN_PRIORITY)
	return clampi(p, MIN_PRIORITY, MAX_PRIORITY)


func apply():
	_gen += 1
	var gen := _gen
	var start_frame := Engine.get_process_frames()
	_frame_start = Time.get_ticks_usec()
	var scope: Node = root if root else get_tree().current_scene
	var cam := camera if camera else _find_camera(scope)
	if scope == null or cam == null:
		push_warning("SpriteLayerSorter: no scene or camera found, nothing sorted.")
		return

	var gis: Array[GeometryInstance3D] = []
	for node in scope.find_children("*", "GeometryInstance3D", true, false):
		if _is_sortable(node):
			gis.append(node)
	var n := gis.size()
	if n == 0:
		return
	var boxes: Array[AABB] = []
	var centers: Array[Vector3] = []
	for gi in gis:
		boxes.append(gi.global_transform * gi.get_aabb())
		centers.append(_center(gi))

	# Resting camera of every zone (or made-up ones along the scene if it has
	# no zones), plus points along the pans between neighbouring zones.
	var zones := _collect_zone_cameras(scope)
	if zones.is_empty():
		zones = _made_up_zones(cam.global_position, centers)
	zones.sort_custom(func(a, b): return a.cam.x < b.cam.x)
	var views: Array[Vector3] = []
	for i in zones.size():
		views.append(zones[i].cam)
		if i + 1 < zones.size():
			for t in [0.25, 0.5, 0.75]:
				views.append((zones[i].cam as Vector3).lerp(zones[i + 1].cam, t))
	var half_h := tan(deg_to_rad(cam.fov) * 0.5) * 1.5   # generous screen bounds
	var half_w := half_h * 2.2


	# 1. Which sprites ever overlap on screen?
	var pairs := {}
	for v in views:
		if _over_budget():
			await _next_frame()
			if gen != _gen:
				return
		var rects := []
		for i in n:
			var r = _project(boxes[i], v)
			if r == null:
				continue
			if r[1] < -half_w or r[0] > half_w or r[3] < -half_h or r[2] > half_h:
				continue   # off screen in this view
			r.append(i)
			rects.append(r)
		rects.sort_custom(func(a, b): return a[0] < b[0])
		for a in rects.size():
			var ra: Array = rects[a]
			for b in range(a + 1, rects.size()):
				var rb: Array = rects[b]
				if rb[0] > ra[1]:
					break
				if rb[2] <= ra[3] and ra[2] <= rb[3]:
					var i: int = mini(ra[4], rb[4])
					var j: int = maxi(ra[4], rb[4])
					pairs[i * n + j] = true


	# 2. For each overlapping pair, which one is in front? Decided the way
	#    Godot does it, from the resting camera of the zone where they meet.
	#    The weight says how clear-cut that is (difference in sort distance).
	var succ := []
	succ.resize(n)
	for i in n:
		succ[i] = []
	var indeg := PackedInt32Array()
	indeg.resize(n)


	var counter := 0
	for key in pairs:
		counter += 1
		if counter % 64 == 0 and _over_budget():
			await _next_frame()
			if gen != _gen:
				return
		var i: int = key / n
		var j: int = key % n
		var lo := maxf(boxes[i].position.x, boxes[j].position.x)
		var hi := minf(boxes[i].end.x, boxes[j].end.x)
		var mid_x := (lo + hi) * 0.5 if lo <= hi else (centers[i].x + centers[j].x) * 0.5
		var c: Vector3 = _zone_camera_for(zones, mid_x)
		if centers[i].z >= c.z or centers[j].z >= c.z:
			continue
		var ki := _key(c, centers[i], gis[i].sorting_offset)
		var kj := _key(c, centers[j], gis[j].sorting_offset)
		var w := absf(ki - kj)
		if w < 0.0005:
			continue
		var far := i if ki > kj else j
		var near := j if ki > kj else i
		succ[far].append([near, w])
		indeg[near] += 1



	# 3. One order that keeps every pair right: farther first.
	var own_key := PackedFloat32Array()
	own_key.resize(n)
	for i in n:
		own_key[i] = _key(_zone_camera_for(zones, centers[i].x), centers[i], gis[i].sorting_offset)
	var done := PackedByteArray()
	done.resize(n)
	var ready := []
	for i in n:
		if indeg[i] == 0:
			ready.append(i)
	var order := PackedInt32Array()
	var forced := 0
	while order.size() < n:
		if ready.is_empty():
			# A loop of "A over B over C over A": the scene's own order differs
			# between two camera zones, so some pair has to give. Start by
			# letting the farthest sprite go first; step 4 tidies this up.
			var best := -1
			for i in n:
				if not done[i] and (best == -1 or own_key[i] > own_key[best]):
					best = i
			ready.append(best)
			forced += 1
		var i: int = ready.pop_back()
		if done[i]:
			continue
		done[i] = 1
		order.append(i)
		for e in succ[i]:
			var s: int = e[0]
			if done[s]:
				continue
			indeg[s] -= 1
			if indeg[s] == 0:
				ready.append(s)

	# 4. If there were loops: move single sprites to wherever in the order
	#    they break the fewest pairs, until no move helps.
	var broken := 0
	if forced > 0:
		var rel := []   # rel[v][u] = 1: v goes before u, -1: v goes after u
		rel.resize(n)
		for i in n:
			rel[i] = {}
		for i in n:
			for e in succ[i]:
				rel[i][e[0]] = 1
				rel[e[0]][i] = -1
		for _pass in 20:
			var improved := false
			for v in n:
				if v % 8 == 0 and _over_budget():
					await _next_frame()
					if gen != _gen:
						return
				var r: Dictionary = rel[v]
				if r.is_empty():
					continue
				var a := order.find(v)
				var best_delta := 0
				var best_p := a
				var delta := 0
				for p in range(a - 1, -1, -1):   # try moving v earlier
					delta -= r.get(order[p], 0)
					if delta < best_delta:
						best_delta = delta
						best_p = p
				delta = 0
				for p in range(a + 1, n):        # try moving v later
					delta += r.get(order[p], 0)
					if delta < best_delta:
						best_delta = delta
						best_p = p
				if best_p != a:
					order.remove_at(a)
					order.insert(best_p, v)
					improved = true
			if not improved:
				break
		var pos := PackedInt32Array()
		pos.resize(n)
		for p in n:
			pos[order[p]] = p
		for i in n:
			for e in succ[i]:
				if pos[e[0]] < pos[i]:
					broken += 1


	# 5. Priorities: each sprite one step above everything it must cover, so
	#    sprites that never overlap can share a priority and few are needed.
	var pos2 := PackedInt32Array()
	pos2.resize(n)
	for p in n:
		pos2[order[p]] = p
	var level := PackedInt32Array()
	level.resize(n)
	for i in order:
		for e in succ[i]:
			var s: int = e[0]
			if pos2[s] > pos2[i]:
				level[s] = maxi(level[s], level[i] + 1)

	var levels := 0
	for i in n:
		levels = maxi(levels, level[i] + 1)
	var span := MAX_PRIORITY - MIN_PRIORITY + 1
	if levels > span:
		push_warning("SpriteLayerSorter: %d layers but only %d priorities; some will share one." % [levels, span])
	for i in n:
		if not is_instance_valid(gis[i]):
			continue
		var p := MIN_PRIORITY + (level[i] if levels <= span else int(float(level[i]) * span / levels))
		_set_priority(gis[i], p)
	_zones = zones
	_slots.clear()
	for i in n:
		_slots.append([boxes[i].position.x, boxes[i].end.x, own_key[i], MIN_PRIORITY + (level[i] if levels <= span else int(float(level[i]) * span / levels))])
	_sorted_once = true
	last_stats = {"sprites": n, "overlapping_pairs": pairs.size(), "layers": levels, "loops": forced, "pairs_given_up": broken, "frames_used": Engine.get_process_frames() - start_frame + 1}


## Box as seen from camera position v (looking straight down -Z):
## [left, right, bottom, top] in screen-slope units, or null if behind it.
func _project(box: AABB, v: Vector3):
	var l := INF
	var r := -INF
	var b := INF
	var t := -INF
	for z in [box.position.z, box.end.z]:
		var depth: float = v.z - z
		if depth <= 0.01:
			return null
		for x in [box.position.x, box.end.x]:
			var sx: float = (x - v.x) / depth
			l = minf(l, sx)
			r = maxf(r, sx)
		for y in [box.position.y, box.end.y]:
			var sy: float = (y - v.y) / depth
			b = minf(b, sy)
			t = maxf(t, sy)
	return [l, r, b, t]


## For scenes without camera zones: imagined resting cameras every 10 units
## along the scene, at the current camera's height and distance.
func _made_up_zones(cam_pos: Vector3, centers: Array[Vector3]) -> Array:
	var lo := INF
	var hi := -INF
	for c in centers:
		lo = minf(lo, c.x)
		hi = maxf(hi, c.x)
	var result := []
	var x := lo
	while x <= hi + 0.001:
		result.append({"cam": Vector3(x, cam_pos.y, cam_pos.z), "lo": x - 5.0, "hi": x + 5.0, "mid": x})
		x += 10.0
	return result



## Where the camera rests in each locked camera zone, and the zone's X range.
## Works with camera_mover.gd (CameraController -> CameraRig -> Camera3D) and
## cameraZone.gd; returns [] if the scene has neither.
func _collect_zone_cameras(scope: Node) -> Array:
	var result := []
	var mover := get_tree().get_first_node_in_group("snail_camera") as Node3D
	if mover == null or not ("camera_rig" in mover) or mover.camera_rig == null or mover.camera == null:
		return result
	var rig: Node3D = mover.camera_rig
	var cam_local: Vector3 = (mover.camera as Node3D).position
	for z in scope.find_children("*", "Area3D", true, false):
		if not ("camera_target" in z and "lock_camera_position" in z):
			continue
		if z.camera_target == null or not z.lock_camera_position:
			continue
		var t: Vector3 = z.camera_target.global_position
		# camera_mover: controller x/y -> target x/y, rig local z -> target z
		var pos := Vector3(t.x, t.y, mover.global_position.z + t.z) \
			+ Vector3(rig.position.x, rig.position.y, 0.0) + cam_local
		var lo := -INF
		var hi := INF
		for c in z.get_children():
			if c is CollisionShape3D and c.shape is BoxShape3D:
				var half: float = c.shape.size.x * 0.5 * c.global_basis.get_scale().x
				lo = c.global_position.x - half
				hi = c.global_position.x + half
				break
		result.append({"cam": pos, "lo": lo, "hi": hi, "mid": (lo + hi) * 0.5 if is_finite(lo) else t.x})
	return result


## The resting camera of the zone containing x (nearest centre if several
## overlap; nearest zone if none contains it). null when there are no zones.
func _zone_camera_for(zones: Array, x: float):
	var best = null
	var best_score := INF
	for z in zones:
		var inside: bool = x >= z.lo and x <= z.hi
		var outside_by: float = 0.0 if inside else minf(absf(x - z.lo), absf(x - z.hi))
		var score: float = outside_by * 1000.0 + absf(x - z.mid)
		if score < best_score:
			best_score = score
			best = z.cam
	return best


func _find_camera(scope: Node) -> Camera3D:
	if scope == null:
		return null
	for c in scope.find_children("*", "Camera3D", true, false):
		if (c as Camera3D).current:
			return c
	var all := scope.find_children("*", "Camera3D", true, false)
	return all[0] if all.size() > 0 else null


## Hidden objects are included too, so they are in the right layer when shown.
func _is_sortable(gi: GeometryInstance3D) -> bool:
	# Views with their own 3D world (the letter hand-over) never mix with this scene
	if camera and gi.get_world_3d() != camera.get_world_3d():
		return false
	if gi is SpriteBase3D:
		return (gi as SpriteBase3D).alpha_cut == SpriteBase3D.ALPHA_CUT_DISABLED or gi.material_override != null
	return gi.material_override != null or gi is CPUParticles3D or gi is MeshInstance3D or gi is Label3D


func _center(gi: GeometryInstance3D) -> Vector3:
	var aabb := gi.get_aabb()
	return gi.global_transform * aabb.get_center()


func _set_priority(gi: GeometryInstance3D, p: int):
	if gi.material_override:
		_own_material(gi).render_priority = p
	elif gi is SpriteBase3D:
		(gi as SpriteBase3D).render_priority = p
	elif gi is Label3D:
		(gi as Label3D).render_priority = p
	elif gi is CPUParticles3D:
		var cp := gi as CPUParticles3D
		if cp.mesh and cp.mesh.get_surface_count() > 0 and cp.mesh.surface_get_material(0):
			gi.material_override = cp.mesh.surface_get_material(0).duplicate()
			gi.set_meta(DUPLICATED_META, true)
			gi.material_override.render_priority = p
	elif gi is MeshInstance3D:
		var mi := gi as MeshInstance3D
		var first_time := not mi.has_meta(DUPLICATED_META)
		for s in mi.get_surface_override_material_count():
			var m := mi.get_active_material(s)
			if m == null:
				continue
			if first_time:
				m = m.duplicate()
				mi.set_surface_override_material(s, m)
			m.render_priority = p
		mi.set_meta(DUPLICATED_META, true)


## Prefab instances share one material, but each needs its own priority,
## so every object gets its own copy (once).
func _own_material(gi: GeometryInstance3D) -> Material:
	if not gi.has_meta(DUPLICATED_META):
		gi.material_override = gi.material_override.duplicate()
		gi.set_meta(DUPLICATED_META, true)
	return gi.material_override


var _gen := 0
var _frame_start := 0


func _over_budget() -> bool:
	return frame_budget_ms > 0.0 and Time.get_ticks_usec() - _frame_start > frame_budget_ms * 1000.0


func _next_frame():
	await get_tree().process_frame
	_frame_start = Time.get_ticks_usec()


## Bigger = farther back. See order_by.
func _key(v: Vector3, c: Vector3, sorting_offset: float) -> float:
	if order_by == 0:
		return (v.z - c.z) - sorting_offset
	return v.distance_to(c) - sorting_offset
