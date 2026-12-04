extends "res://tests/colony_fixture.gd"

func _check_focus_none(node: Node) -> int:
	var count := 0
	if node is Button and node.focus_mode != Control.FOCUS_NONE:
		count += 1
	for c in node.get_children():
		count += _check_focus_none(c)
	return count

func _assert_no_ui_overlaps(hud_node: GameHUD, vp_size: Vector2, case_label: String) -> void:
	var panels: Array[Control] = []
	for node_name in ["TopBar", "OverlayToggle", "LayerIndicator", "MinimapPanel", "SpeedControl", "CommandPanel", "BuildToolbar", "TutorialPanel"]:
		var ctrl := hud_node.get_node_or_null(node_name) as Control
		if ctrl and ctrl.visible:
			panels.append(ctrl)
	var screen_rect := Rect2(Vector2(-1.0, -1.0), vp_size + Vector2(2.0, 2.0))
	for i in range(panels.size()):
		var a := panels[i]
		var ra := a.get_global_rect()
		assert_true(screen_rect.encloses(ra), "Bounds [%s]: '%s' %s exceeds %s" % [case_label, a.name, str(ra), str(vp_size)])
		for j in range(i + 1, panels.size()):
			var b := panels[j]
			var rb := b.get_global_rect()
			assert_false(ra.intersects(rb), "Overlap [%s]: '%s' intersects '%s'" % [case_label, a.name, b.name])

func test_gui_t1_to_t3_dock_shelf_filtering_and_close() -> void:
	var layer_ind := main_node.find_child("LayerIndicator", true, false) as LayerIndicator
	var speed_ctrl := main_node.find_child("SpeedControl", true, false) as SpeedControl
	var overlay_toggle := main_node.find_child("OverlayToggle", true, false) as OverlayToggle
	var minimap := main_node.find_child("MinimapPanel", true, false) as MinimapPanel
	assert_true(hud != null and toolbar != null and layer_ind != null and speed_ctrl != null and overlay_toggle != null and minimap != null and cmd_panel != null)

	for cat in ["city", "production", "logistics", "defense"]:
		assert_true(toolbar._category_buttons.has(cat))
	assert_false(toolbar._category_buttons.has("energy"))
	assert_true(toolbar._category_buttons["production"].text.contains("ПРОИЗВОДСТВО"))
	assert_not_null(toolbar._demolish_button)
	assert_eq(toolbar._building_buttons.size(), 23)
	for b_data in toolbar._building_buttons.keys():
		assert_not_null(toolbar._building_buttons[b_data].icon)

	assert_false(toolbar.shelf_panel.visible)
	toolbar._category_buttons["defense"].pressed.emit()
	assert_true(toolbar.shelf_panel.visible)
	assert_eq(toolbar._active_category, "defense")
	assert_true(toolbar.shelf_title_label.text.contains("ОБОРОНА"))
	for tab in ["all", "combat", "support", "ammo"]:
		assert_true(toolbar._sub_tab_buttons.has(tab))

	toolbar._sub_tab_buttons["combat"].pressed.emit()
	assert_eq(toolbar._active_sub_tab, "combat")
	for b_data in toolbar._building_buttons.keys():
		var btn: Button = toolbar._building_buttons[b_data]
		if b_data.id in [&"defense_wall", &"armor_deck", &"autocannon_turret", &"heavy_railgun"]:
			assert_true(btn.visible)
		elif b_data.id in [&"shield_generator", &"sensor_tower", &"munitions_factory", &"command_center"]:
			assert_false(btn.visible)

	toolbar._category_buttons["defense"].pressed.emit()
	assert_false(toolbar.shelf_panel.visible)
	toolbar._category_buttons["city"].pressed.emit()
	assert_true(toolbar.shelf_panel.visible)
	toolbar._close_shelf()
	assert_false(toolbar.shelf_panel.visible)

func test_gui_t4_to_t8_topbar_layers_speed_overlays_minimap_and_focus() -> void:
	var layer_ind := main_node.find_child("LayerIndicator", true, false) as LayerIndicator
	var speed_ctrl := main_node.find_child("SpeedControl", true, false) as SpeedControl
	var overlay_toggle := main_node.find_child("OverlayToggle", true, false) as OverlayToggle
	var minimap := main_node.find_child("MinimapPanel", true, false) as MinimapPanel
	var net_overlay := main_node.find_child("NetworkOverlay", true, false) as NetworkOverlay

	assert_true(hud.label_ammo.text.contains("Боеприпасы"))
	assert_true(hud.label_wave.text.contains("ВОЛНА"))
	assert_false(hud._wave_threat_type.is_empty())
	assert_true(hud.label_wave.text.contains(hud._wave_threat_type))
	assert_false(hud.label_wave.text.contains("ВОЛНА 00: 00:00"))

	layer_ind._update_text(0)
	assert_true(layer_ind.label_layer_name.text.contains("ПОВЕРХНОСТЬ"))
	layer_ind._update_text(-1)
	assert_true(layer_ind.label_layer_name.text.contains("ГЕОФРОНТ"))
	assert_false(layer_ind.label_layer_name.text.contains("ШАХТА"))
	layer_ind._update_text(0)

	speed_ctrl.btn_speed2.pressed.emit()
	assert_eq(GameState.game_speed, 2.0)
	speed_ctrl.btn_speed1.pressed.emit()
	assert_eq(GameState.game_speed, 1.0)

	assert_true(overlay_toggle.btn_supply.text.contains("ЛОГИСТИКА"))
	assert_true(overlay_toggle.btn_integrity.text.contains("БРОНЯ"))
	assert_true(overlay_toggle.btn_sensors.text.contains("РАДАР [soon]") and overlay_toggle.btn_sensors.disabled)
	assert_true(overlay_toggle.btn_minerals.text.contains("НЕДРА [soon]") and overlay_toggle.btn_minerals.disabled)

	overlay_toggle.btn_integrity.set_pressed(true)
	assert_true(net_overlay.show_integrity_overlay)
	overlay_toggle.btn_integrity.set_pressed(false)
	assert_false(net_overlay.show_integrity_overlay)

	assert_not_null(minimap.placeholder_viewport)
	assert_eq(_check_focus_none(hud), 0)

func test_gui_t9_and_t10_layer_creation_buttons_and_compromised_highlight() -> void:
	var layer_ind := main_node.find_child("LayerIndicator", true, false) as LayerIndicator
	var before_z_cnt := layer_mgr.get_existing_z_levels().size()
	layer_ind.btn_add_below.pressed.emit()
	assert_eq(layer_mgr.get_existing_z_levels().size(), before_z_cnt)
	assert_true(layer_ind.status_label.visible)

	GameState.set_game_mode(GameState.GameMode.UNLIMITED)
	var prev_top: int = layer_mgr.get_existing_z_levels().max()
	layer_ind.btn_add_above.pressed.emit()
	assert_true(layer_mgr.layers.has(prev_top + 1))
	assert_eq(GameState.current_layer, prev_top + 1)
	assert_true(layer_ind._layer_buttons.has(prev_top + 1))

	var prev_bot: int = layer_mgr.get_existing_z_levels().min()
	layer_ind.btn_add_below.pressed.emit()
	assert_true(layer_mgr.layers.has(prev_bot - 1))
	assert_eq(GameState.current_layer, prev_bot - 1)

	ResourceManager.set_resource("ore", 0)
	ResourceManager.set_resource("materials", 0)
	for b_data in toolbar._building_buttons.keys():
		if b_data.id == &"heavy_railgun":
			assert_false(toolbar._building_buttons[b_data].disabled)
	GameState.set_game_mode(GameState.GameMode.STANDARD)
	for b_data in toolbar._building_buttons.keys():
		if b_data.id == &"heavy_railgun":
			assert_true(toolbar._building_buttons[b_data].disabled)

	assert_almost_eq(layer_ind.anchor_left, 1.0, 0.01)
	assert_almost_eq(layer_ind.anchor_top, 0.5, 0.01)
	layer_mgr.create_layer(1)
	layer_mgr.validate_structural_integrity()
	layer_ind._refresh_compromised_markers()
	assert_true(layer_ind._layer_buttons.has(1))
	assert_true(layer_ind._layer_buttons[1].text.contains("⚠"))

func test_gui_t11_and_t12_command_panel_aegis_priorities_and_focus() -> void:
	assert_almost_eq(cmd_panel.anchor_left, 0.0, 0.01)
	assert_almost_eq(cmd_panel.anchor_bottom, 1.0, 0.01)
	assert_false(cmd_panel.btn_tab_slot3.disabled)
	assert_true(cmd_panel.btn_tab_slot4.disabled)
	assert_null(cmd_panel.find_child("BtnTabResearch", true, false))
	assert_not_null(cmd_panel.btn_tab_slot3.icon)
	assert_not_null(cmd_panel.btn_tab_directives.icon)
	await get_tree().process_frame
	assert_lt(cmd_panel.btn_tab_directives.global_position.x, cmd_panel.btn_tab_slot3.global_position.x)

	ResourceManager.set_resource("ore", 500)
	ResourceManager.set_resource("materials", 500)
	cmd_panel.set_expanded(true)
	assert_true(cmd_panel.is_expanded())
	assert_true(cmd_panel.btn_aegis_protocol.disabled)
	assert_true(cmd_panel.btn_jump_to_research.visible)

	cmd_panel.btn_combat_shift.pressed.emit()
	assert_true(GameState.combat_power_shift_active)
	assert_true(hud.directive_status_badge.visible)

	cmd_panel.btn_jump_to_research.pressed.emit()
	var tech_panel := world.get_node("TechTreeOverlayLayer/TechTreePanel") as TechTreePanel
	assert_true(tech_panel.visible)
	assert_true(tech_panel.get_tech_node(&"aegis_protocol").is_selected)
	var btn_res_aegis := tech_panel.btn_research_selected
	assert_true(btn_res_aegis != null and not btn_res_aegis.disabled)
	btn_res_aegis.pressed.emit()
	assert_eq(GameState.active_research_id, &"aegis_protocol")
	tech_panel.btn_close.pressed.emit()

	for _t in range(8):
		tick_mgr.run_tick()
	assert_true(GameState.aegis_protocol_unlocked)

	assert_false(cmd_panel.btn_aegis_protocol.disabled)
	cmd_panel.btn_aegis_protocol.pressed.emit()
	assert_true(GameState.aegis_protocol_active)

	var initial_order := GameState.get_power_category_order()
	var last_cat: String = initial_order[3]
	var prio_up_btn: Button = cmd_panel.find_child("BtnPrioUp_" + last_cat, true, false)
	assert_not_null(prio_up_btn)
	prio_up_btn.pressed.emit()
	assert_eq(GameState.get_power_category_order()[2], last_cat)
	assert_eq(_check_focus_none(hud), 0)

func test_gui_t13_responsive_viewport_matrix_no_overlaps() -> void:
	var hud_scene := load("res://ui/hud.tscn") as PackedScene

	var sv_hd := SubViewport.new()
	sv_hd.size = Vector2i(1920, 1080)
	sv_hd.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	main_node.add_child(sv_hd)
	var sub_hd_hud := hud_scene.instantiate() as GameHUD
	sv_hd.add_child(sub_hd_hud)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(sub_hd_hud._is_compact_viewport)
	sub_hd_hud.tutorial_panel.set_open(true)
	sub_hd_hud.tutorial_panel.set_step(3)
	await get_tree().process_frame
	_assert_no_ui_overlaps(sub_hd_hud, Vector2(1920, 1080), "1920x1080 Initial")
	sub_hd_hud.build_toolbar._category_buttons["defense"].pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	_assert_no_ui_overlaps(sub_hd_hud, Vector2(1920, 1080), "1920x1080 Shelf Open")
	sub_hd_hud.command_panel.set_expanded(false)
	await get_tree().process_frame
	_assert_no_ui_overlaps(sub_hd_hud, Vector2(1920, 1080), "1920x1080 CommandPanel Collapsed")
	sv_hd.queue_free()

	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 800)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	main_node.add_child(sv)
	var sub_hud := hud_scene.instantiate() as GameHUD
	sv.add_child(sub_hud)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(sub_hud._is_compact_viewport)
	sub_hud.tutorial_panel.set_open(true)
	sub_hud.tutorial_panel.set_step(3)
	await get_tree().process_frame
	_assert_no_ui_overlaps(sub_hud, Vector2(1280, 800), "1280x800 Compact Initial")
	sub_hud.build_toolbar._category_buttons["defense"].pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(sub_hud.command_panel.is_expanded())
	_assert_no_ui_overlaps(sub_hud, Vector2(1280, 800), "1280x800 Shelf Open")
	sub_hud.command_panel.btn_tab_directives.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(sub_hud.build_toolbar.shelf_panel.visible)
	_assert_no_ui_overlaps(sub_hud, Vector2(1280, 800), "1280x800 Directives Expanded")
	sv.queue_free()

	for target_res in [Vector2i(1550, 900), Vector2i(1600, 900), Vector2i(1680, 1050), Vector2i(1920, 900)]:
		var sv_mat := SubViewport.new()
		sv_mat.size = target_res
		sv_mat.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		main_node.add_child(sv_mat)
		var mat_hud := hud_scene.instantiate() as GameHUD
		sv_mat.add_child(mat_hud)
		await get_tree().process_frame
		await get_tree().process_frame
		var vp_v2 := Vector2(target_res.x, target_res.y)
		_assert_no_ui_overlaps(mat_hud, vp_v2, "Matrix %dx%d Initial" % [target_res.x, target_res.y])
		mat_hud.build_toolbar._category_buttons["defense"].pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		_assert_no_ui_overlaps(mat_hud, vp_v2, "Matrix %dx%d Shelf" % [target_res.x, target_res.y])
		mat_hud.command_panel.btn_tab_directives.pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		_assert_no_ui_overlaps(mat_hud, vp_v2, "Matrix %dx%d Command" % [target_res.x, target_res.y])
		sv_mat.queue_free()
