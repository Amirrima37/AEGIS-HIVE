extends "res://tests/colony_fixture.gd"

func _check_acyclic(tid: StringName, state: Dictionary) -> bool:
	var st: int = int(state.get(tid, 0))
	if st == 1:
		return false
	if st == 2:
		return true
	state[tid] = 1
	var tech := research_mgr.get_tech(tid)
	if tech:
		for prereq in tech.prerequisites:
			if not _check_acyclic(prereq, state):
				return false
	state[tid] = 2
	return true

func _chain_depth(tid: StringName) -> int:
	var tech := research_mgr.get_tech(tid)
	if tech == null:
		return 0
	var max_sub := 0
	for prereq in tech.prerequisites:
		max_sub = maxi(max_sub, _chain_depth(prereq))
	return 1 + max_sub

func before_each() -> void:
	await super.before_each()
	ResourceManager.set_resource("energy", 5000)
	ResourceManager.set_resource("ore", 5000)
	ResourceManager.set_resource("materials", 5000)
	ResourceManager.set_resource("population", 50)

func test_t5_1_and_t5_2_tech_data_loading_and_acyclic_dag() -> void:
	var all_techs := research_mgr.get_all_techs()
	assert_eq(all_techs.size(), 17, "T5.1: Expected 17 TechData resources")
	var seen_ids := {}
	for t in all_techs:
		assert_true(t is TechData)
		assert_ne(t.id, &"")
		assert_false(seen_ids.has(t.id), "T5.1: Duplicate tech id: %s" % str(t.id))
		seen_ids[t.id] = true

	for req_id in [
		&"aegis_protocol", &"cable_resonance", &"powerful_reactor", &"cascade_network",
		&"superconductivity", &"positron_accel_tech", &"improved_ammo", &"heavy_caliber",
		&"resonant_shields", &"planetary_shield_tech", &"expanded_logistics",
		&"reinforced_pillars", &"deep_drilling", &"deep_drill_tech",
		&"xenology_tier1", &"anomalous_materials", &"xeno_integration"
	]:
		assert_not_null(research_mgr.get_tech(req_id), "T5.1: Missing tech %s" % str(req_id))

	var visit_state := {}
	for t in all_techs:
		assert_true(_check_acyclic(t.id, visit_state), "T5.2: Cycle detected at %s" % str(t.id))
	assert_eq(_chain_depth(&"positron_accel_tech"), 5)
	assert_eq(_chain_depth(&"planetary_shield_tech"), 4)
	assert_eq(_chain_depth(&"deep_drill_tech"), 4)
	assert_eq(_chain_depth(&"xeno_integration"), 3)

func test_t5_3_to_t5_5_research_center_and_progress() -> void:
	var rc_data := load("res://data/buildings/research_center.tres") as BuildingData
	assert_not_null(rc_data)
	var rc := building_mgr.place_building(rc_data, Vector2i(2, 0), 0)
	assert_not_null(rc)
	network_mgr.recalculate_all(true)
	assert_true(rc.connected_to_power)

	ResourceManager.set_resource("research_points", 0)
	tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("research_points"), 2, "T5.3: Research Center must produce +2 RP/tick")

	ResourceManager.set_resource("research_points", 0)
	assert_true(research_mgr.start_research(&"cable_resonance"))
	for _i in range(5):
		tick_mgr.run_tick()
	assert_false(GameState.is_tech_unlocked(&"cable_resonance"), "T5.4: Must not finish before 6 ticks")
	assert_eq(GameState.active_research_progress, 10)
	tick_mgr.run_tick()
	assert_true(GameState.is_tech_unlocked(&"cable_resonance"), "T5.4: Must finish on tick 6")
	assert_eq(ResourceManager.get_resource("research_points"), 0)

	building_mgr.remove_building(rc)
	ResourceManager.set_resource("research_points", 0)
	assert_true(research_mgr.start_research(&"improved_ammo"))
	for _i in range(4):
		tick_mgr.run_tick()
	assert_eq(GameState.active_research_progress, 0, "T5.5: Must not progress with 0 RP")
	assert_false(GameState.is_tech_unlocked(&"improved_ammo"))

func test_t5_6_to_t5_8_entity_cores_prereqs_and_signals() -> void:
	ResourceManager.set_resource("entity_cores", 1)
	assert_false(research_mgr.can_start_research(&"xenology_tier1"))
	assert_false(research_mgr.start_research(&"xenology_tier1"))
	ResourceManager.set_resource("entity_cores", 2)
	assert_true(research_mgr.can_start_research(&"xenology_tier1"))
	assert_true(research_mgr.start_research(&"xenology_tier1"))
	assert_eq(ResourceManager.get_resource("entity_cores"), 0)

	GameState.reset_directives_and_research()
	assert_false(research_mgr.can_start_research(&"powerful_reactor"))
	GameState.unlock_tech(&"cable_resonance")
	assert_true(research_mgr.can_start_research(&"powerful_reactor"))

	var sig_state := {"completed": &"", "unlocked": &"", "effect": &""}
	var cb_comp := func(id: StringName): sig_state["completed"] = id
	var cb_unlk := func(id: StringName): sig_state["unlocked"] = id
	var cb_eff := func(id: StringName): sig_state["effect"] = id
	EventBus.research_completed.connect(cb_comp)
	EventBus.tech_unlocked.connect(cb_unlk)
	EventBus.tech_effect_applied.connect(cb_eff)

	ResourceManager.set_resource("research_points", 50)
	assert_true(research_mgr.start_research(&"expanded_logistics"))
	research_mgr.advance_tick()
	assert_eq(sig_state["completed"], &"expanded_logistics")
	assert_eq(sig_state["unlocked"], &"expanded_logistics")
	assert_eq(sig_state["effect"], &"expanded_logistics")

	EventBus.research_completed.disconnect(cb_comp)
	EventBus.tech_unlocked.disconnect(cb_unlk)
	EventBus.tech_effect_applied.disconnect(cb_eff)

func test_t5_9_megaproject_placement_and_tech_effects() -> void:
	var ps_data := load("res://data/buildings/planetary_shield.tres") as BuildingData
	var dd_data := load("res://data/buildings/deep_drill.tres") as BuildingData
	var pa_data := load("res://data/buildings/positron_accelerator.tres") as BuildingData
	var reactor_data := load("res://data/buildings/fusion_reactor.tres") as BuildingData
	assert_true(ps_data != null and dd_data != null and pa_data != null)

	assert_false(toolbar.is_building_tech_unlocked(ps_data))
	assert_null(building_mgr.place_building(ps_data, Vector2i(2, 0), 0))

	var mega_sigs := {"started": &"", "completed": &""}
	var cb_ms := func(bid: StringName): mega_sigs["started"] = bid
	var cb_mc := func(bid: StringName): mega_sigs["completed"] = bid
	EventBus.megaproject_started.connect(cb_ms)
	EventBus.megaproject_completed.connect(cb_mc)

	GameState.unlock_tech(&"planetary_shield_tech")
	assert_true(toolbar.is_building_tech_unlocked(ps_data))
	var ps := building_mgr.place_building(ps_data, Vector2i(2, 0), 0)
	assert_not_null(ps)
	assert_eq(mega_sigs["started"], &"planetary_shield")
	assert_eq(mega_sigs["completed"], &"planetary_shield")
	network_mgr.recalculate_all(true)
	defense_sys.shield_controller.activate()
	assert_true(defense_sys.shield_controller.is_position_shielded(0, Vector2i(25, 25)))
	assert_true(defense_sys.shield_controller.is_position_shielded(1, Vector2i(20, 20)))
	defense_sys.shield_controller.deactivate()
	building_mgr.remove_building(ps)
	EventBus.megaproject_started.disconnect(cb_ms)
	EventBus.megaproject_completed.disconnect(cb_mc)

	GameState.unlock_tech(&"positron_accel_tech")
	var pa := building_mgr.place_building(pa_data, Vector2i(2, 0), 0)
	assert_not_null(pa)
	var e_before := ResourceManager.get_resource("energy")
	tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("energy"), e_before + 50, "T5.9b: Positron Accel must add +40 MW")
	building_mgr.remove_building(pa)

	GameState.unlock_tech(&"deep_drill_tech")
	assert_null(building_mgr.place_building(dd_data, Vector2i(2, 0), 0), "T5.9c: Deep Drill blocked on z=0")
	layer_mgr.create_layer(-1)
	var ug_reactor := building_mgr.place_building(reactor_data, Vector2i(0, 0), -1)
	var dd := building_mgr.place_building(dd_data, Vector2i(2, 0), -1)
	assert_not_null(dd)
	network_mgr.recalculate_all(true)
	var ore_b := ResourceManager.get_resource("ore")
	var mat_b := ResourceManager.get_resource("materials")
	tick_mgr.run_tick()
	assert_gte(ResourceManager.get_resource("ore"), ore_b + 15)
	assert_gte(ResourceManager.get_resource("materials"), mat_b + 5)
	building_mgr.remove_building(dd)
	building_mgr.remove_building(ug_reactor)

	GameState.unlock_tech(&"powerful_reactor")
	var pr := building_mgr.place_building(reactor_data, Vector2i(2, 0), 0)
	var e_pr := ResourceManager.get_resource("energy")
	tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("energy"), e_pr + 48, "T5.9d: powerful_reactor must boost x1.5")
	building_mgr.remove_building(pr)

	var t_auto := building_mgr.place_building(load("res://data/buildings/autocannon_turret.tres"), Vector2i(2, 0), 0)
	var t_rail := building_mgr.place_building(load("res://data/buildings/heavy_railgun.tres"), Vector2i(3, 0), 0)
	var base_auto := defense_sys.turret_manager.get_effective_damage(t_auto)
	GameState.unlock_tech(&"improved_ammo")
	assert_gt(defense_sys.turret_manager.get_effective_damage(t_auto), base_auto)
	var base_rail := defense_sys.turret_manager.get_effective_damage(t_rail)
	GameState.unlock_tech(&"heavy_caliber")
	assert_gt(defense_sys.turret_manager.get_effective_damage(t_rail), base_rail)
	var base_boss := defense_sys.turret_manager.get_effective_damage(t_rail, {"is_boss": true})
	GameState.unlock_tech(&"xeno_integration")
	assert_gt(defense_sys.turret_manager.get_effective_damage(t_rail, {"is_boss": true}), base_boss)

	var base_rad := building_mgr.get_effective_pillar_support_radius()
	GameState.unlock_tech(&"reinforced_pillars")
	assert_eq(building_mgr.get_effective_pillar_support_radius(), base_rad + 1.0)

func test_t5_10_and_t5_11_key_r_rotation() -> void:
	var wall_data := load("res://data/buildings/defense_wall.tres") as BuildingData
	assert_true(wall_data.supports_rotation)
	EventBus.build_mode_entered.emit(wall_data)
	assert_eq(placer._orientation_step, 0)

	var ev_r := InputEventKey.new()
	ev_r.pressed = true
	ev_r.keycode = KEY_R
	ev_r.physical_keycode = KEY_R
	for expected in [1, 2, 3, 0]:
		placer._unhandled_input(ev_r)
		assert_eq(placer._orientation_step, expected)
		var expected_file := "defense_wall_rot.png" if expected % 2 == 1 else "defense_wall.png"
		assert_eq(placer._ghost_sprite.texture.resource_path.get_file(), expected_file)
	EventBus.build_mode_exited.emit()

	var factory_data := load("res://data/buildings/factory.tres") as BuildingData
	assert_false(factory_data.supports_rotation)
	EventBus.build_mode_entered.emit(factory_data)
	placer._unhandled_input(ev_r)
	assert_eq(placer._orientation_step, 0)
	EventBus.build_mode_exited.emit()

func test_t5_13_layer_strata_creation() -> void:
	var strata_layer := layer_mgr.create_layer(5)
	assert_true(strata_layer != null and strata_layer.tile_map_layer != null)
	var tml5: TileMapLayer = strata_layer.tile_map_layer
	var n_buildings := tml5.get_node_or_null("Buildings") as Node2D
	var n_floor := tml5.get_node_or_null("FloorDecor") as Node2D
	var n_aerial := tml5.get_node_or_null("AerialDecor") as Node2D
	assert_true(n_buildings != null and n_buildings.z_index == 1 and n_buildings.y_sort_enabled)
	assert_true(n_floor != null and n_floor.z_index == 0 and not n_floor.y_sort_enabled)
	assert_true(n_aerial != null and n_aerial.z_index == 3 and not n_aerial.y_sort_enabled)
	layer_mgr.remove_layer(5)

func test_t5_14_unlimited_mode_instant_and_tech_tree_panel() -> void:
	var tech_panel := main_node.find_child("TechTreePanel", true, false) as TechTreePanel
	assert_not_null(tech_panel)
	ResourceManager.set_resource("ore", 0)
	ResourceManager.set_resource("materials", 0)
	ResourceManager.set_resource("entity_cores", 0)
	ResourceManager.set_resource("research_points", 0)
	GameState.set_game_mode(GameState.GameMode.UNLIMITED)

	assert_true(research_mgr.start_research(&"xenology_tier1"))
	assert_true(GameState.is_tech_unlocked(&"xenology_tier1"))
	assert_eq(GameState.active_research_id, &"")

	assert_true(cmd_panel.btn_tab_slot3 != null and not cmd_panel.btn_tab_slot3.disabled)
	cmd_panel.btn_tab_slot3.pressed.emit()
	assert_true(tech_panel.visible)
	assert_eq(tech_panel.tree_map.position, Vector2.ZERO)
	assert_eq(tech_panel.get_tech_node_count(), research_mgr.get_all_techs().size())
	assert_not_null(tech_panel.get_tech_node(&"aegis_protocol"))
	EventBus.tech_tree_opened.emit(false)
	assert_false(tech_panel.visible)
	for shortcut in [KEY_F6, KEY_F7]:
		var event := InputEventKey.new()
		event.pressed = true
		event.physical_keycode = shortcut
		cmd_panel._unhandled_input(event)
		assert_true(tech_panel.visible)
		tech_panel.btn_close.pressed.emit()
