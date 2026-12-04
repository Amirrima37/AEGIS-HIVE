extends Control

signal advance_requested
signal choice_requested(index: int)

const ThemeStyle = preload("res://ui/brutalist_theme.gd")
const StoryLine = preload("res://scripts/story/story_line.gd")
const StoryChoice = preload("res://scripts/story/story_choice.gd")
const CHARACTERS_PER_SECOND := 44.0

@onready var _panel: PanelContainer = %DialoguePanel
@onready var _portrait_frame: PanelContainer = %PortraitFrame
@onready var _portrait: TextureRect = %Portrait
@onready var _role: Label = %SpeakerRole
@onready var _speaker: Label = %SpeakerName
@onready var _text: RichTextLabel = %LineText
@onready var _choices: VBoxContainer = %Choices
@onready var _advance_button: Button = %Advance

var _focus_buttons: Array[Button] = []
var _characters_shown := 0.0
var _character_count := 0

func _ready() -> void:
	set_process(false)
	var panel_style := ThemeStyle.create_panel_style(
		Color("#111720"), ThemeStyle.BORDER_HIGHLIGHT, 2, 14)
	panel_style.border_width_top = 2
	panel_style.border_color = ThemeStyle.BORDER_AMBER
	_panel.add_theme_stylebox_override("panel", panel_style)
	_portrait_frame.add_theme_stylebox_override("panel", ThemeStyle.create_panel_style(
		ThemeStyle.BG_PANEL_ALT, ThemeStyle.BORDER_HIGHLIGHT, 1, 2))
	_style_button(_advance_button)
	_advance_button.pressed.connect(_on_advance_pressed)
	resized.connect(_resize_portrait)
	_resize_portrait()

func present_line(line: StoryLine, choices: Array[StoryChoice]) -> void:
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	_focus_buttons.clear()
	for index in choices.size():
		var button := Button.new()
		button.name = "Choice%d" % (index + 1)
		button.text = choices[index].text
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_button(button)
		button.pressed.connect(_on_choice_pressed.bind(index))
		_choices.add_child(button)
		_focus_buttons.append(button)
	for index in _focus_buttons.size():
		var button := _focus_buttons[index]
		var previous := _focus_buttons[posmod(index - 1, _focus_buttons.size())]
		var next := _focus_buttons[(index + 1) % _focus_buttons.size()]
		button.focus_neighbor_top = button.get_path_to(previous)
		button.focus_neighbor_bottom = button.get_path_to(next)
		button.focus_previous = button.focus_neighbor_top
		button.focus_next = button.focus_neighbor_bottom

	var actor := line.actor
	_portrait.texture = actor.portrait if actor else null
	_portrait_frame.visible = _portrait.texture != null
	_role.text = actor.role if actor else ""
	_role.visible = not _role.text.is_empty()
	_speaker.text = actor.display_name if actor else ""
	_speaker.visible = not _speaker.text.is_empty()
	_text.text = line.text
	_text.visible_characters = 0
	_text.get_v_scroll_bar().value = 0.0
	_character_count = _text.get_total_character_count()
	_characters_shown = 0.0
	_choices.hide()
	_advance_button.text = "Показать реплику"
	_advance_button.show()
	show()
	_advance_button.grab_focus()
	set_process(true)

func dismiss() -> void:
	set_process(false)
	hide()

func _process(delta: float) -> void:
	_characters_shown += delta * CHARACTERS_PER_SECOND
	if _characters_shown >= _character_count:
		_reveal_line()
	else:
		_text.visible_characters = int(_characters_shown)

func _on_advance_pressed() -> void:
	if not is_visible_in_tree():
		return
	if is_processing():
		_reveal_line()
	elif _focus_buttons.is_empty():
		advance_requested.emit()

func _reveal_line() -> void:
	set_process(false)
	_text.visible_characters = -1
	if _focus_buttons.is_empty():
		_advance_button.text = "Далее  ›"
		return
	_advance_button.hide()
	_choices.show()
	_focus_buttons.front().grab_focus()

func _on_choice_pressed(index: int) -> void:
	if is_visible_in_tree() and _choices.visible:
		choice_requested.emit(index)

func _input(event: InputEvent) -> void:
	if not visible or not event.is_action("ui_accept"):
		return
	# Consume both edges so revealing choices cannot activate a newly focused button.
	get_viewport().set_input_as_handled()
	if not event.is_action_pressed("ui_accept"):
		return
	if _choices.visible:
		var index := _focus_buttons.find(get_viewport().gui_get_focus_owner())
		if index >= 0:
			_on_choice_pressed(index)
		else:
			_focus_buttons.front().grab_focus()
	else:
		_on_advance_pressed()

func _resize_portrait() -> void:
	var width := clampf(minf(size.x * 0.16, size.y * 0.25), 100.0, 248.0)
	_portrait_frame.custom_minimum_size = Vector2(width, width * 1.17)

func _style_button(button: Button) -> void:
	ThemeStyle.apply_button_styles(button)
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size.y = 42.0
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_stylebox_override("focus", ThemeStyle.create_active_button_style())
