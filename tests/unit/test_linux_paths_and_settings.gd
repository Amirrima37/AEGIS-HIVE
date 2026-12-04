extends GutTest

func test_l_t1_case_sensitive_paths() -> void:
	var critical_paths := [
		"res://scenes/main.tscn",
		"res://autoload/event_bus.gd",
		"res://autoload/game_state.gd",
		"res://autoload/resource_manager.gd",
		"res://ui/hud.tscn",
		"res://ui/brutalist_theme.gd",
		"res://data/buildings/command_center.tres",
		"res://data/buildings/defense_wall.tres",
		"res://data/buildings/heavy_railgun.tres",
		"res://assets/sprites/buildings/command_center.png",
		"res://assets/sprites/buildings/defense_wall.png"
	]
	for path in critical_paths:
		assert_true(FileAccess.file_exists(path), "L.T1 FAIL: Critical resource not found at %s" % path)
		assert_not_null(load(path), "L.T1 FAIL: Resource failed to load: %s" % path)

func test_l_t3_user_directory_xdg_io() -> void:
	var test_file_path := "user://linux_compatibility_check.tmp"
	var test_content := "AegisHive-Linux-Compatibility-Token-2026"

	var fa_write := FileAccess.open(test_file_path, FileAccess.WRITE)
	assert_not_null(fa_write, "L.T3 FAIL: Cannot open user:// for writing: %s" % error_string(FileAccess.get_open_error()))
	fa_write.store_string(test_content)
	fa_write.close()

	assert_true(FileAccess.file_exists(test_file_path), "L.T3 FAIL: Test file was not created in user://")
	var fa_read := FileAccess.open(test_file_path, FileAccess.READ)
	assert_not_null(fa_read, "L.T3 FAIL: Cannot open user:// for reading")
	var read_back := fa_read.get_as_text()
	fa_read.close()
	assert_eq(read_back, test_content, "L.T3 FAIL: Content mismatch in user:// test file")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_file_path))

func test_l_t4_steam_deck_viewport_aspect() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "canvas_items")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/aspect"), "expand")
