extends Control

const UI = preload("res://ui/menu/menu_ui.gd")
const CONFIRM = preload("res://ui/menu/confirm_dialog.tscn")

var _draft: Dictionary
var _bindings: Dictionary
var _tabs: TabContainer
var _body: VBoxContainer
var _status: Label
var _confirm: Control
var _capture: StringName = &""
var _key_buttons: Dictionary[StringName, Button] = {}

func _ready() -> void:
	_draft = SettingsManager.values.duplicate()
	_bindings = SettingsManager.bindings.duplicate()
	UI.scrim(self)
	_body = UI.column(UI.card(self, 850, UI.T.BORDER_HIGHLIGHT), 10)
	UI.label(_body, "Настройки", 40)
	_tabs = TabContainer.new()
	_tabs.add_theme_font_size_override("font_size", 23)
	_body.add_child(_tabs)
	_build_tabs()

	_status = UI.label(_body, "", 18, UI.T.TEXT_MUTED)
	var buttons := UI.row(_body)
	var back := UI.button(buttons, "Закрыть", UI.close_modal.bind(self))
	UI.button(buttons, "Сбросить по умолчанию", _confirm_defaults)
	var apply := UI.button(buttons, "Применить", _apply, true)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.grab_focus()
	UI.fade_in(self)

func _build_tabs() -> void:
	var current := maxi(0, _tabs.current_tab)
	for child in _tabs.get_children():
		_tabs.remove_child(child)
		child.queue_free()
	_key_buttons.clear()

	var video := _new_tab("Видео")
	var window_mode := _option(video, "Режим окна", "window_mode", ["Оконный", "Без рамок", "На весь экран"])
	var resolutions := []
	for resolution in SettingsManager.RESOLUTIONS:
		resolutions.append("%d × %d" % [resolution.x, resolution.y])
	var resolution_list := _option(video, "Разрешение", "resolution", resolutions)
	var web := OS.has_feature("web")
	window_mode.disabled = web
	resolution_list.disabled = web or window_mode.selected == 2
	window_mode.item_selected.connect(func(index: int): resolution_list.disabled = index == 2)
	_option(video, "Вертикальная синхронизация", "vsync", ["Выкл", "Вкл", "Адаптивная"])
	_slider(video, "Масштаб интерфейса", "ui_scale", 0.85, 1.25, 0.05, "×")

	var audio := _new_tab("Аудио")
	var names := ["Общая громкость", "Музыка", "Звуковые эффекты", "Интерфейс"]
	for index in SettingsManager.BUSES.size():
		var bus: String = SettingsManager.BUSES[index]
		var channel := UI.column(audio, 4)
		_slider(channel, names[index], bus + "_volume", 0, 100, 1, "%")
		_toggle(channel, "Без звука", bus + "_mute")

	var controls := _new_tab("Управление")
	_slider(controls, "Скорость панорамирования", "pan_multiplier", 0.5, 2.0, 0.05, "×")
	_slider(controls, "Шаг зума", "zoom_multiplier", 0.5, 2.0, 0.05, "×")
	_toggle(controls, "Тряска камеры", "camera_shake")
	UI.label(controls, "Клавиши", 25, UI.T.TEXT_AMBER)
	for action: StringName in SettingsManager.ACTIONS:
		var key := Button.new()
		UI.style_button(key)
		key.text = SettingsManager.key_label(action, _bindings)
		key.pressed.connect(_begin_capture.bind(action))
		_key_buttons[action] = key
		UI.field(controls, SettingsManager.ACTIONS[action], key)
	UI.button(controls, "Сбросить управление", _reset_controls)

	var gameplay := _new_tab("Геймплей")
	_toggle(gameplay, "Показывать обучение при старте новой колонии", "show_tutorial")
	_toggle(gameplay, "Авто-пауза при сворачивании / потере фокуса", "auto_pause")
	_tabs.current_tab = current

func _new_tab(title: String) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.name = title
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 14)
	_tabs.add_child(margin)
	return UI.scrolling_column(margin, 500)

func _option(parent: Node, caption: String, key: String, choices: Array) -> OptionButton:
	var widget := UI.choices(choices, _draft[key])
	widget.item_selected.connect(func(index: int): _draft[key] = index)
	UI.field(parent, caption, widget)
	return widget

func _toggle(parent: Node, caption: String, key: String) -> void:
	var widget := UI.toggle(parent, caption, _draft[key])
	widget.toggled.connect(func(enabled: bool): _draft[key] = enabled)

func _slider(parent: Node, caption: String, key: String, low: float, high: float, step: float, suffix: String) -> void:
	var control := HBoxContainer.new()
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = _draft[key]
	slider.add_theme_stylebox_override("slider", UI.T.create_panel_style(UI.T.BG_BTN_NORMAL, UI.T.BORDER_HIGHLIGHT, 2, 2))
	slider.add_theme_stylebox_override("grabber_area", UI.T.create_panel_style(UI.T.ACCENT_CYAN.darkened(0.45), UI.T.ACCENT_CYAN.darkened(0.45), 2, 2))
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.y = 36
	control.add_child(slider)
	var format_value := func(value: float) -> String:
		return ("%d" % int(value) if step == 1.0 else "%.2f" % value) + suffix
	var reading := UI.label(control, format_value.call(slider.value), 22, UI.T.ACCENT_CYAN)
	reading.custom_minimum_size.x = 76
	reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(value: float):
		_draft[key] = value
		reading.text = format_value.call(value)
	)
	UI.field(parent, caption, control)

func _begin_capture(action: StringName) -> void:
	_end_capture()
	_capture = action
	_key_buttons[action].text = "Нажмите клавишу…"
	_status.text = "Esc отменяет переназначение"

func _end_capture() -> void:
	if _capture != &"":
		_key_buttons[_capture].text = SettingsManager.key_label(_capture, _bindings)
		_capture = &""
		_status.text = ""

func handle_back(event: InputEvent, use_game_binding := false) -> bool:
	if is_instance_valid(_confirm):
		return _confirm.handle_back(event, use_game_binding)
	if _capture != &"" and event is InputEventKey and event.pressed:
		if UI.is_escape(event):
			_end_capture()
		elif not event.echo and event.physical_keycode not in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META] and event.keycode not in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
			var key := InputEventKey.new()
			key.physical_keycode = event.physical_keycode
			if key.physical_keycode == 0:
				key.keycode = event.keycode
			key.shift_pressed = event.shift_pressed
			key.ctrl_pressed = event.ctrl_pressed
			key.alt_pressed = event.alt_pressed
			key.meta_pressed = event.meta_pressed
			_bindings[_capture] = key
			_end_capture()
		return true
	if UI.is_escape(event) or (use_game_binding and UI.is_cancel(event)):
		UI.close_modal(self)
		return true
	return false

func _reset_controls() -> void:
	_end_capture()
	_bindings.clear()
	var defaults := SettingsManager.defaults()
	for key in ["pan_multiplier", "zoom_multiplier", "camera_shake"]:
		_draft[key] = defaults[key]
	_build_tabs()

func _confirm_defaults() -> void:
	_end_capture()
	var restore_focus := get_viewport().gui_get_focus_owner()
	_body.hide()
	_confirm = CONFIRM.instantiate()
	_confirm.tree_exited.connect(func():
		_body.show()
		if is_instance_valid(restore_focus) and restore_focus.is_inside_tree():
			restore_focus.grab_focus()
	)
	add_child(_confirm)
	_confirm.configure("Сбросить все настройки и клавиши?", "Сбросить", _reset_defaults)

func _reset_defaults() -> void:
	_draft = SettingsManager.defaults()
	_bindings.clear()
	_build_tabs()
	_apply()

func _apply() -> void:
	_end_capture()
	var result := SettingsManager.save_draft(SettingsManager.SETTINGS_PATH, _draft, _bindings)
	if result == OK:
		SettingsManager.apply_settings(_draft, _bindings)
		_status.text = "Настройки сохранены"
	else:
		_status.text = "Не удалось сохранить настройки (код %d)" % result
