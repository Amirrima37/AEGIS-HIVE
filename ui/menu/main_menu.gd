extends Control

const UI = preload("res://ui/menu/menu_ui.gd")
const NEW_COLONY = preload("res://ui/menu/new_colony_panel.tscn")
const SETTINGS = preload("res://ui/menu/settings_panel.tscn")
const ABOUT = preload("res://ui/menu/about_dialog.tscn")
const CONFIRM = preload("res://ui/menu/confirm_dialog.tscn")
const ICON = preload("res://assets/icon/aegis-hive.png")
const BACKDROP = preload("res://ui/menu/main_menu_bg.gdshader")
const BACKDROP_DIRECTORY := "res://Story/pics/scenes/"
const PARALLAX_RANGE := Vector2(0.028, 0.022)
const PARALLAX_SPEED := 7.0

var modal: Control
var navigation: PanelContainer
var _restore_focus: Control
var _backdrop_image: TextureRect
var _parallax_offset := Vector2.ZERO

func _ready() -> void:
	_build_backdrop()

	var frame := MarginContainer.new()
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right"]:
		frame.add_theme_constant_override("margin_" + edge, 80)
	for edge in ["top", "bottom"]:
		frame.add_theme_constant_override("margin_" + edge, 60)

	var layout := UI.row(frame, 32)
	navigation = PanelContainer.new()
	navigation.custom_minimum_size.x = 530
	navigation.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var metal := UI.T.create_panel_style(UI.T.BG_PANEL_ALT, UI.T.BORDER_DARK, 2, 36)
	metal.border_width_left = 4
	metal.border_color = UI.T.BORDER_AMBER.darkened(0.35)
	navigation.add_theme_stylebox_override("panel", metal)
	layout.add_child(navigation)
	var nav := UI.column(navigation, 16)
	var heading := UI.row(nav, 20)
	var insignia := TextureRect.new()
	insignia.texture = ICON
	insignia.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	insignia.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	insignia.custom_minimum_size = Vector2(74, 74)
	heading.add_child(insignia)
	var nameplate := UI.column(heading, 1)
	nameplate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.label(nameplate, "PROJECT: AEGIS-HIVE", 31)
	UI.label(nameplate, "Терминал высадки  /  Сборка %s" % ProjectSettings.get_setting("application/config/version"), 19, UI.T.TEXT_MUTED)
	var divider := HSeparator.new()
	nav.add_child(divider)
	var new_button := UI.button(nav, "Новая колония", open_panel.bind(NEW_COLONY), true)
	UI.button(nav, "Настройки", open_panel.bind(SETTINGS))
	UI.button(nav, "О проекте", open_panel.bind(ABOUT))
	if not OS.has_feature("web"):
		UI.button(nav, "Выход", _confirm_exit)
	for child in nav.get_children():
		if child is Button:
			child.alignment = HORIZONTAL_ALIGNMENT_LEFT
			child.custom_minimum_size.y = 60

	var telemetry := UI.column(layout, 5)
	telemetry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	telemetry.alignment = BoxContainer.ALIGNMENT_END
	var signal_title := UI.label(telemetry, "○   БЕЛОЕ СЕРДЦЕ", 23, UI.T.ACCENT_CYAN)
	var signal_status := UI.label(telemetry, "Сигнал маяка высадки принят", 19, UI.T.TEXT_MUTED)
	for line in [signal_title, signal_status]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.92))
		line.add_theme_constant_override("outline_size", 5)
	new_button.grab_focus()

func _build_backdrop() -> void:
	set_process(false)
	var background := ColorRect.new()
	background.name = "Background"
	background.color = UI.T.BG_PANEL_ALT
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.clip_contents = true
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if DisplayServer.get_name() == "headless":
		return

	var paths: Array[String] = []
	for file in ResourceLoader.list_directory(BACKDROP_DIRECTORY):
		if file.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp", "svg", "bmp", "tga"]:
			paths.append(BACKDROP_DIRECTORY + file)
	paths.shuffle()
	var texture: Texture2D
	for path in paths:
		texture = load(path) as Texture2D
		if texture:
			break
	if not texture:
		var material := ShaderMaterial.new()
		material.shader = BACKDROP
		background.material = material
		return

	_backdrop_image = TextureRect.new()
	_backdrop_image.name = "ParallaxImage"
	_backdrop_image.texture = texture
	_backdrop_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(_backdrop_image)
	background.resized.connect(_layout_backdrop)
	_layout_backdrop()

	var grade := Gradient.new()
	grade.offsets = PackedFloat32Array([0.0, 0.36, 0.75, 1.0])
	grade.colors = PackedColorArray([
		Color(0.02, 0.03, 0.05, 0.64), Color(0.02, 0.03, 0.05, 0.40),
		Color(0.02, 0.03, 0.05, 0.15), Color(0.02, 0.03, 0.05, 0.26),
	])
	var grade_texture := GradientTexture2D.new()
	grade_texture.gradient = grade
	grade_texture.height = 1
	var shade := TextureRect.new()
	shade.texture = grade_texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)

func _layout_backdrop() -> void:
	# Reserve enough image beyond every edge for the entire cursor range.
	var margin := size * PARALLAX_RANGE
	_backdrop_image.size = size + 2.0 * margin
	_backdrop_image.position = -margin - margin * _parallax_offset

func _process(delta: float) -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var cursor := get_local_mouse_position()
	var target := Vector2.ZERO
	if Rect2(Vector2.ZERO, size).has_point(cursor):
		target = cursor / size * 2.0 - Vector2.ONE
	_parallax_offset = _parallax_offset.lerp(target, 1.0 - exp(-PARALLAX_SPEED * delta))
	var margin := size * PARALLAX_RANGE
	_backdrop_image.position = -margin - margin * _parallax_offset

func open_panel(scene: PackedScene) -> void:
	if is_instance_valid(modal):
		return
	_restore_focus = get_viewport().gui_get_focus_owner()
	navigation.hide()
	modal = scene.instantiate()
	modal.tree_exited.connect(_on_modal_closed)
	add_child(modal)

func _confirm_exit() -> void:
	open_panel(CONFIRM)
	modal.configure("Завершить работу терминала?", "Выход", func(): get_tree().quit())

func _on_modal_closed() -> void:
	modal = null
	navigation.show()
	if is_instance_valid(_restore_focus) and _restore_focus.is_inside_tree():
		_restore_focus.grab_focus()

func _input(event: InputEvent) -> void:
	if is_instance_valid(modal) and modal.handle_back(event):
		get_viewport().set_input_as_handled()
