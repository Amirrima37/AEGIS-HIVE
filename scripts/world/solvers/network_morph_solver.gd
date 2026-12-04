class_name NetworkMorphSolver
extends RefCounted

## NetworkMorphSolver
## Handles Phase A autotiling (straight/rot/corner sprites) for power_cable, conveyor, defense_wall.
## Handles Phase B:
##  - 2x2 substation promotion (substation_2x2.png)
##  - 2x2 sorting/boiler hub promotion (sorting_boiler_hub_2x2.png)
##  - Parallel conveyor staff walkways (conveyor_walkway.png / _rot.png)
##  - Split Factorio-style back_patch/front_patch cable-over-conveyor gantry overpasses

const DIR_N := Vector2i(0, -1) # 1
const DIR_E := Vector2i(1, 0)  # 2
const DIR_S := Vector2i(0, 1)  # 4
const DIR_W := Vector2i(-1, 0) # 8

const MASK_N := 1
const MASK_E := 2
const MASK_S := 4
const MASK_W := 8

const _DIR_LIST: Array[Vector2i] = [DIR_N, DIR_E, DIR_S, DIR_W]
const _BIT_LIST: Array[int] = [MASK_N, MASK_E, MASK_S, MASK_W]

# Diamond Down projects Godot N/E/S/W to screen NE/SE/SW/NW.
# The Blender corner arms start at -X and -Y (Godot W and S).
const _CORNER_SUFFIX_BY_MASK := {
	(MASK_S | MASK_W): "_corner",
	(MASK_E | MASK_S): "_corner_rot",
	(MASK_N | MASK_E): "_corner_rot2",
	(MASK_W | MASK_N): "_corner_rot3",
}

var _textures: Dictionary = {}

# Active Phase B visual nodes keyed by "z_x_y"
var _active_substations: Dictionary = {}
var _active_boiler_hubs: Dictionary = {}
var _active_walkways: Dictionary = {}
var _active_overpasses: Dictionary = {} # key -> {"back": Sprite2D, "front": Sprite2D}

func _init() -> void:
	for id in ["defense_wall", "power_cable", "conveyor"]:
		for suffix in ["", "_rot", "_corner", "_corner_rot", "_corner_rot2", "_corner_rot3"]:
			_get_texture("res://assets/sprites/buildings/%s%s.png" % [id, suffix])
	for path in [
		"res://assets/sprites/buildings/substation_2x2.png",
		"res://assets/sprites/buildings/sorting_boiler_hub_2x2.png",
		"res://assets/sprites/decor/conveyor_walkway.png",
		"res://assets/sprites/decor/conveyor_walkway_rot.png",
		"res://assets/sprites/decor/gantry_overpass_back.png",
		"res://assets/sprites/decor/gantry_overpass_front.png",
		"res://assets/sprites/decor/megastructure_decor_atlas.png",
	]:
		_get_texture(path)

func _get_texture(path: String) -> Texture2D:
	if _textures.has(path):
		return _textures[path]
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		_textures[path] = tex
		return tex
	return null

func get_conduit_mask(building: Building, bm: BuildingManager) -> int:
	if not is_instance_valid(building) or not building.data or not bm:
		return 0
	var b_id: StringName = building.data.id
	var z := building.z_level
	var pos := building.grid_position
	var mask := 0
	for k in range(4):
		var other: Building = bm.get_building_at(z, pos + _DIR_LIST[k])
		if is_instance_valid(other) and other.data:
			var other_id: StringName = other.data.id
			if other_id == b_id:
				mask |= _BIT_LIST[k]
			elif b_id == &"power_cable" and (other.data.energy_production > 0 or other.data.energy_consumption > 0 or other.data.network_type.begins_with("power")):
				mask |= _BIT_LIST[k]
			elif b_id == &"conveyor" and (other.data.materials_production > 0 or other.data.materials_consumption > 0 or other.data.ore_production > 0 or other.data.ore_consumption > 0 or other.data.network_type.begins_with("supply")):
				mask |= _BIT_LIST[k]
			elif b_id == &"defense_wall" and other_id == &"armor_deck":
				mask |= _BIT_LIST[k]
	return mask

func solve_conduit_autotile(building: Building, bm: BuildingManager) -> void:
	if not is_instance_valid(building) or not building.data:
		return
	var b_id: StringName = building.data.id
	if b_id != &"power_cable" and b_id != &"conveyor" and b_id != &"defense_wall":
		return

	var mask := get_conduit_mask(building, bm)
	var target_tex: Texture2D
	if mask != 0:
		var stem := "res://assets/sprites/buildings/%s" % b_id
		var suffix := ""
		if (mask & (MASK_E | MASK_W)) == 0:
			suffix = "_rot"
		elif (mask & (MASK_N | MASK_S)) != 0:
			# T and cross junctions reuse a corner whose arms both have neighbours.
			for corner_mask: int in _CORNER_SUFFIX_BY_MASK:
				if (mask & corner_mask) == corner_mask:
					suffix = _CORNER_SUFFIX_BY_MASK[corner_mask]
					break
		target_tex = _get_texture(stem + suffix + ".png")
	if target_tex == null:
		target_tex = building.data.get_orientation_sprite(building.orientation_step)

	if target_tex:
		building.set_autotile_sprite(target_tex)

func _detect_2x2_clusters(pos_map: Dictionary, z: int) -> Dictionary:
	var sorted_positions := pos_map.keys()
	sorted_positions.sort()
	var claimed: Dictionary = {}
	var detected: Dictionary = {}
	for p00: Vector2i in sorted_positions:
		var p10 := p00 + Vector2i(1, 0)
		var p01 := p00 + Vector2i(0, 1)
		var p11 := p00 + Vector2i(1, 1)
		if claimed.has(p00) or claimed.has(p10) or claimed.has(p01) or claimed.has(p11):
			continue
		if pos_map.has(p10) and pos_map.has(p01) and pos_map.has(p11):
			claimed[p00] = true
			claimed[p10] = true
			claimed[p01] = true
			claimed[p11] = true
			detected["%d_%d_%d" % [z, p00.x, p00.y]] = p00
	return {"clusters": detected, "claimed": claimed}

func _destroy_entry(entry: Variant) -> void:
	if entry is Dictionary:
		for v in entry.values():
			_destroy_entry(v)
	elif entry is Node and is_instance_valid(entry):
		if entry.get_parent():
			entry.get_parent().remove_child(entry)
		entry.free()

func _cleanup_stale(registry: Dictionary, desired: Dictionary, z: int, job: VisualChunkJob) -> void:
	var to_remove: Array[String] = []
	for k in registry.keys():
		if (job.owns_key(k, z) if job else k.begins_with("%d_" % z)) and not desired.has(k):
			to_remove.append(k)
	for k in to_remove:
		_destroy_entry(registry[k])
		registry.erase(k)

func _spawn_2x2_proxy(
	z: int,
	detected: Dictionary,
	registry: Dictionary,
	prefix: String,
	tex_path: String,
	lm: LayerManager,
	job: VisualChunkJob
) -> void:
	var layer_data = lm.get_layer_data(z) if lm.has_method("get_layer_data") else null
	var tml: TileMapLayer = layer_data.tile_map_layer if layer_data else null
	if not tml:
		return
	var target_parent: Node2D = tml.get_node_or_null("Buildings")
	if target_parent == null:
		target_parent = tml
	var tex := _get_texture(tex_path)
	for k in detected.keys():
		if job and job.expired() and not await job.resume_allowed():
			return
		if job and not job.owns_key(k, z):
			continue
		var existing = registry.get(k, null)
		if existing != null and is_instance_valid(existing):
			continue
		var p00: Vector2i = detected[k]
		var spr := Sprite2D.new()
		spr.name = "%s_%d_%d" % [prefix, p00.x, p00.y]
		BuildingData.set_sprite_art(spr, tex)
		spr.position = (tml.map_to_local(p00) + tml.map_to_local(p00 + Vector2i(1, 1))) * 0.5
		BuildingData.align_sprite_base(spr, 67.0)
		target_parent.add_child(spr)
		registry[k] = spr

func solve_substations_and_overpasses(z: int, bm: BuildingManager, lm: LayerManager, job: VisualChunkJob = null, precollected: Array[Building] = []) -> void:
	if not bm or not lm:
		return
	var layer_data = lm.get_layer_data(z) if lm.has_method("get_layer_data") else null
	var tml: TileMapLayer = layer_data.tile_map_layer if layer_data else null
	if not tml:
		return
	var buildings_container: Node2D = tml.get_node_or_null("Buildings")
	var parent_for_buildings: Node2D = buildings_container if buildings_container else tml

	var scope_rect: Rect2i = job.bounds.grow(1) if job else Rect2i()
	var buildings: Array[Building] = precollected if not precollected.is_empty() else (bm.get_buildings_in_rect(z, scope_rect) if job else bm.get_buildings_on_layer(z))
	var cables: Dictionary = {}
	var conveyors: Dictionary = {}
	var scan_step := 0
	for b in buildings:
		scan_step += 1
		if job and (scan_step & 7) == 0 and job.expired() and not await job.resume_allowed():
			return
		if not is_instance_valid(b) or not b.data:
			continue
		if job and not precollected.is_empty() and not scope_rect.has_point(b.grid_position):
			continue
		if b.data.id == &"power_cable":
			cables[b.grid_position] = b
		elif b.data.id == &"conveyor":
			conveyors[b.grid_position] = b

	# --- 1. 2x2 Substations (power_cable) & 2x2 Sorting Boiler Hubs (conveyor) ---
	var sub_res := _detect_2x2_clusters(cables, z)
	var detected_substations: Dictionary = sub_res["clusters"]
	var covered_cables: Dictionary = sub_res["claimed"]
	for pos in cables.keys():
		if job and not job.bounds.has_point(pos):
			continue
		var cable: Building = cables[pos]
		if is_instance_valid(cable):
			cable.hide_base_sprite = covered_cables.has(pos)
	_cleanup_stale(_active_substations, detected_substations, z, job)
	await _spawn_2x2_proxy(z, detected_substations, _active_substations, "Substation2x2", "res://assets/sprites/buildings/substation_2x2.png", lm, job)
	if job and job.cancelled:
		return

	if not conveyors.is_empty():
		var hub_res := _detect_2x2_clusters(conveyors, z)
		var detected_hubs: Dictionary = hub_res["clusters"]
		var covered_conveyors: Dictionary = hub_res["claimed"]
		for pos in conveyors.keys():
			if job and not job.bounds.has_point(pos):
				continue
			var conv: Building = conveyors[pos]
			if is_instance_valid(conv):
				conv.hide_base_sprite = covered_conveyors.has(pos)
		_cleanup_stale(_active_boiler_hubs, detected_hubs, z, job)
		await _spawn_2x2_proxy(z, detected_hubs, _active_boiler_hubs, "SortingBoilerHub2x2", "res://assets/sprites/buildings/sorting_boiler_hub_2x2.png", lm, job)
		if job and job.cancelled:
			return

		# --- 2. Parallel Conveyor Staff Walkways (0.3-0.6m catwalk over twin lanes) ---
		var detected_walkways: Dictionary = {}
		for pos: Vector2i in conveyors.keys():
			if job and job.expired() and not await job.resume_allowed():
				return
			if covered_conveyors.has(pos):
				continue
			var conv: Building = conveyors[pos]
			var mask := get_conduit_mask(conv, bm)
			var is_ew := (mask & (MASK_E | MASK_W)) != 0 and (mask & MASK_N) == 0
			var is_ns := (mask & (MASK_N | MASK_S)) != 0 and (mask & MASK_W) == 0
			if is_ew and (pos.x & 1) == 0:
				var pair_pos := pos + Vector2i(0, 1)
				if conveyors.has(pair_pos) and not covered_conveyors.has(pair_pos):
					var p_mask := get_conduit_mask(conveyors[pair_pos], bm)
					if (p_mask & (MASK_E | MASK_W)) != 0 and (p_mask & MASK_S) == 0:
						detected_walkways["%d_%d_%d" % [z, pos.x, pos.y]] = {
							"p1": pos, "p2": pair_pos, "tex": "res://assets/sprites/decor/conveyor_walkway.png"
						}
			elif is_ns and (pos.y & 1) == 0:
				var pair_pos := pos + Vector2i(1, 0)
				if conveyors.has(pair_pos) and not covered_conveyors.has(pair_pos):
					var p_mask := get_conduit_mask(conveyors[pair_pos], bm)
					if (p_mask & (MASK_N | MASK_S)) != 0 and (p_mask & MASK_E) == 0:
						detected_walkways["%d_%d_%d" % [z, pos.x, pos.y]] = {
							"p1": pos, "p2": pair_pos, "tex": "res://assets/sprites/decor/conveyor_walkway_rot.png"
						}
		_cleanup_stale(_active_walkways, detected_walkways, z, job)
		for k in detected_walkways.keys():
			if job and job.expired() and not await job.resume_allowed():
				return
			if job and not job.owns_key(k, z):
				continue
			if _active_walkways.has(k) and is_instance_valid(_active_walkways[k]):
				continue
			var info: Dictionary = detected_walkways[k]
			var wk := Sprite2D.new()
			wk.name = "StaffWalkway_%s" % k
			wk.texture = _get_texture(info["tex"])
			wk.position = (tml.map_to_local(info["p1"]) + tml.map_to_local(info["p2"])) * 0.5
			wk.offset = Vector2(0, -32)
			wk.z_index = 2
			parent_for_buildings.add_child(wk)
			_active_walkways[k] = wk

		# --- 3. Split Factorio back_patch / front_patch Overpass Gantries ---
		var detected_overpasses: Dictionary = {}
		for c_pos: Vector2i in conveyors.keys():
			if job and job.expired() and not await job.resume_allowed():
				return
			if covered_conveyors.has(c_pos):
				continue
			for d in [DIR_N, DIR_E, DIR_S, DIR_W]:
				if cables.has(c_pos + d):
					detected_overpasses["%d_%d_%d" % [z, c_pos.x, c_pos.y]] = c_pos
					break
		_cleanup_stale(_active_overpasses, detected_overpasses, z, job)

		var back_tex := _get_texture("res://assets/sprites/decor/gantry_overpass_back.png")
		var front_tex := _get_texture("res://assets/sprites/decor/gantry_overpass_front.png")
		for k in detected_overpasses.keys():
			if job and job.expired() and not await job.resume_allowed():
				return
			if job and not job.owns_key(k, z):
				continue
			var existing = _active_overpasses.get(k, null)
			if existing is Dictionary and is_instance_valid(existing.get("front")):
				continue
			var c_pos: Vector2i = detected_overpasses[k]
			var base_local := tml.map_to_local(c_pos)

			# back_patch sits behind conveyor (y_sort at base_local.y - 1) on Stratum 1
			var back_spr := Sprite2D.new()
			back_spr.name = "OverpassBack_%d_%d" % [c_pos.x, c_pos.y]
			back_spr.texture = back_tex
			back_spr.position = base_local + Vector2(0, -1)
			back_spr.offset = Vector2(0, -53)
			parent_for_buildings.add_child(back_spr)

			# front_patch renders overhead beam, cable tray & foreground pier on Stratum 2
			var front_spr := Sprite2D.new()
			front_spr.name = "OverpassFront_%d_%d" % [c_pos.x, c_pos.y]
			front_spr.texture = front_tex
			front_spr.position = base_local
			front_spr.offset = Vector2(0, -53)
			front_spr.z_index = 2
			parent_for_buildings.add_child(front_spr)

			_active_overpasses[k] = {"back": back_spr, "front": front_spr}
	else:
		_cleanup_stale(_active_boiler_hubs, {}, z, job)
		_cleanup_stale(_active_walkways, {}, z, job)
		_cleanup_stale(_active_overpasses, {}, z, job)

func forget_layer(z: int) -> void:
	for registry in [_active_overpasses, _active_substations, _active_boiler_hubs, _active_walkways]:
		for key: String in registry.keys():
			if key.begins_with("%d_" % z):
				registry.erase(key)

func clear_all() -> void:
	for registry in [_active_substations, _active_boiler_hubs, _active_walkways, _active_overpasses]:
		for entry in registry.values():
			_destroy_entry(entry)
		registry.clear()
