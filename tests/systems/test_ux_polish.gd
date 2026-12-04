extends "res://tests/colony_fixture.gd"

const reactor_data = preload("res://data/buildings/fusion_reactor.tres")
const quarry_data = preload("res://data/buildings/quarry.tres")
const factory_data = preload("res://data/buildings/factory.tres")
const munitions_data = preload("res://data/buildings/munitions_factory.tres")
const hab_data = preload("res://data/buildings/habitation_block.tres")
const cable_data = preload("res://data/buildings/power_cable.tres")
const conveyor_data = preload("res://data/buildings/conveyor.tres")
const elevator_data = preload("res://data/buildings/shaft_elevator.tres")
const pillar_data = preload("res://data/buildings/support_pillar.tres")
const turret_data = preload("res://data/buildings/autocannon_turret.tres")
const shield_data = preload("res://data/buildings/shield_generator.tres")

func before_each() -> void:
	await super.before_each()
	ResourceManager.set_resource("ore", 1000)
	ResourceManager.set_resource("materials", 1000)
	ResourceManager.set_resource("energy", 500)
	ResourceManager.set_resource("population", 10)

func test_ux_t1_tutorial_system_and_no_overlaps() -> void:
	assert_not_null(hud.tutorial_panel)
	assert_true(hud.btn_tutorial != null and hud.btn_tutorial.focus_mode == Control.FOCUS_NONE)
	hud.btn_tutorial.pressed.emit()
	assert_true(hud.tutorial_panel.visible)
	hud.tutorial_panel.set_step(1)
	var tut_reactor := building_mgr.place_building(reactor_data, Vector2i(4, 0), 0)
	assert_not_null(tut_reactor)
	assert_eq(hud.tutorial_panel.current_step, 2)
	hud.tutorial_panel.prev_step()
	assert_eq(hud.tutorial_panel.current_step, 1)
	await get_tree().process_frame

	var tut := hud.tutorial_panel as Control
	var tr := tut.get_global_rect()
	for node_name in ["TopBar", "OverlayToggle", "LayerIndicator", "MinimapPanel", "SpeedControl", "CommandPanel", "BuildToolbar"]:
		var ctrl := hud.get_node_or_null(node_name) as Control
		if ctrl and ctrl.visible:
			assert_false(tr.intersects(ctrl.get_global_rect()), "UX.T1 overlap with %s" % node_name)

	hud.btn_tutorial.pressed.emit()
	assert_false(hud.tutorial_panel.visible)

func test_ux_t2_status_badges_and_shortage() -> void:
	var iso_factory := building_mgr.place_building(factory_data, Vector2i(8, 8), 0)
	assert_not_null(iso_factory)
	network_mgr.recalculate_all(true)
	tick_mgr.refresh_all_building_badges()
	var issue_ids := iso_factory.get_status_issues().map(func(it): return it["id"])
	assert_true(issue_ids.has("no_power") and issue_ids.has("no_supply"))
	assert_true(iso_factory.status_badges_node != null and iso_factory.status_badges_node.visible)
	assert_false(iso_factory.is_processing())

	var t2_turret := building_mgr.place_building(turret_data, Vector2i(-2, 0), 0)
	ResourceManager.set_resource("ammo", 0)
	tick_mgr.refresh_all_building_badges()
	assert_true(t2_turret.get_status_issues().map(func(it): return it["id"]).has("no_ammo"))
	ResourceManager.set_resource("ammo", 20)
	tick_mgr.refresh_all_building_badges()
	assert_false(t2_turret.get_status_issues().map(func(it): return it["id"]).has("no_ammo"))
	building_mgr.remove_building(iso_factory)
	building_mgr.remove_building(t2_turret)

	var t2h_react := building_mgr.place_building(reactor_data, Vector2i(2, 0), 0)
	var t2h_quarry := building_mgr.place_building(quarry_data, Vector2i(4, 0), 0)
	var t2h_conv := building_mgr.place_building(conveyor_data, Vector2i(6, 0), 0)
	var t2h_fact := building_mgr.place_building(factory_data, Vector2i(7, 0), 0)
	building_mgr.place_building(cable_data, Vector2i(3, -1), 0)
	building_mgr.place_building(cable_data, Vector2i(4, -1), 0)
	building_mgr.place_building(cable_data, Vector2i(5, -1), 0)
	building_mgr.place_building(cable_data, Vector2i(6, -1), 0)
	building_mgr.place_building(cable_data, Vector2i(7, -1), 0)
	assert_true(t2h_react != null and t2h_quarry != null and t2h_conv != null and t2h_fact != null)
	network_mgr.recalculate_all(true)
	ResourceManager.set_resource("ore", 0)
	ResourceManager.set_resource("materials", 0)
	tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("ore"), 1)
	assert_eq(ResourceManager.get_resource("materials"), 3)
	assert_false(t2h_fact.has_input_shortage)
	assert_false(t2h_fact.get_status_issues().map(func(it): return it["id"]).has("input_shortage"))

	ResourceManager.set_resource("ore", 1000)
	ResourceManager.set_resource("materials", 1000)
	building_mgr.remove_building(t2h_quarry)
	var t2i_quarry_idle := building_mgr.place_building(quarry_data, Vector2i(5, 3), 0)
	building_mgr.place_building(conveyor_data, Vector2i(6, 2), 0)
	building_mgr.place_building(conveyor_data, Vector2i(6, 1), 0)
	network_mgr.recalculate_all(true)
	assert_false(t2i_quarry_idle.connected_to_power)
	assert_true(t2h_fact.connected_to_supply)
	ResourceManager.set_resource("ore", 1)
	tick_mgr.run_tick()
	assert_true(t2h_fact.has_input_shortage)
	var starved_rates := tick_mgr.get_resource_rates()
	assert_true(int(starved_rates["ore"]["cons"]) == 0 and int(starved_rates["materials"]["net"]) == 0)
	ResourceManager.set_resource("ore", 10)
	assert_false(t2h_fact.has_input_shortage)

	ResourceManager.set_resource("ore", 1000)
	ResourceManager.set_resource("materials", 1000)
	var t2l_mun := building_mgr.place_building(munitions_data, Vector2i(7, 2), 0)
	building_mgr.place_building(cable_data, Vector2i(8, -1), 0)
	building_mgr.place_building(cable_data, Vector2i(9, -1), 0)
	building_mgr.place_building(cable_data, Vector2i(9, 0), 0)
	building_mgr.place_building(cable_data, Vector2i(9, 1), 0)
	building_mgr.place_building(cable_data, Vector2i(9, 2), 0)
	network_mgr.recalculate_all(true)
	ResourceManager.set_resource("ammo", 0)
	ResourceManager.set_resource("ore", 2)
	ResourceManager.set_resource("materials", 1)
	tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("ammo"), 30)
	assert_false(t2l_mun.has_input_shortage)

func test_ux_t3_and_t12_first_click_selection_and_persistent_build() -> void:
	toolbar._demolish_button.pressed.emit()
	assert_eq(placer.current_mode, BuildingPlacer.Mode.DEMOLISHING)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	toolbar._unhandled_input(esc)
	assert_true(placer.current_mode == BuildingPlacer.Mode.IDLE and not toolbar._is_demolishing)

	var cc_list := building_mgr.get_buildings_on_layer(0).filter(func(b): return b.data and b.data.id == &"command_center")
	assert_false(cc_list.is_empty())
	toolbar._demolish_button.pressed.emit()
	placer._highlighted_building = cc_list[0] as Building
	placer._handle_demolish_click()
	assert_eq(building_mgr.get_building_count(&"command_center"), 1)

	var q_btn: Button = toolbar._building_buttons.get(quarry_data)
	assert_true(q_btn != null and q_btn.action_mode == BaseButton.ACTION_MODE_BUTTON_PRESS)
	assert_eq(toolbar.shelf_scroll.mouse_filter, Control.MOUSE_FILTER_PASS)

	q_btn.pressed.emit()
	assert_eq(toolbar._selected_building, quarry_data)
	assert_true(placer.current_mode == BuildingPlacer.Mode.BUILDING and placer.current_building_data == quarry_data)

	var spot_pos := Vector2i(6, 0)
	if not building_mgr.occupancy.is_area_free(0, spot_pos, quarry_data.tile_size):
		spot_pos = Vector2i(10, 0)
	placer.current_grid_pos = spot_pos
	placer.can_place_current = true
	placer._handle_build_click()
	var placed_q := building_mgr.occupancy.get_building_at(0, spot_pos) as Building
	assert_true(placed_q != null and placed_q.data == quarry_data)
	if placed_q:
		var preview := placer._ghost_sprite
		var preview_rect := preview.transform * preview.get_rect()
		var built_rect := placed_q.sprite_node.transform * placed_q.sprite_node.get_rect()
		assert_eq(preview_rect, built_rect, "The preview and built quarry must have the same rendered bounds")
	assert_true(placer.current_mode == BuildingPlacer.Mode.BUILDING and placer.current_building_data == quarry_data)
	assert_eq(toolbar._selected_building, quarry_data)

	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	rmb.pressed = true
	placer._unhandled_input(rmb)
	assert_true(placer.current_mode == BuildingPlacer.Mode.IDLE and toolbar._selected_building == null)

func test_ux_t4_workforce_gauge_zones() -> void:
	tick_mgr.update_workforce_allocation()
	assert_eq(tick_mgr.get_workforce_stats()["zone"], "unemployment")

	var wf_reactor := building_mgr.place_building(reactor_data, Vector2i(-3, 0), 0)
	var wf_quarry := building_mgr.place_building(quarry_data, Vector2i(-5, 0), 0)
	var wf_fact1 := building_mgr.place_building(factory_data, Vector2i(-7, 0), 0)
	assert_true(wf_reactor != null and wf_quarry != null and wf_fact1 != null)
	tick_mgr.update_workforce_allocation()
	assert_eq(tick_mgr.get_workforce_stats()["zone"], "optimal")
	assert_eq(hud.workforce_gauge.get_zone(), "optimal")
	assert_false(wf_fact1.is_understaffed)

	var wf_fact2 := building_mgr.place_building(factory_data, Vector2i(-9, 0), 0)
	tick_mgr.update_workforce_allocation()
	assert_eq(tick_mgr.get_workforce_stats()["zone"], "overload")
	assert_eq(hud.workforce_gauge.get_zone(), "overload")
	assert_true(wf_fact1.is_understaffed or wf_fact2.is_understaffed)

func test_ux_t5_pillar_support_radius() -> void:
	layer_mgr.create_layer(1)
	var pil0 := building_mgr.place_building(pillar_data, Vector2i(2, 2), 0)
	assert_not_null(pil0)
	assert_true(building_mgr.is_position_supported(1, Vector2i(5, 5), Vector2i(1, 1)))
	assert_false(building_mgr.is_position_supported(1, Vector2i(9, 9), Vector2i(1, 1)))
	var far_hab := building_mgr.place_building(hab_data, Vector2i(9, 9), 1)
	assert_true(far_hab != null and far_hab.is_structurally_unsupported)

func test_ux_t6_hover_occlusion_translucency() -> void:
	var behind_q := building_mgr.place_building(quarry_data, Vector2i(2, 2), 0)
	var front_r := building_mgr.place_building(reactor_data, Vector2i(4, 4), 0)
	assert_true(behind_q != null and front_r != null)
	assert_gt(front_r.global_position.y, behind_q.global_position.y)

	var r_rect := front_r.sprite_node.get_rect()
	var upper_probe := front_r.sprite_node.to_global(r_rect.position + Vector2(r_rect.size.x * 0.5, 10.0))
	world.update_occlusion_at_world_pos(upper_probe)
	assert_true(front_r.is_occlusion_faded)
	assert_almost_eq(front_r.visual_root.modulate.a, 0.35, 0.01)
	assert_eq(front_r.sprite_node.modulate, Color(1.0, 1.0, 1.0, 1.0))

	world._input(InputEventMouseMotion.new())
	world.update_occlusion_at_world_pos(upper_probe)
	assert_true(front_r.is_occlusion_faded)
	world.update_occlusion_at_world_pos(Vector2(-5000.0, -5000.0))
	assert_false(front_r.is_occlusion_faded)
	assert_almost_eq(front_r.visual_root.modulate.a, 1.0, 0.01)

func test_ux_t7_resource_net_rates_in_hud() -> void:
	building_mgr.place_building(reactor_data, Vector2i(2, 0), 0)
	building_mgr.place_building(quarry_data, Vector2i(4, 0), 0)
	building_mgr.place_building(conveyor_data, Vector2i(6, 0), 0)
	building_mgr.place_building(factory_data, Vector2i(7, 0), 0)
	building_mgr.place_building(cable_data, Vector2i(3, -1), 0)
	building_mgr.place_building(cable_data, Vector2i(4, -1), 0)
	building_mgr.place_building(cable_data, Vector2i(5, -1), 0)
	building_mgr.place_building(cable_data, Vector2i(6, -1), 0)
	building_mgr.place_building(cable_data, Vector2i(7, -1), 0)
	network_mgr.recalculate_all(true)

	var rates := tick_mgr.get_resource_rates()
	assert_eq(int(rates["energy"]["net"]), 27)
	assert_eq(int(rates["ore"]["net"]), 1)
	assert_eq(int(rates["materials"]["net"]), 3)

	hud._update_all_resources()
	assert_true(hud.label_energy.text.contains("(+27)"))
	assert_true(hud.label_ore.text.contains("(+1)"))
	assert_true(hud.label_materials.text.contains("(+3)"))
	assert_not_null(hud.label_entity_cores)

func test_ux_t8_diagonal_power_grid() -> void:
	var d_react := building_mgr.place_building(reactor_data, Vector2i(4, 4), 0)
	var d_cab := building_mgr.place_building(cable_data, Vector2i(6, 6), 0)
	var d_quarry := building_mgr.place_building(quarry_data, Vector2i(7, 7), 0)
	assert_true(d_react != null and d_cab != null and d_quarry != null)
	network_mgr.recalculate_all(true)
	assert_true(d_cab.connected_to_power and d_quarry.connected_to_power)

func test_ux_t9_non_conducting_edges_hidden_in_overlay() -> void:
	var cable_site := find_free_spot(0, Vector2i(2, 1), Vector2i(10, 10))
	var n_cab1 := building_mgr.place_building(cable_data, cable_site, 0)
	var n_cab2 := building_mgr.place_building(cable_data, cable_site + Vector2i.RIGHT, 0)
	var powered_reactor := building_mgr.place_building(reactor_data, Vector2i(3, 0), 0)
	var powered_quarry := building_mgr.place_building(quarry_data, Vector2i(5, 0), 0)
	var powered_conveyor := building_mgr.place_building(conveyor_data, Vector2i(5, 2), 0)
	var n_dead_cab := building_mgr.place_building(cable_data, Vector2i(7, 0), 0)
	var isolated_size := Vector2i(conveyor_data.tile_size.x + factory_data.tile_size.x, factory_data.tile_size.y)
	var isolated_site := find_free_spot(0, isolated_size, Vector2i(-8, 6))
	var n_conv := building_mgr.place_building(conveyor_data, isolated_site, 0)
	var n_fact_iso := building_mgr.place_building(factory_data, isolated_site + Vector2i.RIGHT, 0)
	var unpowered_size := Vector2i(quarry_data.tile_size.x + isolated_size.x, maxi(quarry_data.tile_size.y, isolated_size.y))
	var unpowered_site := find_free_spot(0, unpowered_size, Vector2i(18, 4))
	var n_q_unpow := building_mgr.place_building(quarry_data, unpowered_site, 0)
	var conveyor_pos := unpowered_site + Vector2i(quarry_data.tile_size.x, 0)
	var n_conv_unpow := building_mgr.place_building(conveyor_data, conveyor_pos, 0)
	var n_f_unpow := building_mgr.place_building(factory_data, conveyor_pos + Vector2i.RIGHT, 0)
	var fixtures := [n_cab1, n_cab2, powered_reactor, powered_quarry, powered_conveyor,
		n_dead_cab, n_conv, n_fact_iso, n_q_unpow, n_conv_unpow, n_f_unpow]
	assert_does_not_have(fixtures, null, "All buildings must fit without overlapping on the generated surface")
	if null in fixtures:
		return
	network_mgr.recalculate_all(true)

	var pg: PowerGrid = network_mgr.get_power_grid()
	var sc: SupplyChain = network_mgr.get_supply_chain()
	assert_true(powered_quarry.connected_to_power)
	assert_gt(pg.get_all_edges().size(), pg.get_conducting_edges().size())
	for e in pg.get_conducting_edges():
		var u := e[0] as Building
		var v := e[1] as Building
		assert_true(u != n_cab1 and v != n_cab1 and u != n_cab2 and v != n_cab2)
		assert_true(u != n_dead_cab and v != n_dead_cab)
	assert_false(n_q_unpow.connected_to_power)
	assert_has(sc.get_connected_component(n_conv), n_fact_iso, "The isolated branch must have a physical edge")
	assert_false(n_fact_iso.connected_to_supply)
	assert_has(sc.get_connected_component(n_q_unpow), n_f_unpow, "The unpowered branch must have a physical route")
	assert_true(n_f_unpow.connected_to_supply)
	var hidden_buildings := [n_conv, n_fact_iso, n_q_unpow, n_conv_unpow, n_f_unpow]
	var supply_edges := sc.get_conducting_edges()
	assert_true(supply_edges.any(func(edge): return edge.has(powered_quarry) and edge.has(powered_conveyor)),
		"The overlay must include the working supply connection")
	for e in supply_edges:
		assert_does_not_have(hidden_buildings, e[0])
		assert_does_not_have(hidden_buildings, e[1])

func test_ux_t10_shield_idle_zero_mw_and_centered_coverage() -> void:
	var s10_shield := building_mgr.place_building(shield_data, Vector2i(0, 2), 0)
	assert_not_null(s10_shield)
	defense_sys.shield_controller.deactivate()
	network_mgr.recalculate_all(true)
	ResourceManager.set_resource("energy", 100)
	tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("energy"), 110)
	assert_true(s10_shield.is_operational)

	defense_sys.shield_controller.activate()
	assert_true(defense_sys.shield_controller.is_position_shielded(0, Vector2i(-6, 2), Vector2i(2, 2)))
	assert_false(defense_sys.shield_controller.is_position_shielded(0, Vector2i(-7, 2), Vector2i(2, 2)))
	tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("energy"), 114)

func test_ux_t11_lower_elevator_green_frame() -> void:
	layer_mgr.create_layer(1)
	var e11_bot := building_mgr.place_building(elevator_data, Vector2i(2, 2), 0)
	assert_not_null(e11_bot)
	layer_mgr.set_active_layer(1)
	assert_gte(placer.z_index, 90)
	assert_eq(placer.current_mode, BuildingPlacer.Mode.IDLE)
	var found_below := false
	for b in building_mgr.get_buildings_on_layer(GameState.current_layer - 1):
		if b == e11_bot and b.data and b.data.connects_layers:
			found_below = true
	assert_true(found_below)
