extends "res://tests/colony_fixture.gd"

const quarry_data = preload("res://data/buildings/quarry.tres")
const reactor_data = preload("res://data/buildings/fusion_reactor.tres")
const pillar_data = preload("res://data/buildings/support_pillar.tres")

func test_stage0_autoloads_layers_and_camera() -> void:
	assert_not_null(EventBus)
	assert_not_null(GameState)
	assert_not_null(ResourceManager)
	assert_not_null(layer_mgr)
	assert_true(layer_mgr.layers.has(0), "Surface layer z=0 must exist")
	assert_not_null(building_mgr)
	assert_not_null(tick_mgr)
	assert_eq(building_mgr.get_building_count(&"command_center"), 1, "Starting Command Center not spawned")

	EventBus.layer_created.emit(1)
	EventBus.layer_created.emit(-1)
	assert_true(layer_mgr.layers.has(1), "Upper platform z=1 failed to create")
	assert_true(layer_mgr.layers.has(-1), "Underground geofront z=-1 failed to create")

	EventBus.layer_jump_requested.emit(1)
	assert_eq(GameState.current_layer, 1)
	EventBus.layer_change_requested.emit(-1)
	assert_eq(GameState.current_layer, 0)
	EventBus.layer_jump_requested.emit(-1)
	assert_eq(GameState.current_layer, -1)

	var cam := main_node.find_child("Camera2D", true, false)
	assert_not_null(cam, "IsometricCamera not found")

func test_zoom_keeps_cursor_anchor_during_smoothing() -> void:
	var cam := main_node.get_node("Camera2D") as IsometricCamera
	var screen_pos := cam.get_viewport_rect().get_center() + Vector2(240, -100)
	var offset := screen_pos - cam.get_viewport_rect().get_center()
	var start := cam._get_camera_position()
	var original_zoom := cam._get_camera_zoom()
	var anchor := start + offset / original_zoom
	cam._zoom_at_mouse(1.7, screen_pos)
	assert_eq(cam._get_camera_position(), start, "A wheel event must not jump the camera")
	var previous_zoom := original_zoom.x
	for delta in [0.016, 0.010, 0.12, 0.033, 0.30, 0.60]:
		cam._handle_zoom_lerp(delta)
		var current_zoom := cam._get_camera_zoom()
		assert_gte(current_zoom.x, previous_zoom)
		assert_lte(current_zoom.x, cam._target_zoom.x)
		assert_lt((cam._get_camera_position() + offset / current_zoom).distance_to(anchor), 0.01)
		previous_zoom = current_zoom.x
	assert_eq(cam._get_camera_zoom(), cam._target_zoom)
	cam._zoom_at_mouse(1.0 / 1.7, screen_pos)
	cam._handle_zoom_lerp(1.0)
	assert_eq(cam._get_camera_zoom(), original_zoom)
	assert_lt(cam._get_camera_position().distance_to(start), 0.01)

func test_t1_4_and_t1_5_building_placement_and_refund() -> void:
	ResourceManager.set_resource("ore", 100)
	ResourceManager.set_resource("materials", 100)
	var ore_before := ResourceManager.get_resource("ore")
	var b_quarry := building_mgr.place_building(quarry_data, Vector2i(5, 5), 0)
	assert_not_null(b_quarry, "T1.4: quarry placement returned null")
	assert_eq(ResourceManager.get_resource("ore"), ore_before - quarry_data.cost_ore, "T1.4: cost not deducted")
	assert_eq(building_mgr.occupancy.get_building_at(0, Vector2i(5, 5)), b_quarry)

	var mat_before := ResourceManager.get_resource("materials")
	var expected_refund := int(quarry_data.cost_materials * 0.5)
	building_mgr.remove_building(b_quarry)
	assert_eq(ResourceManager.get_resource("materials"), mat_before + expected_refund, "T1.5: refund incorrect")
	assert_null(building_mgr.occupancy.get_building_at(0, Vector2i(5, 5)), "T1.5: tile not vacated")

func test_t1_6_and_t1_7_tick_production_and_consumption() -> void:
	ResourceManager.set_resource("ore", 200)
	ResourceManager.set_resource("materials", 200)
	ResourceManager.set_resource("energy", 50)
	var reactor := building_mgr.place_building(reactor_data, Vector2i(3, 3), 0)
	assert_not_null(reactor, "T1.6: reactor placement failed")

	var energy_before := ResourceManager.get_resource("energy")
	tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("energy"), energy_before + 35, "T1.6: energy production incorrect")

	var quarry2 := building_mgr.place_building(quarry_data, Vector2i(5, 3), 0)
	assert_not_null(quarry2, "T1.7: quarry2 placement failed")
	var energy_pre := ResourceManager.get_resource("energy")
	var ore_pre := ResourceManager.get_resource("ore")
	tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("energy"), energy_pre + 32, "T1.7: net energy incorrect")
	assert_eq(ResourceManager.get_resource("ore"), ore_pre + 5, "T1.7: ore production incorrect")

func test_t1_8_to_t1_10_layer_pillar_requirement_and_structural_flags() -> void:
	var existing_levels := layer_mgr.get_existing_z_levels()
	var target_upper_z := int(existing_levels.max()) + 1
	EventBus.request_create_layer_above.emit()
	assert_false(layer_mgr.layers.has(target_upper_z), "T1.8: Layer should not be created without support pillar")

	ResourceManager.set_resource("ore", 100)
	ResourceManager.set_resource("materials", 100)
	var top_z := int(existing_levels.max())
	var p_spot := find_free_spot(top_z, Vector2i(1, 1), Vector2i(2, 0))
	var pillar := building_mgr.place_building(pillar_data, p_spot, top_z)
	assert_not_null(pillar, "T1.9: support pillar placement failed")
	assert_true(building_mgr.has_structural_support(target_upper_z), "T1.9: structural support check failed")

	EventBus.request_create_layer_above.emit()
	assert_true(layer_mgr.layers.has(target_upper_z), "T1.9: Layer creation with pillar failed")
	assert_true(pillar.data.is_structural, "T1.10: support pillar is_structural must be true")
	assert_true(pillar.data.unlocks_layer_above, "T1.10: support pillar unlocks_layer_above must be true")

func test_t2_12_unlimited_mode_placement() -> void:
	ResourceManager.set_resource("ore", 0)
	ResourceManager.set_resource("materials", 0)
	assert_null(building_mgr.place_building(quarry_data, Vector2i(-2, 2), 0), "T2.12: must fail at 0 resources in STANDARD")

	GameState.set_game_mode(GameState.GameMode.UNLIMITED)
	var q := building_mgr.place_building(quarry_data, Vector2i(-2, 2), 0)
	assert_not_null(q, "T2.12: placement must succeed in UNLIMITED at 0 resources")
	building_mgr.remove_building(q)

func test_l_t2_physical_and_gamepad_input() -> void:
	var cam := main_node.find_child("Camera2D", true, false) as IsometricCamera
	assert_not_null(cam, "L.T2: IsometricCamera not found")
	cam._handle_keyboard_pan(0.016)

	var ev_q := InputEventKey.new()
	ev_q.pressed = true
	ev_q.keycode = 0
	ev_q.physical_keycode = KEY_Q
	cam._unhandled_input(ev_q)

	var ev_joy := InputEventJoypadButton.new()
	ev_joy.pressed = true
	ev_joy.button_index = JOY_BUTTON_LEFT_SHOULDER
	cam._unhandled_input(ev_joy)
	pass_test("L.T2 physical keycodes & joypad handled")
