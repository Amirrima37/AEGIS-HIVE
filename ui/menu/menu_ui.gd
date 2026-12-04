extends RefCounted

const T = preload("res://ui/brutalist_theme.gd")

static func label(parent: Node, caption: String, font_size: int = 24, color: Color = T.TEXT_BRIGHT) -> Label:
	var node := Label.new()
	node.text = caption
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(node)
	return node

static func button(parent: Node, caption: String, action: Callable = Callable(), primary := false) -> Button:
	var node := Button.new()
	node.text = caption
	style_button(node)
	if primary:
		node.add_theme_stylebox_override("normal", T.create_active_button_style())
	if action.is_valid():
		node.pressed.connect(action)
	parent.add_child(node)
	return node

static func style_button(node: Button) -> void:
	T.apply_button_styles(node)
	node.focus_mode = Control.FOCUS_ALL
	node.custom_minimum_size.y = 46
	node.add_theme_font_size_override("font_size", 23)

static func column(parent: Node, gap := 14) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", gap)
	parent.add_child(node)
	return node

static func row(parent: Node, gap := 12) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", gap)
	parent.add_child(node)
	return node

static func card(parent: Control, width: float, color: Color = T.BORDER_DARK) -> PanelContainer:
	var center := CenterContainer.new()
	parent.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.add_theme_stylebox_override("panel", T.create_panel_style(T.BG_PANEL_ALT, color, 3, 26))
	center.add_child(panel)
	return panel

static func scrim(parent: Control, alpha := 0.8) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, alpha)
	parent.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

static func scrolling_column(parent: Node, max_height := 640) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	parent.add_child(scroll)
	scroll.custom_minimum_size.y = minf(max_height, parent.get_viewport().get_visible_rect().size.y * 0.58)
	var content := column(scroll)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return content

static func field(parent: Node, caption: String, widget: Control, width := 300.0) -> void:
	var line := row(parent)
	var title := label(line, caption)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	widget.custom_minimum_size.x = width
	line.add_child(widget)

static func choices(items: Array, selected: int) -> OptionButton:
	var node := OptionButton.new()
	style_button(node)
	for item in items:
		node.add_item(str(item))
	node.select(selected)
	return node

static func toggle(parent: Node, caption: String, enabled: bool) -> CheckButton:
	var node := CheckButton.new()
	node.text = caption
	node.button_pressed = enabled
	node.add_theme_font_size_override("font_size", 23)
	node.custom_minimum_size.y = 40
	parent.add_child(node)
	return node

static func number(value: float, low: float, high: float, step: float, suffix := "") -> SpinBox:
	var node := SpinBox.new()
	node.min_value = low
	node.max_value = high
	node.step = step
	node.value = value
	node.suffix = suffix
	node.custom_minimum_size.y = 42
	node.get_line_edit().add_theme_font_size_override("font_size", 23)
	return node

static func is_escape(event: InputEvent) -> bool:
	return event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE)

static func is_cancel(event: InputEvent) -> bool:
	return is_escape(event) or event.is_action_pressed("cancel_build", false, true)

static func fade_in(node: Control) -> void:
	node.modulate.a = 0.0
	node.create_tween().tween_property(node, "modulate:a", 1.0, 0.2).set_trans(Tween.TRANS_CUBIC)

static func close_modal(node: Control) -> void:
	node.hide()
	node.queue_free()
