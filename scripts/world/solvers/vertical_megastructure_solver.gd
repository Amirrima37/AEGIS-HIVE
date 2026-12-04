class_name VerticalMegastructureSolver
extends RefCounted

## VerticalMegastructureSolver
## Handles Phase C & D:
##  - Slab edge cantilever brackets/rebar on outer void rims (!has_tile) via FloorDecorBatcher MultiMesh2D
##  - Cutout deck ventilation turbines on upper/underground platforms (z != 0) via FloorDecorBatcher MultiMesh2D
##  - Through-layer vertical pipe/cable risers attached to ShaftElevator & support_pillar

const RISER_TEX_PATH := "res://assets/sprites/decor/vertical_riser.png"
const CHUNK_SIZE := 16

var floor_decor_batcher: FloorDecorBatcher = null

# key ("z_x_y") -> metadata Dictionary (tracked for tests & incremental diff)
var _active_edge_decor: Dictionary = {}
var _active_cutout_turbines: Dictionary = {}
# key ("z_x_y") -> Sprite2D
var _active_risers: Dictionary = {}

# Per-layer spatial index of rim cells by chunk Vector2i -> Array[Vector2i]
var _rim_chunks_by_layer: Dictionary = {}
var _riser_tex: Texture2D = null

var last_detected_edges: Array[Vector2i] = []

func _init(shared_batcher: FloorDecorBatcher = null) -> void:
	floor_decor_batcher = shared_batcher if shared_batcher != null else FloorDecorBatcher.new()
	if ResourceLoader.exists(RISER_TEX_PATH):
		_riser_tex = load(RISER_TEX_PATH) as Texture2D

func _ensure_rim_index(z: int, layer: LayerData) -> Dictionary:
	if _rim_chunks_by_layer.has(z):
		return _rim_chunks_by_layer[z]
	var by_chunk: Dictionary = {}
	for cell: Vector2i in layer.rim_cells:
		var ck := Vector2i(floori(float(cell.x) / CHUNK_SIZE), floori(float(cell.y) / CHUNK_SIZE))
		if not by_chunk.has(ck):
			by_chunk[ck] = []
		by_chunk[ck].append(cell)
	_rim_chunks_by_layer[z] = by_chunk
	return by_chunk

func solve_slab_edges(z: int, lm: LayerManager, job: VisualChunkJob = null, bm: BuildingManager = null) -> void:
	var layer := lm.get_layer_data(z)
	if not layer or not is_instance_valid(layer.tile_map_layer):
		return
	var tml := layer.tile_map_layer
	if not job:
		last_detected_edges.assign(layer.rim_cells)

	var rim_index := _ensure_rim_index(z, layer)
	var cells_to_visit: Array = []
	if job:
		var min_cx := floori(float(job.bounds.position.x) / CHUNK_SIZE)
		var max_cx := floori(float(job.bounds.end.x - 1) / CHUNK_SIZE)
		var min_cy := floori(float(job.bounds.position.y) / CHUNK_SIZE)
		var max_cy := floori(float(job.bounds.end.y - 1) / CHUNK_SIZE)
		for cx in range(min_cx, max_cx + 1):
			for cy in range(min_cy, max_cy + 1):
				var ck := Vector2i(cx, cy)
				if rim_index.has(ck):
					cells_to_visit.append_array(rim_index[ck])
	else:
		cells_to_visit = layer.rim_cells

	var seed_val := _get_world_seed()
	var step := 0
	for cell: Vector2i in cells_to_visit:
		step += 1
		if job and (step & 7) == 0 and job.expired() and not await job.resume_allowed():
			return
		if job and not job.bounds.has_point(cell):
			continue
		var edge_key := "edge_%d_%d_%d" % [z, cell.x, cell.y]
		if not _active_edge_decor.has(edge_key):
			var world_pos := tml.map_to_local(cell) + Vector2(0, 16)
			var h := SectorAddressingService.hash_cell(z, cell.x, cell.y, 0x2F01, seed_val)
			var wear := 0.88 + float(h % 20) * 0.01
			floor_decor_batcher.set_static_item(z, edge_key, world_pos, 0.0, 0.5, wear)
			_active_edge_decor[edge_key] = {"cell": cell}

	# Deck cutout ventilation turbines on elevated/underground slabs (z != 0)
	if z != 0:
		await _solve_deck_cutout_turbines(z, tml, bm, job, seed_val)

func _solve_deck_cutout_turbines(z: int, tml: TileMapLayer, bm: BuildingManager, job: VisualChunkJob, seed_val: int) -> void:
	var candidate_cells: Array[Vector2i] = []
	if job:
		for x in range(job.bounds.position.x, job.bounds.end.x):
			for y in range(job.bounds.position.y, job.bounds.end.y):
				var p := Vector2i(x, y)
				if tml.get_cell_source_id(p) >= 0:
					candidate_cells.append(p)
	else:
		candidate_cells = tml.get_used_cells()

	var step := 0
	for cell: Vector2i in candidate_cells:
		step += 1
		if job and (step & 31) == 0 and job.expired() and not await job.resume_allowed():
			return
		var key := "cutout_%d_%d_%d" % [z, cell.x, cell.y]
		var h := SectorAddressingService.hash_cell(z, cell.x, cell.y, 0x99A1, seed_val)
		var wants_turbine := (h % 29) == 0 and (bm == null or bm.get_building_at(z, cell) == null)
		# Avoid spawning over rim border cells already holding brackets
		if wants_turbine and _active_edge_decor.has("edge_%d_%d_%d" % [z, cell.x, cell.y]):
			wants_turbine = false
		if wants_turbine:
			if not _active_cutout_turbines.has(key):
				var world_pos := tml.map_to_local(cell) + Vector2(0, -16)
				var speed := 1.2 + float((h >> 5) % 10) * 0.1
				var phase := float((h >> 11) % 100) * 0.01
				floor_decor_batcher.set_turbine_item(z, key, world_pos, speed, phase, 0.90)
				_active_cutout_turbines[key] = {"cell": cell}
		elif _active_cutout_turbines.has(key):
			floor_decor_batcher.remove_turbine_item(z, key)
			_active_cutout_turbines.erase(key)

func solve_vertical_risers(z: int, bm: BuildingManager, lm: LayerManager, job: VisualChunkJob = null, precollected: Array[Building] = []) -> void:
	if not bm or not lm or not _riser_tex:
		return
	var layer := lm.get_layer_data(z)
	if not layer or not is_instance_valid(layer.tile_map_layer):
		return
	var tml := layer.tile_map_layer
	var parent_node: Node2D = tml.get_node_or_null("Buildings")
	if parent_node == null:
		parent_node = tml

	var buildings: Array[Building] = precollected if not precollected.is_empty() else (bm.get_buildings_in_rect(z, job.bounds) if job else bm.get_buildings_on_layer(z))
	var desired_risers: Dictionary = {}
	var step := 0
	for b: Building in buildings:
		step += 1
		if job and (step & 15) == 0 and job.expired() and not await job.resume_allowed():
			return
		if not is_instance_valid(b) or not b.data:
			continue
		if job and not precollected.is_empty() and not job.bounds.has_point(b.grid_position):
			continue
		if b.data.id == &"shaft_elevator" or b.data.id == &"support_pillar":
			var key := "%d_%d_%d" % [z, b.grid_position.x, b.grid_position.y]
			desired_risers[key] = b

	var to_remove: Array[String] = []
	for k in _active_risers.keys():
		if (job.owns_key(k, z) if job else k.begins_with("%d_" % z)) and not desired_risers.has(k):
			to_remove.append(k)
	for k in to_remove:
		var node: Node = _active_risers[k]
		if is_instance_valid(node):
			if node.get_parent():
				node.get_parent().remove_child(node)
			node.free()
		_active_risers.erase(k)

	for k in desired_risers.keys():
		if _active_risers.has(k) and is_instance_valid(_active_risers[k]):
			continue
		var b: Building = desired_risers[k]
		var riser := Sprite2D.new()
		riser.name = "VerticalRiser_%s" % k
		riser.texture = _riser_tex
		riser.position = tml.map_to_local(b.grid_position) + Vector2(10, -2)
		riser.offset = Vector2(0, -53)
		parent_node.add_child(riser)
		_active_risers[k] = riser

func _get_world_seed() -> int:
	var main_loop := Engine.get_main_loop()
	if main_loop is SceneTree and main_loop.root and main_loop.root.has_node("GameState"):
		var gs = main_loop.root.get_node("GameState")
		if gs and "world_seed" in gs:
			return gs.world_seed
	return 1337

func forget_layer(z: int) -> void:
	_rim_chunks_by_layer.erase(z)
	for k: String in _active_edge_decor.keys():
		if k.begins_with("edge_%d_" % z):
			_active_edge_decor.erase(k)
	for k: String in _active_cutout_turbines.keys():
		if k.begins_with("cutout_%d_" % z):
			_active_cutout_turbines.erase(k)
	for k: String in _active_risers.keys():
		if k.begins_with("%d_" % z):
			_active_risers.erase(k)

func clear_all() -> void:
	for node in _active_risers.values():
		if is_instance_valid(node):
			if node.get_parent():
				node.get_parent().remove_child(node)
			node.free()
	_active_risers.clear()
	_active_edge_decor.clear()
	_active_cutout_turbines.clear()
	_rim_chunks_by_layer.clear()
	last_detected_edges.clear()
