extends Node

func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func():
		printerr("Test runner timed out")
		get_tree().quit(1)
	)
	var config := preload("res://addons/gut/gut_config.gd").new()
	config.options.dirs = _resolve_dirs()
	config.options.include_subdirs = true
	config.options.compact_mode = true
	config.options.should_exit = true
	config.options.failure_error_types = ["engine", "gut", "push_error"]
	var runner = preload("res://addons/gut/gui/GutRunner.tscn").instantiate()
	runner.set_gut_config(config)
	add_child(runner)
	runner.call_deferred("run_tests", false)

func _resolve_dirs() -> Array:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg == "--tier=unit":
			return ["res://tests/unit"]
		if arg == "--tier=systems":
			return ["res://tests/systems"]
		if arg == "--tier=e2e":
			return ["res://tests/e2e"]
		if arg == "--tier=fast":
			return ["res://tests/unit", "res://tests/systems"]
	return ["res://tests/unit", "res://tests/systems", "res://tests/e2e"]
