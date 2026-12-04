extends "res://tests/colony_fixture.gd"

func _use_shared_scene() -> bool:
	return false

func test_t6_14_frame_budget() -> void:
	var director: ProceduralVisualDirector = main_node.find_child("ProceduralVisualDirector", true, false)
	var cable := preload("res://data/buildings/power_cable.tres")
	GameState.set_game_mode(GameState.GameMode.UNLIMITED)
	for x in range(2, 10):
		for y in range(-4, 0):
			assert_not_null(building_mgr.place_building(cable, Vector2i(x, y), 0))
	assert_eq(building_mgr.get_buildings_on_layer(0).size(), 33)
	director.set_process(false)
	director.clear_all()
	director.mark_tile_dirty(Vector2i(4, -2), 0)
	var samples: Array[int] = []
	while director.has_pending_work() and samples.size() < 1000:
		await get_tree().process_frame
		var start := Time.get_ticks_usec()
		director._process(0)
		samples.append(Time.get_ticks_usec() - start)
	assert_false(director.has_pending_work(), "Dirty queue must finish")
	assert_gt(samples.size(), 1, "Expensive work should span multiple frames")
	samples.sort()
	var p95 := samples[ceili(samples.size() * 0.95) - 1]
	print("T6.14 seed=1337 buildings=33 frames=%d p50=%d p95=%d max=%d budget=%d us on %s" % [
		samples.size(), samples[samples.size() / 2], p95, samples.back(), director.TIME_BUDGET_USEC, OS.get_processor_name()])
	if OS.get_environment("AEGIS_PERF_REFERENCE") == "1":
		assert_lte(p95, director.TIME_BUDGET_USEC, "Reference machine frame budget (p95)")

func test_t6_14_stress_1000_buildings_dirty_chunk_budget() -> void:
	var director: ProceduralVisualDirector = main_node.find_child("ProceduralVisualDirector", true, false)
	var nm: NetworkManager = main_node.find_child("NetworkManager", true, false)
	var cable := preload("res://data/buildings/power_cable.tres")
	var hab := preload("res://data/buildings/habitation_block.tres")
	var conv := preload("res://data/buildings/conveyor.tres")
	GameState.set_game_mode(GameState.GameMode.UNLIMITED)
	director.set_process(false)
	if nm:
		if EventBus.building_placed.is_connected(nm._on_building_changed):
			EventBus.building_placed.disconnect(nm._on_building_changed)
		if EventBus.building_removed.is_connected(nm._on_building_changed):
			EventBus.building_removed.disconnect(nm._on_building_changed)

	var tml := layer_mgr.get_layer_data(0).tile_map_layer
	var used_cells := tml.get_used_cells()
	var placed := 0
	var dirty_target := Vector2i.ZERO
	for i in range(used_cells.size()):
		if placed >= 1000:
			break
		var cell: Vector2i = used_cells[i]
		if building_mgr.get_building_at(0, cell) != null:
			continue
		var data: BuildingData = cable if (placed % 4) < 2 else (conv if (placed % 4) == 2 else hab)
		var b := building_mgr.place_building(data, cell, 0)
		if b != null:
			placed += 1
			if placed == 500:
				dirty_target = cell
	assert_gte(placed, 1000, "T6.14 Stress: Must populate at least 1000 buildings on layer 0")
	if nm:
		if not EventBus.building_placed.is_connected(nm._on_building_changed):
			EventBus.building_placed.connect(nm._on_building_changed)
		if not EventBus.building_removed.is_connected(nm._on_building_changed):
			EventBus.building_removed.connect(nm._on_building_changed)
		nm.recalculate_all(true)

	director.clear_all()
	director.recalculate_layer(0)
	# Drain any auto-enqueued chunks from building placement so we isolate 1 dirty chunk under 1000-building load
	director._dirty_queue.clear()
	director._queued_chunks_set.clear()
	director._last_grid_revision = building_mgr.occupancy.grid_revision

	director.mark_tile_dirty(dirty_target, 0)
	var samples: Array[int] = []
	while director.has_pending_work() and samples.size() < 2000:
		await get_tree().process_frame
		var start := Time.get_ticks_usec()
		director._process(0)
		samples.append(Time.get_ticks_usec() - start)
	assert_false(director.has_pending_work(), "T6.14 Stress: Dirty chunk queue must finish cleanly")
	samples.sort()
	var p95 := samples[ceili(samples.size() * 0.95) - 1]
	print("T6.14 STRESS 1000+ buildings=%d dirty_frames=%d p50=%d p95=%d max=%d budget=%d us" % [
		placed, samples.size(), samples[samples.size() / 2], p95, samples.back(), director.TIME_BUDGET_USEC])
	assert_lte(p95, director.TIME_BUDGET_USEC, "T6.14 Stress: Single-chunk dirty pass under 1000 buildings must respect 1500 us p95 budget")
	# The fixture frees this colony after the test without running per-building demolition.

func test_restart_button_resets_poor_and_rich_colonies() -> void:
	var tree := get_tree()
	var runner_scene := tree.current_scene
	main_node.reparent(tree.root)
	tree.current_scene = main_node
	for ore in [7, 7000]:
		ResourceManager.set_resource("ore", ore)
		ResourceManager.set_resource("entity_cores", 9)
		GameState.tick_count = 345
		GameState.unlock_tech(&"reinforced_pillars")
		var active_hud := main_node.find_child("HUD", true, false) as GameHUD
		EventBus.command_center_destroyed.emit()
		active_hud.collapse_restart_btn.pressed.emit()
		await tree.scene_changed
		main_node = tree.current_scene
		assert_eq(ResourceManager.get_resource("ore"), 50)
		assert_eq(ResourceManager.get_resource("entity_cores"), 0)
		assert_eq(GameState.tick_count, 0)
		assert_false(GameState.is_tech_unlocked(&"reinforced_pillars"))
		assert_false(GameState.colony_collapsed)
	tree.current_scene = runner_scene
