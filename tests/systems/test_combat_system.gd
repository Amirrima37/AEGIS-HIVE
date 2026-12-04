extends "res://tests/colony_fixture.gd"

func before_each() -> void:
	await super.before_each()
	ResourceManager.set_resource("ore", 5000)
	ResourceManager.set_resource("materials", 5000)
	ResourceManager.set_resource("energy", 2000)
	ResourceManager.set_resource("ammo", 500)

func test_t4_1_threat_wave_lifecycle() -> void:
	threat_mgr.countdown_seconds = 50.0
	threat_mgr.step_countdown(1.0)
	assert_almost_eq(threat_mgr.countdown_seconds, 49.0, 0.01)

	GameState.game_speed = 3.0
	threat_mgr.step_countdown(1.0)
	assert_almost_eq(threat_mgr.countdown_seconds, 46.0, 0.01)

	GameState.is_paused = true
	threat_mgr.step_countdown(2.0)
	assert_almost_eq(threat_mgr.countdown_seconds, 46.0, 0.01)

	GameState.is_paused = false
	GameState.game_speed = 1.0

	var start_calls: Array[int] = []
	var end_calls: Array[int] = []
	var on_start := func(w: int): start_calls.append(w)
	var on_end := func(w: int): end_calls.append(w)
	EventBus.enemy_wave_start.connect(on_start)
	EventBus.enemy_wave_ended.connect(on_end)

	threat_mgr.countdown_seconds = 0.2
	threat_mgr.step_countdown(0.5)
	assert_true(threat_mgr.wave_active)
	assert_eq(start_calls.size(), 1)
	assert_true(defense_sys.shield_controller.is_active)
	assert_gt(enemy_mgr.get_alive_count(), 0)

	for enemy in enemy_mgr.get_alive_enemies():
		enemy.take_damage(99999)

	assert_eq(enemy_mgr.get_alive_count(), 0)
	assert_false(threat_mgr.wave_active)
	assert_eq(end_calls.size(), 1)

	EventBus.enemy_wave_start.disconnect(on_start)
	EventBus.enemy_wave_ended.disconnect(on_end)

func test_t4_2_enemy_spawn_and_layer_y_sort() -> void:
	var edge_cells := enemy_mgr.get_valid_edge_spawn_cells(0)
	assert_false(edge_cells.is_empty())

	var swarmer := enemy_mgr.spawn_enemy(&"fauna_swarmer", 0)
	assert_not_null(swarmer)
	assert_true(edge_cells.has(swarmer.grid_position))
	assert_true(swarmer.get_parent() != null and swarmer.get_parent().name == "Buildings")
	assert_true(swarmer.get_parent().y_sort_enabled)
	assert_true(swarmer.sprite_node != null and swarmer.sprite_node.texture != null)

	layer_mgr.create_layer(-1)
	layer_mgr.set_active_layer(-1)
	assert_false(layer_mgr.layers[0].tile_map_layer.visible)
	assert_false(swarmer.is_visible_in_tree())
	layer_mgr.set_active_layer(0)
	assert_true(swarmer.is_visible_in_tree())

func test_t4_3_swarmer_targets_cables_via_astar() -> void:
	var cable_data := load("res://data/buildings/power_cable.tres") as BuildingData
	var wall_data := load("res://data/buildings/defense_wall.tres") as BuildingData
	var origin := find_free_spot(0, Vector2i(7, 5), Vector2i(8, 8))
	assert_lt(origin.x, 9000)

	var cable := building_mgr.place_building(cable_data, origin + Vector2i(1, 2), 0)
	assert_not_null(cable)

	var wall_cells: Array[Vector2i] = []
	for dy in range(1, 4):
		var wp := origin + Vector2i(3, dy)
		assert_not_null(building_mgr.place_building(wall_data, wp, 0))
		wall_cells.append(wp)

	network_mgr.recalculate_all(true)
	var swarmer := enemy_mgr.spawn_enemy(&"fauna_swarmer", 0, origin + Vector2i(5, 2))
	assert_not_null(swarmer)
	swarmer.recalculate_path(building_mgr.occupancy, building_mgr)
	assert_eq(swarmer.current_target, cable)
	assert_false(swarmer.current_path.is_empty())
	for step_cell in swarmer.current_path:
		assert_false(wall_cells.has(step_cell))

	var ctx := {"building_manager": building_mgr, "occupancy": building_mgr.occupancy, "defense_system": defense_sys, "enemy_manager": enemy_mgr}
	var start_hp := cable.current_hp
	for _i in range(60):
		if not is_instance_valid(cable) or cable.current_hp < start_hp:
			break
		swarmer.step_ai(0.25, ctx)
	assert_true(not is_instance_valid(cable) or cable.current_hp < start_hp)

func test_t4_4_stalker_breaches_wall_and_repaths() -> void:
	var factory_data := load("res://data/buildings/factory.tres") as BuildingData
	var wall_data := load("res://data/buildings/defense_wall.tres") as BuildingData
	layer_mgr.create_layer(2)
	building_mgr.occupancy.init_grid(layer_mgr)

	var inner_pos := Vector2i(0, 0)
	var inner_fact := building_mgr.place_building(factory_data, inner_pos, 2)
	assert_not_null(inner_fact)

	for dx in range(2):
		building_mgr.place_building(wall_data, inner_pos + Vector2i(dx, -1), 2)
		building_mgr.place_building(wall_data, inner_pos + Vector2i(dx, 2), 2)
	for dy in range(2):
		building_mgr.place_building(wall_data, inner_pos + Vector2i(-1, dy), 2)
		building_mgr.place_building(wall_data, inner_pos + Vector2i(2, dy), 2)

	var spawn_pos := inner_pos + Vector2i(4, 0)
	assert_true(building_mgr.occupancy.find_path(2, spawn_pos, inner_pos).is_empty())

	var stalker := enemy_mgr.spawn_enemy(&"fauna_stalker", 2, spawn_pos)
	assert_not_null(stalker)
	stalker.recalculate_path(building_mgr.occupancy, building_mgr)
	assert_true(stalker.current_target != null and ((stalker.current_target is WallNode) or stalker.current_target.data.defense_role == "wall"))

	var target_wall := stalker.current_target as Building
	var wall_pos := target_wall.grid_position
	var rev_before := building_mgr.occupancy.grid_revision
	var ctx := {"building_manager": building_mgr, "occupancy": building_mgr.occupancy, "defense_system": defense_sys, "enemy_manager": enemy_mgr}

	for _step in range(120):
		if target_wall.current_hp <= 0:
			break
		stalker.step_ai(1.2, ctx)

	assert_lte(target_wall.current_hp, 0)
	assert_gt(building_mgr.occupancy.grid_revision, rev_before)
	assert_false(building_mgr.occupancy.is_blocked(2, wall_pos))
	assert_true(stalker.needs_repath)

	stalker.step_ai(0.1, ctx)
	assert_false(stalker.needs_repath)
	assert_eq(stalker.current_target, inner_fact)

func test_t4_5_burrower_underground_geofront() -> void:
	layer_mgr.create_layer(-1)
	var quarry_data := load("res://data/buildings/quarry.tres") as BuildingData
	var q_pos := find_free_spot(-1, Vector2i(2, 2), Vector2i(0, 0))
	assert_lt(q_pos.x, 9000)
	var ug_quarry := building_mgr.place_building(quarry_data, q_pos, -1)
	assert_not_null(ug_quarry)

	var burrower := enemy_mgr.spawn_enemy(&"fauna_burrower", -1)
	assert_not_null(burrower)
	assert_eq(burrower.z_level, -1)
	burrower.recalculate_path(building_mgr.occupancy, building_mgr)
	assert_eq(burrower.current_target, ug_quarry)

	var ctx := {"building_manager": building_mgr, "occupancy": building_mgr.occupancy, "defense_system": defense_sys, "enemy_manager": enemy_mgr}
	var start_hp := ug_quarry.current_hp
	for _i in range(120):
		if ug_quarry.current_hp < start_hp:
			break
		burrower.step_ai(0.25, ctx)
	assert_lt(ug_quarry.current_hp, start_hp)

func test_t4_6_turret_auto_scan_and_ammo_consumption() -> void:
	layer_mgr.create_layer(-1)
	var turret_data := load("res://data/buildings/autocannon_turret.tres") as BuildingData
	var reactor_data := load("res://data/buildings/fusion_reactor.tres") as BuildingData
	var arena := find_free_spot(0, Vector2i(5, 3), Vector2i(-12, 8))
	assert_lt(arena.x, 9000)

	var reactor := building_mgr.place_building(reactor_data, arena, 0)
	var turret := building_mgr.place_building(turret_data, arena + Vector2i(2, 0), 0)
	assert_true(reactor != null and turret != null)
	network_mgr.recalculate_all(true)
	turret.connected_to_power = true
	turret.update_operational_state()

	ResourceManager.set_resource("ammo", 25)
	var e_same := enemy_mgr.spawn_enemy(&"fauna_swarmer", 0, arena + Vector2i(4, 0))
	var e_other := enemy_mgr.spawn_enemy(&"fauna_swarmer", -1, Vector2i(0, 0))
	assert_true(e_same != null and e_other != null)

	var other_hp_before := e_other.current_hp
	defense_sys.turret_manager._cooldowns.clear()
	assert_gte(defense_sys.turret_manager.scan_and_fire_all(enemy_mgr.get_alive_enemies()), 1)
	assert_lt(ResourceManager.get_resource("ammo"), 25)
	assert_true(e_same.is_dead or e_same.current_hp < 90)
	assert_eq(e_other.current_hp, other_hp_before)

func test_t4_7_shield_absorbs_enemy_damage() -> void:
	var shield_data := load("res://data/buildings/shield_generator.tres") as BuildingData
	var quarry_data := load("res://data/buildings/quarry.tres") as BuildingData
	var reactor_data := load("res://data/buildings/fusion_reactor.tres") as BuildingData
	var arena := find_free_spot(0, Vector2i(6, 3), Vector2i(8, -10))
	assert_lt(arena.x, 9000)

	var reactor := building_mgr.place_building(reactor_data, arena, 0)
	var gen := building_mgr.place_building(shield_data, arena + Vector2i(2, 0), 0)
	var protected_q := building_mgr.place_building(quarry_data, arena + Vector2i(4, 0), 0)
	assert_true(reactor != null and gen != null and protected_q != null)
	network_mgr.recalculate_all(true)
	gen.connected_to_power = true
	gen.update_operational_state()

	defense_sys.shield_controller.activate()
	var hp_before := protected_q.current_hp
	assert_eq(defense_sys.route_building_damage(protected_q, 100), 0)
	assert_eq(protected_q.current_hp, hp_before)

	gen.take_damage(int(gen.data.max_hp * 0.7))
	var rem_partial := defense_sys.route_building_damage(protected_q, 100)
	assert_true(rem_partial > 0 and rem_partial < 100)

func test_t4_8_cataclysm_acid_rain_uses_armor_deck() -> void:
	layer_mgr.create_layer(1)
	var fact_data := load("res://data/buildings/factory.tres") as BuildingData
	var deck_data := load("res://data/buildings/armor_deck.tres") as BuildingData

	var p_cov := find_free_spot(0, Vector2i(2, 2), Vector2i(4, 4))
	while not building_mgr.occupancy.is_area_free(1, p_cov, Vector2i(2, 2)):
		p_cov += Vector2i(2, 0)
	var p_exp := find_free_spot(0, Vector2i(2, 2), Vector2i(-10, 4))
	var p_part := find_free_spot(0, Vector2i(3, 2), Vector2i(-10, -4))
	while not building_mgr.occupancy.is_area_free(1, p_part + Vector2i(1, 0), Vector2i(2, 2)):
		p_part += Vector2i(0, 2)

	var fact_covered := building_mgr.place_building(fact_data, p_cov, 0)
	var armor_deck := building_mgr.place_building(deck_data, p_cov, 1)
	var fact_exposed := building_mgr.place_building(fact_data, p_exp, 0)
	var fact_partial := building_mgr.place_building(fact_data, p_part, 0)
	var deck_partial := building_mgr.place_building(deck_data, p_part + Vector2i(1, 0), 1)
	assert_true(fact_covered != null and armor_deck != null and fact_exposed != null and fact_partial != null and deck_partial != null)

	var cov_hp := fact_covered.current_hp
	var deck_hp := armor_deck.current_hp
	var exp_hp := fact_exposed.current_hp
	var part_hp := fact_partial.current_hp

	cataclysm_ctrl.start_acid_rain(4, 45)
	assert_eq(fact_covered.current_hp, cov_hp)
	assert_lt(armor_deck.current_hp, deck_hp)
	assert_lt(fact_exposed.current_hp, exp_hp)
	assert_lt(fact_partial.current_hp, part_hp)
	assert_gte(cataclysm_ctrl.get_active_hazards("acid_crater").size(), 1)

func test_t4_9_cataclysm_ion_storm_spares_geofront() -> void:
	layer_mgr.create_layer(1)
	layer_mgr.create_layer(-1)

	var reactor_data := load("res://data/buildings/fusion_reactor.tres") as BuildingData
	var factory_data := load("res://data/buildings/factory.tres") as BuildingData
	var deck_data := load("res://data/buildings/armor_deck.tres") as BuildingData
	var elev_data := load("res://data/buildings/shaft_elevator.tres") as BuildingData
	var cable_data := load("res://data/buildings/power_cable.tres") as BuildingData

	var safe := Vector2i(9999, 9999)
	for rx in range(-10, 8):
		for ry in range(-10, 8):
			var cand := Vector2i(rx, ry)
			var ok0 := building_mgr.occupancy.is_area_free(0, cand, Vector2i(8, 4))
			var ok_m1 := building_mgr.occupancy.is_area_free(-1, cand + Vector2i(2, 2), Vector2i(4, 2))
			var ok_1 := building_mgr.occupancy.is_area_free(1, cand, Vector2i(8, 2))
			var isolated := true
			for b in building_mgr.get_buildings_on_layer(0):
				if Rect2i(cand, Vector2i(8, 4)).grow(2).intersects(Rect2i(b.grid_position, b.data.tile_size)):
					isolated = false
			if ok0 and ok_m1 and ok_1 and isolated:
				safe = cand
				break
		if safe.x < 9000:
			break
	assert_lt(safe.x, 9000, "T4.9: Need synchronized 8x4 region across z=-1,0,1")

	var reactor := building_mgr.place_building(reactor_data, safe + Vector2i(2, 0), 0)
	var exposed_f := building_mgr.place_building(factory_data, safe + Vector2i(4, 0), 0)
	var elev_0 := building_mgr.place_building(elev_data, safe + Vector2i(2, 2), 0)
	var armor_f := building_mgr.place_building(factory_data, safe, 0)
	var armor_d := building_mgr.place_building(deck_data, safe, 1)
	var elev_m1 := building_mgr.place_building(elev_data, safe + Vector2i(2, 2), -1)
	var geo_f := building_mgr.place_building(factory_data, safe + Vector2i(4, 2), -1)
	var armor_f2 := building_mgr.place_building(factory_data, safe + Vector2i(6, 0), 0)
	var open_cab := building_mgr.place_building(cable_data, safe + Vector2i(4, 2), 0)
	var open_cab2 := building_mgr.place_building(cable_data, safe + Vector2i(5, 2), 0)
	var armor_d2 := building_mgr.place_building(deck_data, safe + Vector2i(6, 0), 1)
	assert_true(reactor != null and exposed_f != null and armor_f != null and armor_d != null and elev_0 != null and elev_m1 != null and geo_f != null and open_cab != null and open_cab2 != null and armor_f2 != null and armor_d2 != null)

	network_mgr.recalculate_all(true)
	assert_true(exposed_f.connected_to_power and armor_f.connected_to_power and armor_f2.connected_to_power and geo_f.connected_to_power)

	var bridge_position := open_cab2.grid_position
	building_mgr.remove_building(open_cab2)
	network_mgr.recalculate_all(true)
	assert_false(armor_f2.connected_to_power)
	open_cab2 = building_mgr.place_building(cable_data, bridge_position, 0)
	network_mgr.recalculate_all(true)
	assert_true(armor_f2.connected_to_power)

	defense_sys.shield_controller.deactivate()
	cataclysm_ctrl.start_ion_storm(3)
	assert_false(exposed_f.connected_to_power)
	assert_false(open_cab.connected_to_power)
	assert_false(armor_f2.connected_to_power)
	assert_true(armor_f.connected_to_power)
	assert_true(geo_f.connected_to_power)

	for _t in range(3):
		cataclysm_ctrl.process_cataclysm_tick()
	assert_eq(cataclysm_ctrl.active_ion_storm_ticks, 0)
	assert_true(exposed_f.connected_to_power and armor_f2.connected_to_power)

	var before := ResourceManager.get_resource("energy")
	tick_mgr.run_tick()
	var baseline_delta := ResourceManager.get_resource("energy") - before
	GameState.unlock_tech(&"superconductivity")
	before = ResourceManager.get_resource("energy")
	tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("energy") - before, baseline_delta)
	cataclysm_ctrl.start_ion_storm(2)
	assert_true(open_cab.connected_to_power and armor_f2.connected_to_power)
	assert_false(exposed_f.connected_to_power)

func test_t4_10_cataclysm_seismic_triggers_integrity() -> void:
	layer_mgr.create_layer(-1)
	var pillar_data := load("res://data/buildings/support_pillar.tres") as BuildingData
	var p_pos := find_free_spot(-1, Vector2i(1, 1), Vector2i(3, 3))
	var pillar := building_mgr.place_building(pillar_data, p_pos, -1)
	assert_not_null(pillar)

	var integrity_signals: Array[int] = []
	var on_comp := func(z: int, _reason: String): integrity_signals.append(z)
	EventBus.layer_integrity_compromised.connect(on_comp)
	layer_mgr._compromised_layers.erase(-1)

	var hp_before := pillar.current_hp
	assert_eq(cataclysm_ctrl.start_seismic_quake(-1), -1)
	assert_lt(pillar.current_hp, hp_before)
	var fissures := cataclysm_ctrl.get_active_hazards("seismic_fissure")
	assert_gte(fissures.size(), 2)
	var dust := fissures[0].get_node_or_null("FissureDust") as CPUParticles2D
	assert_not_null(dust)
	assert_true(dust.one_shot and dust.emitting)
	assert_true(dust.get_node_or_null("ConcreteChips") is CPUParticles2D)
	assert_true(building_mgr.occupancy.is_blocked(-1, fissures[0].grid_position))
	assert_true(layer_mgr.get_compromised_layers().has(-1))
	assert_true(integrity_signals.has(-1))

	EventBus.layer_integrity_compromised.disconnect(on_comp)
	cataclysm_ctrl.clear_all_cataclysms()
	assert_false(building_mgr.occupancy.is_blocked(-1, fissures[0].grid_position))

func test_cataclysm_effects_follow_layer_and_end_events() -> void:
	var effects := world.get_node("CataclysmEffects") as CanvasLayer
	var overlay := effects.get_node("Overlay") as ColorRect
	var frame_copy := effects.get_node("ColonyFrame") as BackBufferCopy
	var weather := overlay.material as ShaderMaterial
	assert_lt(effects.layer, hud.layer)
	assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	layer_mgr.create_layer(1)
	layer_mgr.create_layer(-1)
	layer_mgr.set_active_layer(1)

	cataclysm_ctrl.start_acid_rain(1, 1)
	cataclysm_ctrl.start_ion_storm(3)
	effects.call("_process", 0.3)
	assert_true(overlay.visible)
	assert_true(frame_copy.visible)
	assert_eq(weather.get_shader_parameter("effect_strength"), Vector3(1, 1, 0))

	layer_mgr.set_active_layer(-1)
	effects.call("_process", 0.3)
	assert_false(overlay.visible)
	assert_false(frame_copy.visible)
	layer_mgr.set_active_layer(0)
	effects.call("_process", 0.3)
	assert_eq(weather.get_shader_parameter("effect_strength"), Vector3(1, 1, 0))
	var bolt := effects.get("_discharge") as Node2D
	assert_not_null(bolt)
	assert_true(bolt.get_parent() == layer_mgr.get_layer_data(0).tile_map_layer)
	assert_true(bolt.get_child(0) is PointLight2D)

	cataclysm_ctrl.process_cataclysm_tick()
	effects.call("_process", 0.3)
	assert_eq(weather.get_shader_parameter("effect_strength"), Vector3(0, 1, 0))
	cataclysm_ctrl.clear_all_cataclysms()
	effects.call("_process", 0.3)
	assert_false(overlay.visible)
	assert_false(effects.is_processing())
	assert_false(hud.threat_status_badge.visible)

	var camera := main_node.get_node("Camera2D") as IsometricCamera
	var initial_amplitude := camera.shake_emitter.noise.amplitude
	var shake_enabled := bool(SettingsManager.values["camera_shake"])
	SettingsManager.values["camera_shake"] = false
	cataclysm_ctrl.start_seismic_quake(0)
	effects.call("_process", 0.016)
	assert_eq(camera.shake_emitter.noise.amplitude, initial_amplitude)
	assert_eq(weather.get_shader_parameter("effect_strength"), Vector3(0, 0, 1))
	assert_true(overlay.visible)
	assert_true(hud.threat_status_badge.visible)
	SettingsManager.values["camera_shake"] = true
	cataclysm_ctrl.start_seismic_quake(0)
	assert_true(camera.shake_emitter.is_emitting())
	SettingsManager.values["camera_shake"] = shake_enabled
	cataclysm_ctrl.clear_all_cataclysms()
	effects.call("_process", 0.3)
	assert_false(overlay.visible)

func test_t4_11_entity_boss_barrier_and_energy_overload() -> void:
	ResourceManager.set_resource("entity_cores", 0)
	ResourceManager.set_resource("energy", 1000)

	var boss := enemy_mgr.spawn_enemy(&"entity_core_harbinger", 0) as EntityBoss
	assert_not_null(boss)
	assert_eq(boss.data.tile_size, Vector2i(3, 3))
	assert_eq(boss.anomaly_shield_hp, 2000)

	var hp_before := boss.current_hp
	boss.take_typed_damage(100, "turret")
	assert_lte(hp_before - boss.current_hp, 10)

	var broken_events: Array = []
	var defeated_events: Array = []
	var on_broken := func(ent: Node2D): broken_events.append(ent)
	var on_defeated := func(ent: Node2D, core: int): defeated_events.append([ent, core])
	EventBus.entity_shield_broken.connect(on_broken)
	EventBus.entity_defeated.connect(on_defeated)

	assert_true(enemy_mgr.activate_city_energy_overload())
	assert_lt(ResourceManager.get_resource("energy"), 1000)
	assert_true(boss.anomaly_shield_hp == 0 and boss.vulnerable_timer > 0.0)
	assert_eq(broken_events.size(), 1)

	var hp_vuln := boss.current_hp
	boss.take_typed_damage(100, "turret")
	assert_eq(hp_vuln - boss.current_hp, 100)

	boss.take_typed_damage(10000, "railgun")
	assert_gte(ResourceManager.get_resource("entity_cores"), 1)
	assert_eq(defeated_events.size(), 1)

	EventBus.entity_shield_broken.disconnect(on_broken)
	EventBus.entity_defeated.disconnect(on_defeated)

func test_t4_13_procedural_prehook_building_visual_root_and_rim_shader() -> void:
	var fact_data := load("res://data/buildings/factory.tres") as BuildingData
	var pos := find_free_spot(0, Vector2i(2, 2), Vector2i(-14, 12))
	var b := building_mgr.place_building(fact_data, pos, 0)
	assert_not_null(b)

	b.connected_to_power = false
	b.update_operational_state()
	b.take_damage(int(b.data.max_hp * 0.6))

	assert_not_null(b.visual_root)
	assert_eq(b.sprite_node.get_parent(), b.visual_root)
	assert_eq(b.orientation_step, 0)
	assert_true(b.status_rim_node != null and b.status_rim_node.material is ShaderMaterial)
	assert_true(b.status_rim_node.visible)
	assert_false(b.is_processing())

	b.hide_base_sprite = true
	assert_false(b.sprite_node.visible)
	assert_true(b.status_rim_node.visible)

func test_t4_14_hud_wave_and_command_center_collapse() -> void:
	threat_mgr._emit_countdown_status()
	await get_tree().process_frame
	assert_true(hud.label_wave.text.contains("ВОЛНА"))

	cataclysm_ctrl.start_acid_rain(2, 10)
	assert_true(hud.threat_status_badge != null and hud.threat_status_badge.visible)
	assert_true(hud.threat_status_badge.text.contains("КИСЛОТ"))

	ResourceManager.set_resource("energy", 800)
	var boss := enemy_mgr.spawn_enemy(&"entity_core_harbinger", 0) as EntityBoss
	assert_not_null(boss)
	cmd_panel.set_expanded(true)
	await get_tree().process_frame
	assert_true(cmd_panel.btn_energy_overload != null and not cmd_panel.btn_energy_overload.disabled)
	assert_eq(cmd_panel.btn_energy_overload.focus_mode, Control.FOCUS_NONE)

	cmd_panel.btn_energy_overload.pressed.emit()
	assert_eq(boss.anomaly_shield_hp, 0)

	EventBus.command_center_destroyed.emit()
	assert_true(GameState.colony_collapsed)
	assert_true(hud.collapse_overlay != null and hud.collapse_overlay.visible)
	assert_eq(hud.collapse_restart_btn.focus_mode, Control.FOCUS_NONE)

	hud.hide_collapse_overlay()
	GameState.colony_collapsed = false
	GameState.set_game_mode(GameState.GameMode.UNLIMITED)
	GameState.set_combat_power_shift(true)
	assert_true(cmd_panel._sandbox_card != null and cmd_panel._sandbox_card.visible)

	var sv_stress := SubViewport.new()
	sv_stress.size = Vector2i(1280, 800)
	sv_stress.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	main_node.add_child(sv_stress)
	var stress_hud := (load("res://ui/hud.tscn") as PackedScene).instantiate() as GameHUD
	sv_stress.add_child(stress_hud)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(stress_hud.threat_status_badge != null and stress_hud.threat_status_badge.visible)
	assert_true(stress_hud.directive_status_badge != null and stress_hud.directive_status_badge.visible)
	var top_bar := stress_hud.get_node_or_null("TopBar") as Control
	assert_true(top_bar != null and top_bar.get_global_rect().size.x <= 1281.0)
	sv_stress.queue_free()

func test_t4_15_ready_made_addons_beehave_phantom_camera_and_shaders() -> void:
	var unit := enemy_mgr.spawn_enemy(&"fauna_swarmer", 0)
	assert_not_null(unit)
	assert_true(unit.ai_tree != null and unit.ai_tree is BeehaveTree)
	var leaves := unit.ai_tree.get_leaf_names()
	for req_leaf in ["ChooseTarget", "AttackBuilding", "WallBreak", "MoveTo", "ChangeLayer"]:
		assert_true(leaves.has(req_leaf))

	layer_mgr.create_layer(1)
	assert_true(enemy_mgr.get_valid_edge_spawn_cells(1).is_empty())
	var upper_enemy := enemy_mgr.spawn_enemy(&"fauna_swarmer", 1, Vector2i.ZERO)
	assert_true(upper_enemy != null and upper_enemy.z_level == 1)
	enemy_mgr.step_all(0.1)
	assert_eq(upper_enemy.z_level, 0)
	enemy_mgr.clear_all_enemies()

	var cam := main_node.find_child("Camera2D", true, false) as IsometricCamera
	assert_not_null(cam)
	assert_false("_shake_strength" in cam)
	assert_true(cam.get_node_or_null("PhantomCameraHost") is PhantomCameraHost)
	assert_true(cam.phantom_cam is PhantomCamera2D)
	assert_true(cam.shake_emitter is PhantomCameraNoiseEmitter2D)
	var prev_shake: bool = bool(SettingsManager.values.get("camera_shake", true))
	SettingsManager.values["camera_shake"] = true
	cam.trigger_shake(10.0, 0.35)
	assert_true(cam.shake_emitter.is_emitting())
	cam.shake_emitter.stop(false)
	SettingsManager.values["camera_shake"] = prev_shake

	assert_true(ResourceLoader.exists("res://shaders/shield_dome.gdshader"))
	assert_true(ResourceLoader.exists("res://shaders/shockwave_2d.gdshader"))

	var gen_data := load("res://data/buildings/shield_generator.tres") as BuildingData
	var reactor_data := load("res://data/buildings/fusion_reactor.tres") as BuildingData
	var site_size := Vector2i(gen_data.tile_size.x + reactor_data.tile_size.x, maxi(gen_data.tile_size.y, reactor_data.tile_size.y))
	var p_gen := find_free_spot(0, site_size, Vector2i(14, 14))
	var p_rea := p_gen + Vector2i(gen_data.tile_size.x, 0)
	var gen := building_mgr.place_building(gen_data, p_gen, 0)
	var rea := building_mgr.place_building(reactor_data, p_rea, 0)
	assert_not_null(gen, "Shield generator must fit on the test site")
	assert_not_null(rea, "Reactor must fit next to the generator")
	if gen == null or rea == null:
		return
	network_mgr.recalculate_all(true)
	assert_true(gen.connected_to_power, "Reactor must power the shield generator")
	defense_sys.shield_controller.activate()
	var dome := gen.get_node_or_null("ShieldDome")
	var dome_rect := dome.get_node_or_null("DomeShaderRect") as ColorRect if dome else null
	var dome_material := dome_rect.material as ShaderMaterial if dome_rect else null
	assert_not_null(dome_material, "Activating the powered shield must display its shader")
	if dome_material:
		assert_eq(dome_material.shader, ShieldController.get_dome_shader())
	defense_sys.shield_controller.deactivate()

	ResourceManager.set_resource("energy", 1000)
	var boss := enemy_mgr.spawn_enemy(&"entity_core_harbinger", 0) as EntityBoss
	assert_not_null(boss)
	assert_true(enemy_mgr.activate_city_energy_overload())
	assert_true(is_instance_valid(enemy_mgr.last_shockwave_vfx))
	var sw_rect := enemy_mgr.last_shockwave_vfx.get_node_or_null("ShockwaveRect") as ColorRect
	assert_true(sw_rect != null and sw_rect.material is ShaderMaterial)
	assert_eq((sw_rect.material as ShaderMaterial).shader, EnemyManager.get_shockwave_shader())
	enemy_mgr.last_shockwave_vfx.queue_free()

func test_spawn_points_have_terrain_paths() -> void:
	var surface := layer_mgr.get_layer_data(0)
	var terrain := surface.tile_map_layer
	var origin := Vector2i.ZERO
	var bounds := terrain.get_used_rect()
	var island := bounds.end + Vector2i(2, 2)
	terrain.set_cell(island, terrain.get_cell_source_id(origin), terrain.get_cell_atlas_coords(origin), terrain.get_cell_alternative_tile(origin))
	surface.index_terrain()
	assert_has(surface.rim_cells, island, "The isolated terrace must be a rim cell")
	assert_ne(surface.terrain_components.get(island), surface.terrain_components.get(origin))
	var edge := enemy_mgr.get_valid_edge_spawn_cells(0)
	terrain.erase_cell(island)
	surface.index_terrain()
	assert_gt(edge.size(), 0)
	assert_does_not_have(edge, island, "A disconnected rim must be excluded from colony attack spawns")
	for pos in edge:
		assert_false(building_mgr.occupancy.find_path(0, pos, origin).is_empty())
