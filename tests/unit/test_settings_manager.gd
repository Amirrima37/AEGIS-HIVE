extends GutTest

const TEST_PATH := "user://settings_manager_gut.cfg"

var _previous_values: Dictionary
var _previous_bindings: Dictionary

func before_each() -> void:
	_previous_values = SettingsManager.values.duplicate()
	_previous_bindings = SettingsManager.bindings.duplicate()
	GameState.reset_for_new_game()

func after_each() -> void:
	SettingsManager.apply_settings(_previous_values, _previous_bindings)
	GameState.world_seed = GameState.DEFAULT_WORLD_SEED
	GameState.reset_for_new_game()
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))

func test_persistent_settings_audio_and_key_reset() -> void:
	SettingsManager.load_settings(TEST_PATH)
	assert_eq(SettingsManager.values, SettingsManager.defaults())
	var events := InputMap.action_get_events("pan_up")
	var values := SettingsManager.defaults()
	values["SFX_volume"] = 25.0
	values["UI_mute"] = true
	values["show_tutorial"] = false
	var key := InputEventKey.new()
	key.physical_keycode = KEY_T
	SettingsManager.apply_settings(values, {&"pan_up": key})
	assert_eq(SettingsManager.save_settings(TEST_PATH), OK)

	SettingsManager.apply_settings(SettingsManager.defaults(), {})
	assert_eq(InputMap.action_get_events("pan_up"), events)
	SettingsManager.load_settings(TEST_PATH)
	assert_false(SettingsManager.values["show_tutorial"])
	assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")), linear_to_db(0.25), 0.01)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("UI")))
	var restored := InputMap.action_get_events("pan_up")
	assert_eq(restored.size(), 2, "Keyboard remapping should preserve gamepad bindings")
	assert_eq((restored[1] as InputEventKey).physical_keycode, KEY_T)

func test_colony_presets_resources_and_restart() -> void:
	var standard := GameState.get_colony_preset(0)
	var hardcore := GameState.get_colony_preset(1)
	var sandbox := GameState.get_colony_preset(2)
	assert_eq(standard["initial_grid_size"], 64)
	assert_eq(standard["countdown_seconds"], 90.0)
	assert_lt(hardcore["countdown_seconds"], standard["countdown_seconds"])
	assert_false(sandbox["auto_waves_enabled"])
	assert_true(sandbox["unlock_all_tech"])
	hardcore["starting_resources"] = {"ore": 123}
	hardcore["available_tech_stage"] = 2
	GameState.apply_new_game_config(hardcore, -74, GameState.GameMode.UNLIMITED)
	assert_eq(GameState.world_seed, -74)
	assert_true(GameState.is_unlimited_mode())
	assert_eq(GameState.available_tech_stage, 2)
	assert_eq(ResourceManager.get_resource("energy"), 50)
	assert_eq(ResourceManager.get_resource("ore"), 123)
	ResourceManager.set_resource("ore", 0)
	GameState.reset_for_new_game(true)
	assert_eq(ResourceManager.get_resource("ore"), 123)
	assert_eq(GameState.world_seed, -74)
	assert_true(GameState.is_unlimited_mode())
	GameState.reset_for_new_game()
	assert_eq(GameState.available_tech_stage, 5)
	assert_eq(ResourceManager.get_all(), ResourceManager.STARTING_RESOURCES)
	assert_false(GameState.is_unlimited_mode())

func test_terrain_modifiers_and_legacy_signature() -> void:
	var legacy := TerrainGenerator.generate_layer_cells(0, 64, 1337)
	var baseline := TerrainGenerator.generate_layer_cells(0, 64, 1337, 1.0, 1.0)
	assert_eq(legacy, baseline)
	var standard_deposits := TerrainGenerator.get_ore_tiles_on_layer(0).size()
	var denser_canyons := TerrainGenerator.generate_layer_cells(0, 64, 1337, 1.5, 1.0)
	assert_lt(denser_canyons.size(), baseline.size())
	assert_true(denser_canyons.has(Vector2i.ZERO), "Starting plateau remains accessible")
	TerrainGenerator.generate_layer_cells(0, 64, 1337, 1.0, 1.5)
	assert_gt(TerrainGenerator.get_ore_tiles_on_layer(0).size(), standard_deposits)
