extends Control

const UI = preload("res://ui/menu/menu_ui.gd")
const ADDRESSING = preload("res://scripts/world/sector_addressing_service.gd")
const BIOMES = preload("res://scripts/world/biomes.gd")
const GRID_SIZES := [48, 64, 80, 96]
const MULTIPLIERS := [0.5, 1.0, 1.5, 2.0, 3.0]
const RESOURCES := {
	"energy": "Энергия", "ore": "Руда", "materials": "Материалы",
	"ammo": "Боеприпасы", "population": "Население",
}
const FREQUENCIES := ["Откл", "Редко", "Стандарт", "Часто"]

var _seed: LineEdit
var _sector: Label
var _start: Button
var _mode: OptionButton
var _biome: OptionButton
var _instruction: CheckButton
var _preset: OptionButton
var _multiplier: OptionButton
var _fields: Dictionary = {}
var _resources: Dictionary[String, SpinBox] = {}
var _updating := false

func _ready() -> void:
	UI.scrim(self)
	var page := UI.column(UI.card(self, 790, UI.T.BORDER_AMBER), 9)
	UI.label(page, "Новая колония", 40)
	_mode = UI.choices(["Стандарт", "Безлимит"], 0)
	UI.field(page, "Режим игры", _mode)
	var mode_description := UI.label(page, "", 20, UI.T.TEXT_MUTED)
	var update_description := func(index: int):
		mode_description.text = [
			"Ограниченные ресурсы, исследования и автоматические волны угроз.",
			"Строительство без затрат, мгновенные исследования, автоматические волны отключены.",
		][index]
	_mode.item_selected.connect(update_description)
	update_description.call(0)

	var biome_names := []
	for profile in BIOMES.PROFILES.values():
		biome_names.append(profile[0])
	_biome = UI.choices(biome_names, 0)
	_biome.name = "Biome"
	UI.field(page, "Биом", _biome)
	var biome_description := UI.label(page, BIOMES.PROFILES[BIOMES.CANYON][1], 19, UI.T.TEXT_MUTED)
	_biome.item_selected.connect(func(index: int):
		biome_description.text = BIOMES.PROFILES[BIOMES.PROFILES.keys()[index]][1]
	)

	var seed_controls := HBoxContainer.new()
	_seed = LineEdit.new()
	_seed.name = "Seed"
	_seed.text = str(GameState.DEFAULT_WORLD_SEED)
	_seed.max_length = 20
	_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed.add_theme_font_size_override("font_size", 23)
	seed_controls.add_child(_seed)
	var dice := UI.button(seed_controls, "🎲", func():
		_seed.text = str(randi())
		_update_seed(_seed.text)
	)
	dice.tooltip_text = "Случайное зерно"
	UI.field(page, "Зерно мира", seed_controls)
	_sector = UI.label(page, "", 21, UI.T.ACCENT_CYAN)
	_seed.text_changed.connect(_update_seed)
	_instruction = UI.toggle(page, "Показывать стартовый инструктаж [%s]" % SettingsManager.key_label(&"toggle_tutorial"), SettingsManager.values["show_tutorial"])

	var expand := UI.button(page, "▸ Расширенные настройки")
	expand.toggle_mode = true
	var advanced := UI.scrolling_column(page, 315)
	var scroll := advanced.get_parent() as ScrollContainer
	scroll.hide()
	expand.toggled.connect(func(open: bool):
		scroll.visible = open
		expand.text = "▾ Расширенные настройки" if open else "▸ Расширенные настройки"
	)
	_build_advanced(advanced)

	var actions := UI.row(page)
	var back := UI.button(actions, "Назад", UI.close_modal.bind(self))
	_start = UI.button(actions, "Начать высадку", _start_colony, true)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_seed(_seed.text)
	_mode.grab_focus()
	UI.fade_in(self)

func _build_advanced(body: VBoxContainer) -> void:
	_preset = UI.choices(["Стандарт", "Хардкор", "Песочница", "Свой"], 0)
	_preset.item_selected.connect(_set_preset)
	UI.field(body, "Пресет правил", _preset)
	UI.button(body, "Сбросить к стандарту", _set_preset.bind(0))

	UI.label(body, "Карта и генерация", 26, UI.T.TEXT_AMBER)
	_choice_field(body, "initial_grid_size", "Размер карты", GRID_SIZES)
	_number_field(body, "canyon_density", "Выраженность разломов", 0.5, 1.5, 0.1, "×")
	_number_field(body, "ore_richness", "Богатство жил руды и кристаллов", 0.5, 1.5, 0.1, "×")

	UI.label(body, "Экономика и старт", 26, UI.T.TEXT_AMBER)
	_multiplier = UI.choices(["0,5×", "1,0×", "1,5×", "2,0×", "3,0×"], 1)
	_multiplier.item_selected.connect(_set_resource_multiplier)
	_multiplier.tooltip_text = "Пересчитывает стартовые значения. Каждое значение можно уточнить вручную."
	UI.field(body, "Множитель стартовых ресурсов", _multiplier)
	for key in RESOURCES:
		var input := UI.number(ResourceManager.STARTING_RESOURCES[key], 0, 999999, 1)
		_resources[key] = input
		input.value_changed.connect(_mark_custom)
		UI.field(body, RESOURCES[key], input)

	UI.label(body, "Угрозы и катаклизмы", 26, UI.T.TEXT_AMBER)
	_toggle_field(body, "auto_waves_enabled", "Волны угроз")
	_number_field(body, "countdown_seconds", "Задержка первой волны", 0, 1800, 1, "сек.")
	_number_field(body, "wave_interval", "Множитель интервала волн", 0.5, 2.0, 0.1, "×")
	_number_field(body, "enemy_strength", "Численность роя", 0.5, 2.5, 0.1, "×")
	_choice_field(body, "cataclysm_frequency", "Частота катаклизмов", FREQUENCIES)
	_choice_field(body, "boss_frequency", "Частота Сущностей", FREQUENCIES)

	UI.label(body, "Технологии", 26, UI.T.TEXT_AMBER)
	_number_field(body, "available_tech_stage", "Максимальный этап техдрева", 1, 5, 1)
	_toggle_field(body, "unlock_all_tech", "Открыть все технологии со старта")
	_set_preset(0)

func _choice_field(parent: Node, key: String, caption: String, items: Array) -> void:
	var widget := UI.choices(items, 0)
	widget.item_selected.connect(_mark_custom)
	UI.field(parent, caption, widget)
	_fields[key] = widget

func _number_field(parent: Node, key: String, caption: String, low: float, high: float, step: float, suffix := "") -> void:
	var widget := UI.number(low, low, high, step, suffix)
	widget.value_changed.connect(_mark_custom)
	UI.field(parent, caption, widget)
	_fields[key] = widget

func _toggle_field(parent: Node, key: String, caption: String) -> void:
	var widget := UI.toggle(parent, caption, false)
	widget.toggled.connect(_mark_custom)
	_fields[key] = widget

func _set_preset(index: int) -> void:
	if index == 3:
		return
	_updating = true
	_preset.select(index)
	var config := GameState.get_colony_preset(index)
	for key in _fields:
		var widget: Control = _fields[key]
		if widget is OptionButton:
			widget.select(GRID_SIZES.find(config[key]) if key == "initial_grid_size" else int(config[key]))
		elif widget is CheckButton:
			widget.set_pressed_no_signal(config[key])
		else:
			widget.value = config[key]
	_multiplier.select(MULTIPLIERS.find(config["resource_multiplier"]))
	_set_resource_multiplier(_multiplier.selected)
	_updating = false

func _set_resource_multiplier(index: int) -> void:
	for key in _resources:
		_resources[key].value = roundi(ResourceManager.STARTING_RESOURCES[key] * MULTIPLIERS[index])
	_mark_custom()

func _mark_custom(_value: Variant = null) -> void:
	if not _updating:
		_preset.select(3)

func _update_seed(value: String) -> void:
	var trimmed := value.strip_edges()
	var valid := trimmed.is_valid_int()
	# Reject magnitudes outside the signed 64-bit seed range.
	if valid:
		var unsigned := trimmed.trim_prefix("-").trim_prefix("+").lstrip("0")
		var limit := "9223372036854775808" if trimmed.begins_with("-") else "9223372036854775807"
		valid = unsigned.length() < limit.length() or (unsigned.length() == limit.length() and unsigned <= limit)
	_sector.text = "Стартовый сектор  /  " + ADDRESSING.get_sector_name(Vector3i.ZERO, trimmed.to_int()) if valid else "Введите целое число от −2⁶³ до 2⁶³ − 1."
	_start.disabled = not valid

func _start_colony() -> void:
	var config := {}
	config["biome"] = BIOMES.PROFILES.keys()[_biome.selected]
	for key in _fields:
		var widget: Control = _fields[key]
		if widget is OptionButton:
			config[key] = GRID_SIZES[widget.selected] if key == "initial_grid_size" else widget.selected
		elif widget is CheckButton:
			config[key] = widget.button_pressed
		else:
			config[key] = widget.value
	config["resource_multiplier"] = MULTIPLIERS[_multiplier.selected]
	config["starting_resources"] = {}
	for key in _resources:
		config["starting_resources"][key] = int(_resources[key].value)
	config["show_tutorial"] = _instruction.button_pressed
	_start.disabled = true
	var scene := load("res://scenes/main.tscn") as PackedScene
	if scene and get_tree().change_scene_to_packed(scene) == OK:
		GameState.apply_new_game_config(config, _seed.text.strip_edges().to_int(), _mode.selected)
	else:
		_start.disabled = false
		_sector.text = "Не удалось загрузить сцену колонии."

func handle_back(event: InputEvent) -> bool:
	if not UI.is_escape(event):
		return false
	UI.close_modal(self)
	return true
