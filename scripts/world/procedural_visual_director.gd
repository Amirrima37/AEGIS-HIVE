class_name ProceduralVisualDirector
extends Node2D

## ProceduralVisualDirector
## Master coordinator for all Stage 6 procedural presentation layers:
## - Phase A: Conduit Autotiling (NetworkMorphSolver)
## - Phase B: Dual-Grid Habitation Seams (TileMapDual), 2x2 Macro-Proxy, Substations, Boiler Hubs, Walkways & Split Overpasses
## - Phase C: Bounded BFS Courtyards, Open Alcoves, Slab Edges, Cutout Turbines & Vertical Risers
## - Phase D: Gabriel Graph Aerial Catenary Spans (building_sockets.json + MultiMeshInstance2D) & Stratum 0 MultiMeshInstance2D
## - Phase E: Facade & Roof Greebles with SW/SE Wall Occlusion
## Enforces DirtyChunkQueue (16x16 chunks, 4-tile halo, time-slice budget <= 1.5 ms/frame).
## STRICT READ-ONLY PRESENTATION INVARIANT: Never alters OccupancyGrid, PowerGrid, or SupplyChain.

const NetworkMorphSolver = preload("res://scripts/world/solvers/network_morph_solver.gd")
const ClusterAndCourtyardSolver = preload("res://scripts/world/solvers/cluster_courtyard_solver.gd")
const VerticalMegastructureSolver = preload("res://scripts/world/solvers/vertical_megastructure_solver.gd")
const AerialSpanGenerator = preload("res://scripts/world/solvers/aerial_span_generator.gd")
const FacadeGreebleSolver = preload("res://scripts/world/solvers/facade_greeble_solver.gd")
const FloorDecorBatcher = preload("res://scripts/world/solvers/floor_decor_batcher.gd")
const DistrictSolver = preload("res://scripts/world/solvers/district_solver.gd")
const LayerCutaway = preload("res://scripts/world/solvers/layer_cutaway.gd")

const CHUNK_SIZE := 16
const CHUNK_HALO := 4
const TIME_BUDGET_USEC := 1500 # 1.5 ms

var floor_decor_batcher: FloorDecorBatcher
var network_morph_solver: NetworkMorphSolver
var cluster_courtyard_solver: ClusterAndCourtyardSolver
var vertical_megastructure_solver: VerticalMegastructureSolver
var aerial_span_generator: AerialSpanGenerator
var facade_greeble_solver: FacadeGreebleSolver
var district_solver := DistrictSolver.new()

var layer_manager: LayerManager
var building_manager: BuildingManager
var occupancy_grid: OccupancyGrid

var _dirty_queue: Array[Vector3i] = []
var _queued_chunks_set: Dictionary = {}
var _last_grid_revision: int = 0
var _active_job: VisualChunkJob
var _active_chunk: Vector3i
var _job_revision: int

var last_recalculate_duration_usec: int = 0

func _init() -> void:
	floor_decor_batcher = FloorDecorBatcher.new()
	network_morph_solver = NetworkMorphSolver.new()
	cluster_courtyard_solver = ClusterAndCourtyardSolver.new(floor_decor_batcher)
	vertical_megastructure_solver = VerticalMegastructureSolver.new(floor_decor_batcher)
	aerial_span_generator = AerialSpanGenerator.new()
	facade_greeble_solver = FacadeGreebleSolver.new()

func _ready() -> void:
	_find_dependencies()
	_connect_signals()
	if layer_manager:
		for z in layer_manager.get_existing_z_levels():
			_queue_layer(z)
			_rebuild_cutaway(z)

func _find_dependencies() -> void:
	if not is_inside_tree():
		return
	if layer_manager == null or not is_instance_valid(layer_manager):
		layer_manager = get_tree().root.find_child("LayerManager", true, false)
	if building_manager == null or not is_instance_valid(building_manager):
		building_manager = get_tree().root.find_child("BuildingManager", true, false)
	if occupancy_grid == null and building_manager and is_instance_valid(building_manager):
		occupancy_grid = building_manager.occupancy

func _connect_signals() -> void:
	if EventBus:
		if EventBus.has_signal("building_placed"):
			EventBus.building_placed.connect(_on_building_placed)
		if EventBus.has_signal("building_removed"):
			EventBus.building_removed.connect(_on_building_removed)
		if EventBus.has_signal("wall_destroyed"):
			EventBus.wall_destroyed.connect(_on_building_removed)
		EventBus.building_repaired.connect(_on_building_repaired)
		EventBus.building_damaged.connect(_on_building_damaged)
		if EventBus.has_signal("layer_created"):
			EventBus.layer_created.connect(_on_layer_created)
		EventBus.layer_removed.connect(_on_layer_removed)

func _process(_delta: float) -> void:
	_find_dependencies()
	if occupancy_grid:
		if occupancy_grid.grid_revision != _last_grid_revision:
			_last_grid_revision = occupancy_grid.grid_revision
			var popped := occupancy_grid.pop_dirty_chunks()
			for c in popped:
				mark_chunk_dirty(c.x, c.y, c.z)
	_process_dirty_queue()

func mark_chunk_dirty(cx: int, cy: int, z: int) -> void:
	var c := Vector3i(cx, cy, z)
	if not _queued_chunks_set.has(c):
		_queued_chunks_set[c] = true
		_dirty_queue.append(c)

func mark_tile_dirty(pos: Vector2i, z: int) -> void:
	var cx := int(floor(float(pos.x) / float(CHUNK_SIZE)))
	var cy := int(floor(float(pos.y) / float(CHUNK_SIZE)))
	mark_chunk_dirty(cx, cy, z)

func _on_building_placed(b: Node2D) -> void:
	_queue_building_vicinity(b as Building)

func _on_building_removed(b: Node2D) -> void:
	_queue_building_vicinity(b as Building)

func _on_building_damaged(b: Node2D, _amount: int, hp: int) -> void:
	if hp == 0:
		_queue_building_vicinity(b as Building)

func _on_building_repaired(b: Node2D, amount: int) -> void:
	if b is Building:
		b.record_facade_repair(amount)

func _queue_building_vicinity(b: Building) -> void:
	if not is_instance_valid(b) or not b.data:
		return
	var affected := Rect2i(b.grid_position, b.data.tile_size).grow(CHUNK_HALO)
	for x in range(floori(float(affected.position.x) / CHUNK_SIZE), ceili(float(affected.end.x) / CHUNK_SIZE)):
		for y in range(floori(float(affected.position.y) / CHUNK_SIZE), ceili(float(affected.end.y) / CHUNK_SIZE)):
			mark_chunk_dirty(x, y, b.z_level)

func _queue_layer(z: int) -> void:
	if not layer_manager or not layer_manager.layers.has(z):
		return
	var rect: Rect2i = layer_manager.layers[z].tile_map_layer.get_used_rect()
	for x in range(floori(float(rect.position.x) / CHUNK_SIZE), ceili(float(rect.end.x) / CHUNK_SIZE)):
		for y in range(floori(float(rect.position.y) / CHUNK_SIZE), ceili(float(rect.end.y) / CHUNK_SIZE)):
			mark_chunk_dirty(x, y, z)

func _on_layer_removed(z: int) -> void:
	if _active_job and _active_chunk.z == z:
		_cancel_job()
	for solver in [network_morph_solver, cluster_courtyard_solver, vertical_megastructure_solver, aerial_span_generator, floor_decor_batcher]:
		solver.forget_layer(z)
	district_solver.forget_layer(z)
	_rebuild_cutaway(z + 1)
	_rebuild_cutaway(z + 2)

func _on_layer_created(z: int) -> void:
	_queue_layer(z)
	_rebuild_cutaway(z)
	_rebuild_cutaway(z + 1)
	_rebuild_cutaway(z + 2)

func _rebuild_cutaway(z: int) -> void:
	# Natural levels have a continuous rock shell supplied by CanyonRelief.
	if z <= 0 or not is_instance_valid(layer_manager):
		return
	var upper := layer_manager.get_layer_data(z)
	if upper == null:
		return
	var lower := layer_manager.get_layer_data(z - 1)
	var cutaway := upper.tile_map_layer.get_node_or_null("LayerCutaway") as LayerCutaway
	if lower == null:
		if cutaway:
			cutaway.free()
		return
	if cutaway == null:
		cutaway = LayerCutaway.new()
		cutaway.name = "LayerCutaway"
		upper.tile_map_layer.add_child(cutaway)
	cutaway.rebuild(upper, lower, layer_manager.get_layer_data(z - 2), GameState.world_seed)

func _cancel_job() -> void:
	if _active_job:
		_active_job.cancelled = true
		_active_job.next_slice.emit()
		_active_job = null

func _exit_tree() -> void:
	_cancel_job()

func has_pending_work() -> bool:
	return _active_job != null or not _dirty_queue.is_empty()

func _process_dirty_queue() -> void:
	var start_t := Time.get_ticks_usec()
	var deadline := start_t + 420
	if _active_job and occupancy_grid and _job_revision != occupancy_grid.grid_revision:
		mark_chunk_dirty(_active_chunk.x, _active_chunk.y, _active_chunk.z)
		_cancel_job()
	while has_pending_work() and Time.get_ticks_usec() < deadline:
		if _active_job:
			_active_job.deadline_usec = deadline
			_active_job.next_slice.emit()
		else:
			_active_chunk = _dirty_queue.pop_front()
			_queued_chunks_set.erase(_active_chunk)
			if not layer_manager or not layer_manager.layers.has(_active_chunk.z):
				continue
			var origin := Vector2i(_active_chunk.x, _active_chunk.y) * CHUNK_SIZE
			_active_job = VisualChunkJob.new()
			_active_job.bounds = Rect2i(origin, Vector2i.ONE * CHUNK_SIZE).grow(CHUNK_HALO)
			_active_job.deadline_usec = deadline
			_job_revision = occupancy_grid.grid_revision if occupancy_grid else 0
			_execute_layer_solvers(_active_chunk.z, _active_job)
		if _active_job.finished:
			_active_job = null
		else:
			break
	last_recalculate_duration_usec = Time.get_ticks_usec() - start_t

func recalculate_layer(z: int) -> void:
	_find_dependencies()
	var start_t := Time.get_ticks_usec()
	_execute_layer_solvers(z)
	last_recalculate_duration_usec = int(Time.get_ticks_usec() - start_t)

func _gather_buildings_sliced(z: int, bounds: Rect2i, job: VisualChunkJob) -> Array[Building]:
	if not job:
		return building_manager.get_buildings_in_rect(z, bounds)
	var result: Array[Building] = []
	var step := 0
	for bucket: Dictionary in building_manager.get_chunk_dicts_in_rect(z, bounds):
		for b in bucket:
			step += 1
			if (step & 7) == 0 and job.expired() and not await job.resume_allowed():
				return []
			if is_instance_valid(b) and bounds.has_point(b.grid_position):
				result.append(b)
		if job.expired() and not await job.resume_allowed():
			return []
	return result

func _execute_layer_solvers(z: int, job: VisualChunkJob = null) -> void:
	if building_manager and layer_manager:
		var buildings_g6: Array[Building] = await _gather_buildings_sliced(z, job.bounds.grow(6), job) if job else building_manager.get_buildings_on_layer(z)
		if job and job.cancelled:
			return
		var auto_step := 0
		for b in buildings_g6:
			auto_step += 1
			if job and (auto_step & 7) == 0 and job.expired() and not await job.resume_allowed():
				return
			if job and not job.bounds.has_point(b.grid_position):
				continue
			network_morph_solver.solve_conduit_autotile(b, building_manager)
		if job and job.expired() and not await job.resume_allowed():
			return
		await network_morph_solver.solve_substations_and_overpasses(z, building_manager, layer_manager, job, buildings_g6)
		if job and job.cancelled:
			return
		if job and job.expired() and not await job.resume_allowed():
			return
		await cluster_courtyard_solver.solve_habitation_clusters(z, building_manager, layer_manager, job, buildings_g6)
		if job and job.cancelled:
			return
		if job and job.expired() and not await job.resume_allowed():
			return
		await cluster_courtyard_solver.solve_courtyards_and_alcoves(z, building_manager, layer_manager, job, buildings_g6)
		if job and job.cancelled:
			return
		if job and job.expired() and not await job.resume_allowed():
			return
		await vertical_megastructure_solver.solve_slab_edges(z, layer_manager, job, building_manager)
		if job and job.cancelled:
			return
		if job and job.expired() and not await job.resume_allowed():
			return
		await vertical_megastructure_solver.solve_vertical_risers(z, building_manager, layer_manager, job, buildings_g6)
		if job and job.cancelled:
			return
		if job and job.expired() and not await job.resume_allowed():
			return
		floor_decor_batcher.flush_layer(z, layer_manager)
		if job and job.expired() and not await job.resume_allowed():
			return
		await aerial_span_generator.generate_aerial_spans(z, building_manager, layer_manager, job)
		if job and job.cancelled:
			return
		if job and job.expired() and not await job.resume_allowed():
			return
		var layer := layer_manager.get_layer_data(z)
		if layer:
			var core := job.bounds.grow(-CHUNK_HALO) if job else layer.tile_map_layer.get_used_rect()
			await district_solver.solve(layer, building_manager, buildings_g6, GameState.world_seed, core, job)
		if job and job.cancelled:
			return
		await facade_greeble_solver.solve_greebles(z, building_manager, layer_manager, -1, job, buildings_g6)
	if job:
		job.finished = true

func recalculate_all() -> void:
	_find_dependencies()
	if layer_manager:
		for z in layer_manager.get_existing_z_levels():
			recalculate_layer(z)
	elif building_manager:
		for z in building_manager._buildings.keys():
			recalculate_layer(z)
	else:
		recalculate_layer(0)

func clear_all() -> void:
	_cancel_job()
	network_morph_solver.clear_all()
	cluster_courtyard_solver.clear_all()
	vertical_megastructure_solver.clear_all()
	aerial_span_generator.clear_all()
	facade_greeble_solver.clear_all()
	floor_decor_batcher.clear_all()
	district_solver.clear_all()
	_dirty_queue.clear()
	_queued_chunks_set.clear()
