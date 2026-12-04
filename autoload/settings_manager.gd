extends Node

signal settings_applied

const SETTINGS_PATH := "user://settings.cfg"
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const BUSES := ["Master", "Music", "SFX", "UI"]
const ACTIONS := {
	&"pan_up": "Камера вверх", &"pan_down": "Камера вниз",
	&"pan_left": "Камера влево", &"pan_right": "Камера вправо",
	&"layer_up": "Ярус выше", &"layer_down": "Ярус ниже",
	&"create_layer_above": "Создать ярус сверху", &"create_layer_below": "Создать ярус снизу",
	&"cancel_build": "Отменить строительство", &"rotate_build": "Повернуть постройку",
	&"toggle_unlimited": "Переключить безлимит", &"toggle_tutorial": "Открыть инструктаж",
}
const DEFAULTS := {
	"window_mode": 0, "resolution": 3, "vsync": 1, "ui_scale": 1.0,
	"pan_multiplier": 1.0, "zoom_multiplier": 1.0, "camera_shake": true,
	"show_tutorial": true, "auto_pause": true,
}

var values: Dictionary = {}
var bindings: Dictionary = {}
var _default_events: Dictionary = {}

func _ready() -> void:
	for action in ACTIONS:
		_default_events[action] = InputMap.action_get_events(action)
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	load_settings()

func defaults() -> Dictionary:
	var result := DEFAULTS.duplicate()
	for bus in BUSES:
		result[bus + "_volume"] = 100.0
		result[bus + "_mute"] = false
	return result

func load_settings(path: String = SETTINGS_PATH) -> void:
	var config := ConfigFile.new()
	var loaded := defaults()
	var keys := {}
	if config.load(path) == OK:
		for key in loaded:
			var value: Variant = config.get_value("settings", key, loaded[key])
			if typeof(value) == typeof(loaded[key]):
				loaded[key] = value
		for action in ACTIONS:
			if config.has_section_key("keys", action):
				var key: Variant = config.get_value("keys", action)
				if key is InputEventKey:
					keys[action] = key
	apply_settings(loaded, keys)

func save_settings(path: String = SETTINGS_PATH) -> Error:
	return save_draft(path, values, bindings)

func save_draft(path: String, data: Dictionary, keys: Dictionary) -> Error:
	var config := ConfigFile.new()
	for key in data:
		config.set_value("settings", key, data[key])
	for action in keys:
		config.set_value("keys", action, keys[action])
	return config.save(path)

func apply_settings(next_values: Dictionary, next_bindings: Dictionary) -> void:
	var previous := values
	values = defaults()
	for key in values:
		if next_values.has(key) and typeof(next_values[key]) == typeof(values[key]):
			values[key] = next_values[key]
	values["window_mode"] = clampi(values["window_mode"], 0, 2)
	values["resolution"] = clampi(values["resolution"], 0, RESOLUTIONS.size() - 1)
	values["vsync"] = clampi(values["vsync"], 0, 2)
	values["ui_scale"] = clampf(values["ui_scale"], 0.85, 1.25)
	values["pan_multiplier"] = clampf(values["pan_multiplier"], 0.5, 2.0)
	values["zoom_multiplier"] = clampf(values["zoom_multiplier"], 0.5, 2.0)
	for bus in BUSES:
		var volume_key: String = bus + "_volume"
		values[volume_key] = clampf(values[volume_key], 0.0, 100.0)
		var index := AudioServer.get_bus_index(bus)
		AudioServer.set_bus_volume_linear(index, values[volume_key] / 100.0)
		AudioServer.set_bus_mute(index, values[bus + "_mute"] or values[volume_key] == 0.0)
	apply_bindings(next_bindings)
	get_tree().root.content_scale_factor = values["ui_scale"]
	_apply_video(previous)
	settings_applied.emit()

func _apply_video(previous: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if previous.get("vsync") != values["vsync"]:
		DisplayServer.window_set_vsync_mode(values["vsync"])
	if OS.has_feature("web"):
		return
	var window := get_tree().root
	var mode: int = values["window_mode"]
	if previous.get("window_mode") != mode:
		window.mode = Window.MODE_FULLSCREEN if mode == 2 else Window.MODE_WINDOWED
		window.borderless = mode == 1
	if mode != 2 and (previous.get("window_mode") != mode or previous.get("resolution") != values["resolution"]):
		window.size = RESOLUTIONS[values["resolution"]]
		window.move_to_center()

func apply_bindings(overrides: Dictionary) -> void:
	bindings = {}
	for action in ACTIONS:
		InputMap.action_erase_events(action)
		var replacement: Variant = overrides.get(action)
		if replacement is InputEventKey:
			bindings[action] = replacement
		for event in _default_events[action]:
			if not (replacement is InputEventKey and event is InputEventKey):
				InputMap.action_add_event(action, event)
		if replacement is InputEventKey:
			InputMap.action_add_event(action, replacement)

func key_label(action: StringName, overrides: Variant = null) -> String:
	var keys: Dictionary = bindings if overrides == null else overrides
	var custom: InputEventKey = keys.get(action)
	if custom:
		return _event_label(custom)
	var labels := PackedStringArray()
	for event in _default_events[action]:
		if event is InputEventKey:
			var caption := _event_label(event)
			if not labels.has(caption):
				labels.append(caption)
	return " / ".join(labels)

func _event_label(event: InputEventKey) -> String:
	var title := event.as_text_keycode() if event.keycode else event.as_text_physical_keycode()
	return title.replace("Escape", "Esc").replace("Up", "↑").replace("Down", "↓").replace("Left", "←").replace("Right", "→")

func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT and what != NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		return
	if not is_inside_tree() or get_tree().paused or not values.get("auto_pause", false):
		return
	var scene := get_tree().current_scene
	if scene and scene.scene_file_path == "res://scenes/main.tscn" and not GameState.colony_collapsed:
		scene.get_node("HUD").open_pause_menu()
