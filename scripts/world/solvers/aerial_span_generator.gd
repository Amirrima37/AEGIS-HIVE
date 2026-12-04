class_name AerialSpanGenerator
extends RefCounted

## AerialSpanGenerator
## Handles Phase D Gabriel Graph calculation and catenary aerial spans between buildings.
## Enforces:
##  - deg <= 3, angle >= 32 degrees, Gabriel empty-circle property, non-intersection
##  - Pixel-accurate roof attachments loaded from res://data/visuals/building_sockets.json
##  - Batched GPU rendering via a single MultiMeshInstance2D ("AerialSpanMesh") per Z-layer
##    in AerialDecor (Stratum 3) using shaders/aerial_catenary.gdshader

const MIN_SPAN_DIST := 3.0
const MAX_SPAN_DIST := 14.0
const MIN_ANGLE_RAD := 0.5585 # ~32.0 degrees
const MAX_DEGREE := 3
const SOCKETS_JSON_PATH := "res://data/visuals/building_sockets.json"
const CATENARY_SHADER_PATH := "res://shaders/aerial_catenary.gdshader"

# Active span descriptors across all layers: String ("z_ax_ay_bx_by") -> Dictionary
var _active_spans: Dictionary = {}
# MultiMeshInstance2D node per layer: int (z) -> MultiMeshInstance2D
var _span_meshes: Dictionary = {}
var _dirty_mesh_layers: Dictionary = {}

var _ribbon_mesh: ArrayMesh = null
var _catenary_material: ShaderMaterial = null
var _socket_registry: Dictionary = {} # String (building_id) -> Array[Dictionary]

var last_generated_edges: Array[Dictionary] = []

func _init() -> void:
	_ribbon_mesh = _build_catenary_ribbon_mesh(12)
	if ResourceLoader.exists(CATENARY_SHADER_PATH):
		var sh := load(CATENARY_SHADER_PATH) as Shader
		if sh:
			_catenary_material = ShaderMaterial.new()
			_catenary_material.shader = sh
	_load_building_sockets()

func _load_building_sockets() -> void:
	_socket_registry.clear()
	if not FileAccess.file_exists(SOCKETS_JSON_PATH):
		return
	var text := FileAccess.get_file_as_string(SOCKETS_JSON_PATH)
	if text.is_empty():
		return
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary and parsed.has("buildings"):
		var b_dict: Dictionary = parsed["buildings"]
		for b_id in b_dict.keys():
			var entry = b_dict[b_id]
			if entry is Dictionary and entry.has("sockets"):
				_socket_registry[str(b_id)] = entry["sockets"]

static func _build_catenary_ribbon_mesh(segments: int) -> ArrayMesh:
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for s in range(segments + 1):
		var t := float(s) / float(segments)
		var x := t - 0.5
		verts.append(Vector2(x, -1.0))
		uvs.append(Vector2(t, 0.0))
		verts.append(Vector2(x, 1.0))
		uvs.append(Vector2(t, 1.0))
	for s in range(segments):
		var i0 := s * 2
		indices.append(i0)
		indices.append(i0 + 2)
		indices.append(i0 + 1)
		indices.append(i0 + 1)
		indices.append(i0 + 2)
		indices.append(i0 + 3)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func get_socket_registry_count() -> int:
	return _socket_registry.size()

func is_qualifying_building(b: Building) -> bool:
	if not is_instance_valid(b) or not b.data:
		return false
	if b.data.visual_cluster_group in [&"ind", &"conduit", &"megaproject"]:
		return true
	if b.data.anchor_sockets_id != &"":
		return true
	if b.data.id in [&"command_center", &"sensor_tower", &"heavy_railgun", &"autocannon_turret", &"fusion_reactor", &"factory", &"warehouse", &"quarry", &"research_center"]:
		return true
	return false

func _get_building_center(b: Building, tml: TileMapLayer) -> Vector2:
	if b.position != Vector2.ZERO:
		return b.position
	var sz := b.data.tile_size if b.data else Vector2i.ONE
	return (tml.map_to_local(b.grid_position) + tml.map_to_local(b.grid_position + sz - Vector2i.ONE)) * 0.5

func _pick_roof_socket(b: Building, target_world: Vector2, tml: TileMapLayer) -> Vector2:
	var center := _get_building_center(b, tml)
	var b_key := str(b.data.id) if b.data else ""
	if not _socket_registry.has(b_key):
		return center + Vector2(0.0, -28.0)
	var sockets: Array = _socket_registry[b_key]
	if sockets.is_empty():
		return center + Vector2(0.0, -28.0)

	var desired_dir := (target_world - center).normalized()
	var best_offset := Vector2(float(sockets[0]["u_px"]), float(sockets[0]["v_px"]))
	var best_score := -INF
	for s in sockets:
		var off := Vector2(float(s["u_px"]), float(s["v_px"]))
		var xy_dir := Vector2(off.x, off.y * 0.4 + 12.0).normalized()
		var score := xy_dir.dot(desired_dir)
		if score > best_score:
			best_score = score
			best_offset = off
	return center + best_offset

func generate_aerial_spans(z: int, bm: BuildingManager, lm: LayerManager, job: VisualChunkJob = null) -> Array[Dictionary]:
	last_generated_edges.clear()
	if not bm or not lm:
		return last_generated_edges

	var reach := int(MAX_SPAN_DIST)
	var region_rect := job.bounds.grow(reach + 2) if job else Rect2i()
	var cand_by_pos: Dictionary = {} # Vector2i -> Building
	var pos_list: Array[Vector2i] = []
	var affected := {}

	if job:
		var g_step := 0
		for bucket: Dictionary in bm.get_chunk_dicts_in_rect(z, region_rect):
			for b in bucket:
				g_step += 1
				if (g_step & 7) == 0 and job.expired() and not await job.resume_allowed():
					return []
				if is_instance_valid(b) and region_rect.has_point(b.grid_position) and is_qualifying_building(b):
					if not cand_by_pos.has(b.grid_position):
						cand_by_pos[b.grid_position] = b
						pos_list.append(b.grid_position)
						affected[b.grid_position] = true
			if job.expired() and not await job.resume_allowed():
				return []
	else:
		for b in bm.get_buildings_on_layer(z):
			if is_qualifying_building(b) and not cand_by_pos.has(b.grid_position):
				cand_by_pos[b.grid_position] = b
				pos_list.append(b.grid_position)
				affected[b.grid_position] = true

	pos_list.sort()
	var cand_count := pos_list.size()
	var candidates: Array[Building] = []
	candidates.resize(cand_count)
	var buckets: Dictionary = {}
	var bucket_size := reach
	for i in range(cand_count):
		if job and (i & 31) == 0 and job.expired() and not await job.resume_allowed():
			return []
		var p := pos_list[i]
		candidates[i] = cand_by_pos[p]
		var bk := Vector2i(floori(float(p.x) / bucket_size), floori(float(p.y) / bucket_size))
		if not buckets.has(bk):
			buckets[bk] = []
		buckets[bk].append(i)

	var pairs_by_distance := {}
	var pair_checks := 0
	var max_dist_sq := reach * reach # 196
	for i in range(cand_count):
		if job and (i & 15) == 0 and job.expired() and not await job.resume_allowed():
			return []
		var pa: Vector2i = pos_list[i]
		var bk := Vector2i(floori(float(pa.x) / bucket_size), floori(float(pa.y) / bucket_size))
		for bx in range(bk.x - 1, bk.x + 2):
			for by in range(bk.y - 1, bk.y + 2):
				var nbk := Vector2i(bx, by)
				if not buckets.has(nbk):
					continue
				for j: int in buckets[nbk]:
					if j <= i:
						continue
					pair_checks += 1
					if job and (pair_checks & 31) == 0 and job.expired() and not await job.resume_allowed():
						return []
					var pb: Vector2i = pos_list[j]
					var dx := pb.x - pa.x
					var dy := pb.y - pa.y
					var dsq := dx * dx + dy * dy
					if dsq < 9 or dsq > max_dist_sq:
						continue
					# O(1) midpoint & quarter-point Gabriel empty-circle rejection (exact for dist >= 3 and >= 4)
					if cand_by_pos.has(Vector2i(roundi((pa.x + pb.x) * 0.5), roundi((pa.y + pb.y) * 0.5))):
						continue
					if dsq >= 16:
						if cand_by_pos.has(Vector2i(roundi(pa.x + dx * 0.25), roundi(pa.y + dy * 0.25))):
							continue
						if cand_by_pos.has(Vector2i(roundi(pa.x + dx * 0.75), roundi(pa.y + dy * 0.75))):
							continue
					if not pairs_by_distance.has(dsq):
						pairs_by_distance[dsq] = []
					pairs_by_distance[dsq].append(Vector2i(i, j))

	var distances := pairs_by_distance.keys()
	distances.sort()

	var degrees := PackedInt32Array()
	degrees.resize(cand_count)
	var outgoing_angles: Dictionary = {}
	var accepted_edges: Array[Dictionary] = []
	var edge_buckets: Dictionary = {} # Vector2i -> Array[Dictionary]

	var loop_counter := 0
	for distance_sq: int in distances:
		var r_sq: float = float(distance_sq) * 0.25
		var dist_val: float = sqrt(float(distance_sq))
		for ij: Vector2i in pairs_by_distance[distance_sq]:
			loop_counter += 1
			if job and (loop_counter & 7) == 0 and job.expired() and not await job.resume_allowed():
				return []
			var i := ij.x
			var j := ij.y
			if degrees[i] >= MAX_DEGREE or degrees[j] >= MAX_DEGREE:
				continue

			var pos_a := Vector2(pos_list[i])
			var pos_b := Vector2(pos_list[j])
			var m := (pos_a + pos_b) * 0.5

			# Gabriel empty-circle check using neighboring buckets intersecting disk [m - r, m + r]
			var r_val := dist_val * 0.5
			var circle_empty := true
			var b_min := Vector2i(floori((m.x - r_val) / bucket_size), floori((m.y - r_val) / bucket_size))
			var b_max := Vector2i(floori((m.x + r_val) / bucket_size), floori((m.y + r_val) / bucket_size))
			for bx in range(b_min.x, b_max.x + 1):
				for by in range(b_min.y, b_max.y + 1):
					var nbk := Vector2i(bx, by)
					if not buckets.has(nbk):
						continue
					for k_idx: int in buckets[nbk]:
						if k_idx == i or k_idx == j:
							continue
						if Vector2(pos_list[k_idx]).distance_squared_to(m) < (r_sq - 0.05):
							circle_empty = false
							break
					if not circle_empty:
						break
				if not circle_empty:
					break
			if not circle_empty:
				continue

			var dir_ab := (pos_b - pos_a) / dist_val
			var angle_ab := dir_ab.angle()
			var angle_ba := (-dir_ab).angle()

			var angles_a: Array = outgoing_angles.get(i, [])
			var angles_b: Array = outgoing_angles.get(j, [])
			var angle_ok := true
			for ang in angles_a:
				if abs(wrapf(angle_ab - float(ang), -PI, PI)) < MIN_ANGLE_RAD:
					angle_ok = false
					break
			if not angle_ok:
				continue
			for ang in angles_b:
				if abs(wrapf(angle_ba - float(ang), -PI, PI)) < MIN_ANGLE_RAD:
					angle_ok = false
					break
			if not angle_ok:
				continue

			var b_a := candidates[i]
			var b_b := candidates[j]
			var intersects := false
			var mbk := Vector2i(floori(m.x / bucket_size), floori(m.y / bucket_size))
			for bx in range(mbk.x - 1, mbk.x + 2):
				for by in range(mbk.y - 1, mbk.y + 2):
					var ebk := Vector2i(bx, by)
					if not edge_buckets.has(ebk):
						continue
					for edge: Dictionary in edge_buckets[ebk]:
						if b_a == edge.a or b_a == edge.b or b_b == edge.a or b_b == edge.b:
							continue
						if Geometry2D.segment_intersects_segment(pos_a, pos_b, edge.pos_a, edge.pos_b) != null:
							intersects = true
							break
					if intersects:
						break
				if intersects:
					break
			if intersects:
				continue

			var pair_dict := {
				"a": b_a,
				"b": b_b,
				"pos_a": pos_a,
				"pos_b": pos_b,
				"dist": dist_val
			}
			accepted_edges.append(pair_dict)
			if not edge_buckets.has(mbk):
				edge_buckets[mbk] = []
			edge_buckets[mbk].append(pair_dict)
			degrees[i] += 1
			degrees[j] += 1
			angles_a.append(angle_ab)
			angles_b.append(angle_ba)
			outgoing_angles[i] = angles_a
			outgoing_angles[j] = angles_b

			last_generated_edges.append({
				"a": b_a.grid_position,
				"b": b_b.grid_position,
				"dist": dist_val
			})

	await _render_catenary_spans(z, accepted_edges, lm, job, affected)
	return last_generated_edges

func _classify_span_style(b_a: Building, b_b: Building) -> Dictionary:
	var id_a := b_a.data.id if b_a.data else &""
	var id_b := b_b.data.id if b_b.data else &""
	if id_a in [&"fusion_reactor", &"positron_accelerator"] or id_b in [&"fusion_reactor", &"positron_accelerator"]:
		return {"width": 5.5, "color": Color(0.16, 0.17, 0.20, 0.96)}
	if id_a in [&"sensor_tower", &"autocannon_turret", &"heavy_railgun"] or id_b in [&"sensor_tower", &"autocannon_turret", &"heavy_railgun"]:
		return {"width": 3.5, "color": Color(0.24, 0.27, 0.31, 0.92)}
	return {"width": 4.2, "color": Color(0.19, 0.21, 0.25, 0.95)}

func _render_catenary_spans(z: int, edges: Array[Dictionary], lm: LayerManager, job: VisualChunkJob, affected: Dictionary) -> void:
	var layer_data = lm.get_layer_data(z) if lm.has_method("get_layer_data") else null
	var tml: TileMapLayer = layer_data.tile_map_layer if layer_data else null
	if not tml:
		return
	var aerial_decor: Node2D = tml.get_node_or_null("AerialDecor")
	if not aerial_decor:
		return

	var active_keys: Dictionary = {}
	var changed := false
	for edge in edges:
		if job and job.expired() and not await job.resume_allowed():
			return
		var b_a: Building = edge.a
		var b_b: Building = edge.b
		var p1 := b_a.grid_position
		var p2 := b_b.grid_position
		var a_first := p1.x < p2.x or (p1.x == p2.x and p1.y <= p2.y)
		var b_first := b_a if a_first else b_b
		var b_second := b_b if a_first else b_a
		var k := "%d_%d_%d_%d_%d" % [z, b_first.grid_position.x, b_first.grid_position.y, b_second.grid_position.x, b_second.grid_position.y]
		active_keys[k] = true

		var center_a := _get_building_center(b_first, tml)
		var center_b := _get_building_center(b_second, tml)
		var origin_a := _pick_roof_socket(b_first, center_b, tml)
		var origin_b := _pick_roof_socket(b_second, center_a, tml)
		var sag_amt: float = edge.dist * 4.5
		var style := _classify_span_style(b_first, b_second)
		var entry := {
			"z": z,
			"origin_a": origin_a,
			"origin_b": origin_b,
			"sag": sag_amt,
			"width": style["width"],
			"color": style["color"],
		}
		var prev = _active_spans.get(k, null)
		if prev == null or prev["origin_a"] != origin_a or prev["origin_b"] != origin_b or prev["sag"] != sag_amt:
			_active_spans[k] = entry
			changed = true

	var keys_to_remove: Array[String] = []
	for k in _active_spans.keys():
		if not k.begins_with("%d_" % z) or active_keys.has(k):
			continue
		if job:
			var parts: PackedStringArray = k.split("_")
			var pa := Vector2i(parts[1].to_int(), parts[2].to_int())
			var pb := Vector2i(parts[3].to_int(), parts[4].to_int())
			if not (affected.has(pa) or affected.has(pb) or job.bounds.has_point(pa) or job.bounds.has_point(pb)):
				continue
		keys_to_remove.append(k)
	for k in keys_to_remove:
		_active_spans.erase(k)
		changed = true

	if changed or not _span_meshes.has(z) or not is_instance_valid(_span_meshes.get(z)):
		_flush_layer_multimesh(z, aerial_decor)

func _flush_layer_multimesh(z: int, aerial_decor: Node2D) -> void:
	var layer_entries: Array[Dictionary] = []
	var prefix := "%d_" % z
	for k: String in _active_spans.keys():
		if k.begins_with(prefix):
			layer_entries.append(_active_spans[k])

	var mmi: MultiMeshInstance2D = _span_meshes.get(z, null)
	if layer_entries.is_empty():
		if is_instance_valid(mmi):
			if mmi.get_parent():
				mmi.get_parent().remove_child(mmi)
			mmi.free()
		_span_meshes.erase(z)
		return

	if not is_instance_valid(mmi):
		mmi = MultiMeshInstance2D.new()
		mmi.name = "AerialSpanMesh"
		if _catenary_material:
			mmi.material = _catenary_material
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_2D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _ribbon_mesh
		mmi.multimesh = mm
		aerial_decor.add_child(mmi)
		_span_meshes[z] = mmi

	var multimesh := mmi.multimesh
	multimesh.instance_count = layer_entries.size()
	for i in range(layer_entries.size()):
		var info: Dictionary = layer_entries[i]
		var p_a: Vector2 = info["origin_a"]
		var p_b: Vector2 = info["origin_b"]
		var delta := p_b - p_a
		multimesh.set_instance_transform_2d(i, Transform2D(0.0, (p_a + p_b) * 0.5))
		multimesh.set_instance_custom_data(i, Color(delta.x, delta.y, info["sag"], info["width"]))
		multimesh.set_instance_color(i, info["color"])

func forget_layer(z: int) -> void:
	for k: String in _active_spans.keys():
		if k.begins_with("%d_" % z):
			_active_spans.erase(k)
	_span_meshes.erase(z)

func clear_all() -> void:
	for mmi in _span_meshes.values():
		if is_instance_valid(mmi):
			if mmi.get_parent():
				mmi.get_parent().remove_child(mmi)
			mmi.free()
	_span_meshes.clear()
	_active_spans.clear()
	last_generated_edges.clear()
