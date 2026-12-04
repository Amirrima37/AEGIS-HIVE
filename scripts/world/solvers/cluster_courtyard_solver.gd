class_name ClusterAndCourtyardSolver
extends RefCounted

const DistrictLighting = preload("res://scripts/world/solvers/district_lighting.gd")

## ClusterAndCourtyardSolver
## Handles Phase B:
##  - Dual-Grid habitation seam stitching via TileMapDual (HabDualGrid)
##  - 2x2 macro-proxy ("Complex Promotion") with hide_base_sprite & habitation_block_2x2.png
## Handles Phase C:
##  - Bounded BFS courtyards (area <= 36) & open "П"-pockets (alcoves)
##  - Stratum 0 batching through FloorDecorBatcher (plazas & GPU spinning turbines)

const MAX_AREA := 36
const DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const DUAL_ATLAS_PATH := "res://assets/sprites/decor/hab_dual_seams_atlas.png"
const TileMapDualScript = preload("res://addons/TileMapDual/tile_map_dual.gd")
const TerrainPresetScript = preload("res://addons/TileMapDual/terrain_preset.gd")

var floor_decor_batcher: FloorDecorBatcher = null

# Active 2x2 habitation proxy nodes: String -> Sprite2D (key: "z_x_y")
var _active_macro_habs: Dictionary = {}
# Active Dual-Grid TileMapDual nodes: int (z) -> TileMapDual
var _active_hab_dual_grids: Dictionary = {}
# Tracked habitation tiles currently painted in HabDualGrid per z: int -> Dictionary[Vector2i, bool]
var _painted_hab_cells: Dictionary = {}

# Active courtyard & alcove decor metadata records: String -> Dictionary (key: "z_x_y" / "alcove_z_x_y")
var _active_courtyard_decor: Dictionary = {}

var last_detected_courtyards: Array[Dictionary] = []
var last_detected_alcoves: Array[Vector2i] = []

var _hab_2x2_tex: Texture2D = null
var _hab_dual_tileset: TileSet = null

func _init(shared_batcher: FloorDecorBatcher = null) -> void:
	floor_decor_batcher = shared_batcher if shared_batcher != null else FloorDecorBatcher.new()
	if ResourceLoader.exists("res://assets/sprites/buildings/habitation_block_2x2.png"):
		_hab_2x2_tex = load("res://assets/sprites/buildings/habitation_block_2x2.png") as Texture2D
	_get_hab_dual_tileset()

func _get_hab_dual_tileset() -> TileSet:
	if _hab_dual_tileset != null:
		return _hab_dual_tileset
	if not ResourceLoader.exists(DUAL_ATLAS_PATH):
		return null
	var tex := load(DUAL_ATLAS_PATH) as Texture2D
	if not tex:
		return null

	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(128, 64)
	TerrainPresetScript._do_init_terrains(ts)
	TerrainPresetScript._do_new_terrain(ts, "hab_seam")

	var atlas := TileSetAtlasSource.new()
	atlas.texture = tex
	atlas.texture_region_size = Vector2i(128, 128)
	ts.add_source(atlas, 0)

	var preset: Dictionary = TerrainPresetScript.PRESETS[TerrainPresetScript.Topology.SQUARE]["Standard"]
	TerrainPresetScript._do_write_preset(atlas, 1, 1, 0, preset) # Neighborhood.ISOMETRIC == 1
	for seq_tile: Vector2i in preset["layers"][0]:
		var td: TileData = atlas.get_tile_data(seq_tile, 0)
		if td:
			td.texture_origin = Vector2i(0, 32)
			td.y_sort_origin = 16
	_hab_dual_tileset = ts
	return _hab_dual_tileset

func _ensure_hab_dual_grid(z: int, lm: LayerManager) -> Node:
	var existing: Node = _active_hab_dual_grids.get(z, null)
	if is_instance_valid(existing):
		return existing
	var ts := _get_hab_dual_tileset()
	if not ts:
		return null
	var layer_data = lm.get_layer_data(z) if lm.has_method("get_layer_data") else null
	var tml: TileMapLayer = layer_data.tile_map_layer if layer_data else null
	if not tml:
		return null
	var parent_node: Node2D = tml.get_node_or_null("Buildings")
	if parent_node == null:
		parent_node = tml

	var tmd: TileMapLayer = TileMapDualScript.new()
	tmd.name = "HabDualGrid_%d" % z
	tmd.tile_set = ts
	tmd.y_sort_enabled = true
	tmd.z_index = 0
	parent_node.add_child(tmd)
	# Initialize DisplayLayer synchronously so callers and tests observe tiles on the same frame.
	if tmd._tileset_watcher and tmd._display:
		tmd._tileset_watcher._update_tileset()
		tmd._tileset_watcher.check_flags()
		tmd._display.y_sort_enabled = true
		tmd._display.terrain.read_tileset(ts)
		tmd._display._terrain_changed()
		for dl_child in tmd._display.get_children():
			if dl_child is CanvasItem and "y_sort_enabled" in dl_child:
				dl_child.y_sort_enabled = true
	_active_hab_dual_grids[z] = tmd
	if not _painted_hab_cells.has(z):
		_painted_hab_cells[z] = {}
	return tmd

func _flush_dual_grid_batch(tmd: Node, edited: Array[Vector2i]) -> void:
	if edited.is_empty():
		return
	if tmd._display and tmd._display.get_child_count() > 0:
		tmd._display.cached_cells.update(tmd, edited)
		for child in tmd._display.get_children():
			if child.has_method("update_tiles"):
				child.update_tiles(tmd._display.cached_cells, edited)

func _sync_hab_dual_grid(z: int, habs: Dictionary, lm: LayerManager, job: VisualChunkJob) -> void:
	if habs.is_empty() and not _active_hab_dual_grids.has(z):
		return
	var tmd = _ensure_hab_dual_grid(z, lm)
	if tmd == null:
		return
	var painted: Dictionary = _painted_hab_cells.get(z, {})
	var batch: Array[Vector2i] = []

	for pos: Vector2i in habs.keys():
		if not painted.has(pos):
			tmd.draw_cell(pos, 1)
			painted[pos] = true
			batch.append(pos)
			if job and batch.size() >= 16:
				_flush_dual_grid_batch(tmd, batch)
				batch.clear()
				if job.expired() and not await job.resume_allowed():
					_painted_hab_cells[z] = painted
					return

	var to_erase: Array[Vector2i] = []
	for pos: Vector2i in painted.keys():
		if job and not job.bounds.grow(1).has_point(pos):
			continue
		if not habs.has(pos):
			to_erase.append(pos)
	for pos in to_erase:
		tmd.erase_cell(pos)
		painted.erase(pos)
		batch.append(pos)
		if job and batch.size() >= 16:
			_flush_dual_grid_batch(tmd, batch)
			batch.clear()
			if job.expired() and not await job.resume_allowed():
				_painted_hab_cells[z] = painted
				return

	_painted_hab_cells[z] = painted
	_flush_dual_grid_batch(tmd, batch)

func get_hab_dual_grid(z: int) -> TileMapLayer:
	var node = _active_hab_dual_grids.get(z, null)
	return node if is_instance_valid(node) else null

# --- PHASE B: HABITATION 2x2 PROXY & DUAL-GRID SEAMS ---

func solve_habitation_clusters(z: int, bm: BuildingManager, lm: LayerManager, job: VisualChunkJob = null, precollected: Array[Building] = []) -> void:
	if not bm or not lm:
		return
	var scope_rect: Rect2i = job.bounds.grow(2) if job else Rect2i()
	var buildings: Array[Building] = precollected if not precollected.is_empty() else (bm.get_buildings_in_rect(z, scope_rect) if job else bm.get_buildings_on_layer(z))
	var habs: Dictionary = {}

	var scan_step := 0
	for b in buildings:
		scan_step += 1
		if job and (scan_step & 7) == 0 and job.expired() and not await job.resume_allowed():
			return
		if not is_instance_valid(b) or not b.data:
			continue
		if job and not precollected.is_empty() and not scope_rect.has_point(b.grid_position):
			continue
		if b.data.id == &"habitation_block":
			habs[b.grid_position] = b

	# 1. Dual-Grid seams across adjacent habitation blocks via TileMapDual
	await _sync_hab_dual_grid(z, habs, lm, job)
	if job and job.cancelled:
		return

	# 2. Detect non-overlapping 2x2 Habitation Blocks (Complex Promotion)
	var sorted_positions := habs.keys()
	sorted_positions.sort()
	var covered_in_2x2: Dictionary = {}
	var detected_2x2: Dictionary = {}
	var pos_step := 0
	for pos: Vector2i in sorted_positions:
		pos_step += 1
		if job and (pos_step & 15) == 0 and job.expired() and not await job.resume_allowed():
			return
		var p10: Vector2i = pos + Vector2i(1, 0)
		var p01: Vector2i = pos + Vector2i(0, 1)
		var p11: Vector2i = pos + Vector2i(1, 1)
		if covered_in_2x2.has(pos) or covered_in_2x2.has(p10) or covered_in_2x2.has(p01) or covered_in_2x2.has(p11):
			continue
		if habs.has(p10) and habs.has(p01) and habs.has(p11):
			covered_in_2x2[pos] = true
			covered_in_2x2[p10] = true
			covered_in_2x2[p01] = true
			covered_in_2x2[p11] = true
			detected_2x2["%d_%d_%d" % [z, pos.x, pos.y]] = pos

	for pos in habs.keys():
		if job and not job.bounds.has_point(pos):
			continue
		var hab: Building = habs[pos]
		if is_instance_valid(hab):
			hab.hide_base_sprite = covered_in_2x2.has(pos)

	var keys_to_remove: Array[String] = []
	for k in _active_macro_habs.keys():
		if (job.owns_key(k, z) if job else k.begins_with("%d_" % z)) and not detected_2x2.has(k):
			keys_to_remove.append(k)
	for k in keys_to_remove:
		var node: Node2D = _active_macro_habs[k]
		if is_instance_valid(node):
			if node.get_parent():
				node.get_parent().remove_child(node)
			node.free()
		_active_macro_habs.erase(k)

	var layer_data = lm.get_layer_data(z) if lm.has_method("get_layer_data") else null
	var tml: TileMapLayer = layer_data.tile_map_layer if layer_data else null
	var b_container = tml.get_node_or_null("Buildings") if tml else null
	var target_parent: Node2D = b_container if b_container else tml

	for k in detected_2x2.keys():
		if job and not job.owns_key(k, z):
			continue
		if _active_macro_habs.has(k) and is_instance_valid(_active_macro_habs[k]):
			continue
		if not tml or not target_parent:
			continue
		var p00: Vector2i = detected_2x2[k]
		var proxy := Sprite2D.new()
		proxy.name = "MacroHab2x2_%d_%d" % [p00.x, p00.y]
		BuildingData.set_sprite_art(proxy, _hab_2x2_tex)
		proxy.position = (tml.map_to_local(p00) + tml.map_to_local(p00 + Vector2i(1, 1))) * 0.5
		BuildingData.align_sprite_base(proxy, 67.0)
		target_parent.add_child(proxy)
		var members: Array[Building] = [habs[p00], habs[p00 + Vector2i.RIGHT],
			habs[p00 + Vector2i.DOWN], habs[p00 + Vector2i.ONE]]
		DistrictLighting.apply_to(proxy, members, 1)
		_active_macro_habs[k] = proxy

# --- PHASE C: BOUNDED BFS COURTYARDS & ALCOVES ---

func solve_courtyards_and_alcoves(z: int, bm: BuildingManager, lm: LayerManager, job: VisualChunkJob = null, precollected: Array[Building] = []) -> void:
	if not bm or not lm:
		return
	last_detected_courtyards.clear()
	last_detected_alcoves.clear()

	var layer_data = lm.get_layer_data(z) if lm.has_method("get_layer_data") else null
	var tml: TileMapLayer = layer_data.tile_map_layer if layer_data else null
	if not tml:
		return

	var visited: Dictionary = {}
	var seed_bounds: Rect2i = job.bounds.grow(4) if job else tml.get_used_rect()
	var search_bounds: Rect2i = job.bounds.grow(10) if job else tml.get_used_rect()
	var cand_scope: Rect2i = seed_bounds.grow(2)
	var src_buildings: Array[Building] = precollected if not precollected.is_empty() else bm.get_buildings_in_rect(z, cand_scope)
	var candidates := {}
	var cand_step := 0
	for b in src_buildings:
		cand_step += 1
		if job and (cand_step & 15) == 0 and job.expired() and not await job.resume_allowed():
			return
		if not is_instance_valid(b) or not b.data:
			continue
		if job and not precollected.is_empty() and not cand_scope.has_point(b.grid_position):
			continue
		var footprint := Rect2i(b.grid_position, b.data.tile_size)
		for x in range(footprint.position.x - 1, footprint.end.x + 1):
			for y in range(footprint.position.y - 1, footprint.end.y + 1):
				var p := Vector2i(x, y)
				if seed_bounds.has_point(p) and not footprint.has_point(p) and tml.get_cell_source_id(p) >= 0:
					candidates[p] = true

	var detected_decor_keys: Dictionary = {}
	var seed_val: int = 1337
	var main_loop := Engine.get_main_loop()
	if main_loop is SceneTree and main_loop.root and main_loop.root.has_node("GameState"):
		var gs = main_loop.root.get_node("GameState")
		if gs and "world_seed" in gs:
			seed_val = gs.world_seed

	var step_count := 0
	for cell: Vector2i in candidates:
		step_count += 1
		if job and (step_count & 7) == 0 and job.expired() and not await job.resume_allowed():
			return
		if bm.get_building_at(z, cell) != null:
			continue

		var building_neighbors := 0
		var has_void_neighbor := false
		for d in DIRS:
			var neighbor: Vector2i = cell + d
			if tml.get_cell_source_id(neighbor) < 0:
				has_void_neighbor = true
			elif bm.get_building_at(z, neighbor) != null:
				building_neighbors += 1
		var is_alcove := building_neighbors == 3 and not has_void_neighbor

		# 1. Open "П"-pocket: the fourth side opens onto a tile of the same slab.
		if is_alcove:
			last_detected_alcoves.append(cell)

		# 2. Bounded BFS Closed Courtyard Search
		var cell_in_closed_courtyard := false
		if building_neighbors > 0 and not visited.has(cell):
			var queue: Array[Vector2i] = [cell]
			var seen := {cell: true}
			var cluster: Array[Vector2i] = []
			var is_closed := true

			while not queue.is_empty():
				if job and (cluster.size() & 15) == 0 and job.expired() and not await job.resume_allowed():
					return
				var curr: Vector2i = queue.pop_front()
				cluster.append(curr)

				if cluster.size() > MAX_AREA:
					is_closed = false
					break

				for d in DIRS:
					var next_pos: Vector2i = curr + d
					if tml.get_cell_source_id(next_pos) < 0 or visited.has(next_pos):
						is_closed = false
						continue
					if bm.get_building_at(z, next_pos) != null:
						continue
					if not search_bounds.has_point(next_pos) and job != null:
						is_closed = false
						continue
					if not seen.has(next_pos):
						seen[next_pos] = true
						queue.append(next_pos)

			visited.merge(seen)
			if is_closed and cluster.size() <= MAX_AREA:
				cell_in_closed_courtyard = true
				cluster.sort()
				last_detected_courtyards.append({
					"area": cluster.size(),
					"cells": cluster,
					"is_closed": true
				})
				var center_cell: Vector2i = cluster[0]
				var dec_key := "courtyard_%d_%d_%d" % [z, center_cell.x, center_cell.y]
				detected_decor_keys[dec_key] = true
				var world_pos := tml.map_to_local(center_cell) + Vector2(0, -16)
				var h := SectorAddressingService.hash_cell(z, center_cell.x, center_cell.y, 0x71A2, seed_val)
				var wear := 0.88 + float(h % 20) * 0.01
				if cluster.size() <= 2:
					var speed := 1.4 + float((h >> 5) % 10) * 0.1
					var phase := float((h >> 9) % 100) * 0.01
					floor_decor_batcher.set_turbine_item(z, dec_key, world_pos, speed, phase, wear)
					_active_courtyard_decor[dec_key] = {"kind": "turbine", "cell": center_cell}
				else:
					floor_decor_batcher.set_static_item(z, dec_key, world_pos, 0.5, 0.0, wear)
					_active_courtyard_decor[dec_key] = {"kind": "static", "cell": center_cell}

		# If this is an open alcove (3 walls, 1 opening), spawn an industrial alcove vent turbine
		if is_alcove and not cell_in_closed_courtyard:
			var alc_key := "alcove_%d_%d_%d" % [z, cell.x, cell.y]
			detected_decor_keys[alc_key] = true
			var world_pos := tml.map_to_local(cell) + Vector2(0, -16)
			var h := SectorAddressingService.hash_cell(z, cell.x, cell.y, 0x33D9, seed_val)
			floor_decor_batcher.set_turbine_item(
				z, alc_key, world_pos, 1.8 + float((h >> 3) % 8) * 0.1, float((h >> 7) % 100) * 0.01, 0.92
			)
			_active_courtyard_decor[alc_key] = {"kind": "turbine", "cell": cell}

	# Remove vanished courtyard & alcove decor keys in scope
	var to_remove: Array[String] = []
	for k in _active_courtyard_decor.keys():
		var info: Dictionary = _active_courtyard_decor[k]
		var prefix_z: String = ("alcove_%d_" % z) if k.begins_with("alcove_") else ("courtyard_%d_" % z)
		if k.begins_with(prefix_z) and seed_bounds.has_point(info["cell"]) and not detected_decor_keys.has(k):
			to_remove.append(k)
	for k in to_remove:
		var info: Dictionary = _active_courtyard_decor[k]
		if info.get("kind") == "turbine":
			floor_decor_batcher.remove_turbine_item(z, k)
		else:
			floor_decor_batcher.remove_static_item(z, k)
		_active_courtyard_decor.erase(k)

func forget_layer(z: int) -> void:
	for k: String in _active_macro_habs.keys():
		if k.begins_with("%d_" % z):
			_active_macro_habs.erase(k)
	for k: String in _active_courtyard_decor.keys():
		if k.begins_with("courtyard_%d_" % z) or k.begins_with("alcove_%d_" % z):
			_active_courtyard_decor.erase(k)
	_active_hab_dual_grids.erase(z)
	_painted_hab_cells.erase(z)

func clear_all() -> void:
	for node in _active_macro_habs.values():
		if is_instance_valid(node):
			if node.get_parent():
				node.get_parent().remove_child(node)
			node.free()
	_active_macro_habs.clear()
	for tmd in _active_hab_dual_grids.values():
		if is_instance_valid(tmd):
			tmd.queue_free()
	_active_hab_dual_grids.clear()
	_painted_hab_cells.clear()
	_active_courtyard_decor.clear()
	last_detected_courtyards.clear()
	last_detected_alcoves.clear()
