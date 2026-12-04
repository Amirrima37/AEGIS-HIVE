class_name TutorialPanel
extends PanelContainer

signal tutorial_visibility_changed(is_open: bool)

const BrutalistTheme = preload("res://ui/brutalist_theme.gd")

const STEPS: Array[Dictionary] = [
	{
		"id": "welcome",
		"title": "ШАГ 1/8 — ОСНОВЫ УПРАВЛЕНИЯ",
		"body": "Камера: [WASD] или [Стрелки], масштаб: [Колесо], ярусы: [Q / E]. Клавиши можно изменить в настройках.\nВаш Командный Центр уже на z=0 (+10 МВт и 50 мест). Нажмите «Далее», чтобы начать застройку."
	},
	{
		"id": "reactor",
		"title": "ШАГ 2/8 — ЭНЕРГОСЕТЬ (ДИАГОНАЛЬ)",
		"body": "Откройте [⚙ ПРОИЗВОДСТВО] → Термоядерный реактор (+25 МВт).\nСоединяйте здания вплотную, по диагонали или Кабелем (⚡). Инструмент остается активным после стройки — ПКМ/ESC для отмены."
	},
	{
		"id": "quarry",
		"title": "ШАГ 3/8 — ДОБЫЧА И СЛОИ [F1/F2]",
		"body": "Поставьте Карьер и запитайте его от сети.\nКлавиши [F1] (Энергия) и [F2] (Логистика) показывают только реально проводящие связи сети."
	},
	{
		"id": "factory",
		"title": "ШАГ 4/8 — ПРОИЗВОДСТВО И ИНДИКАТОРЫ",
		"body": "Постройте Завод (🏗) и соедините его Конвейером с Карьером.\nПлавающие плашки сверху над зданиями (как в CS2) сразу покажут, если не хватает ⚡ энергии, 📦 конвейера, ⛏! сырья или 👷 кадров."
	},
	{
		"id": "workforce",
		"title": "ШАГ 5/8 — ШКАЛА ЗАНЯТОСТИ",
		"body": "Шкала сверху показывает баланс рабочих: Безработица (<70%) ↔ Зелёная зона (70–100%) ↔ Перегруженность (>100%). При нехватке людей постройте Жилой блок ([🏛 ГОРОД])."
	},
	{
		"id": "layers",
		"title": "ШАГ 6/8 — ЯРУСЫ, ОПОРЫ И ЛИФТ",
		"body": "Опорная колонна держит зону радиусом 5.5 тайлов этажом выше ([+ Ярус]). Буровая открывает Геофронт ниже ([+ Геофронт]).\nЗелёная рамка на новом ярусе всегда отмечает Грузовой лифт снизу!"
	},
	{
		"id": "defense",
		"title": "ШАГ 7/8 — ОБОРОНА И ЩИТЫ",
		"body": "Во вкладке [🛡 ОБОРОНА] доступны Патронный завод, турели и Генератор щита.\nЩит в покое не тратит энергию (0 МВт) и включается только во время волны или при активации директивы «Эгида»."
	},
	{
		"id": "ready",
		"title": "ШАГ 8/8 — УДАЧНОЙ ЗАЩИТЫ!",
		"body": "Наводите мышь на передние высокие здания, чтобы просветить постройки за ними.\nУправляйте временем (1x–3x) снизу. Дерево технологий открывается по [F6] или [F7]. Панель обучения доступна по [F8] или [?]."
	}
]

var current_step: int = 0
var _is_completed: bool = false
var _is_compact: bool = false

var _lbl_header: Label = null
var _lbl_title: Label = null
var _lbl_body: Label = null
var _btn_prev: Button = null
var _btn_next: Button = null
var _btn_close: Button = null

func _ready() -> void:
	name = "TutorialPanel"
	add_theme_stylebox_override("panel", BrutalistTheme.create_panel_style(
		Color(0.08, 0.10, 0.14, 0.94),
		BrutalistTheme.ACCENT_CYAN,
		4,
		10
	))
	_build_ui()
	_connect_events()
	SettingsManager.settings_applied.connect(_refresh_step_ui)
	_refresh_step_ui()

func _build_ui() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	vbox.add_child(top_row)

	_lbl_header = Label.new()
	_lbl_header.text = "📘 ИНСТРУКТАЖ КОМАНДИРА"
	_lbl_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_header.add_theme_color_override("font_color", BrutalistTheme.ACCENT_CYAN)
	_lbl_header.add_theme_font_size_override("font_size", 11)
	top_row.add_child(_lbl_header)

	_btn_close = Button.new()
	_btn_close.name = "BtnTutorialClose"
	_btn_close.text = "✕"
	_btn_close.custom_minimum_size = Vector2(24, 22)
	_btn_close.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	BrutalistTheme.apply_button_styles(_btn_close)
	_btn_close.pressed.connect(func(): set_open(false))
	top_row.add_child(_btn_close)

	var hsep := HSeparator.new()
	vbox.add_child(hsep)

	_lbl_title = Label.new()
	_lbl_title.name = "LabelStepTitle"
	_lbl_title.add_theme_color_override("font_color", BrutalistTheme.TEXT_AMBER)
	_lbl_title.add_theme_font_size_override("font_size", 12)
	_lbl_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_lbl_title)

	var body_scroll := ScrollContainer.new()
	body_scroll.name = "BodyScroll"
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	body_scroll.custom_minimum_size = Vector2(0, 56)
	vbox.add_child(body_scroll)

	_lbl_body = Label.new()
	_lbl_body.name = "LabelStepBody"
	_lbl_body.add_theme_color_override("font_color", BrutalistTheme.TEXT_BRIGHT)
	_lbl_body.add_theme_font_size_override("font_size", 11)
	_lbl_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.add_child(_lbl_body)

	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 6)
	vbox.add_child(nav_row)

	_btn_prev = Button.new()
	_btn_prev.name = "BtnTutorialPrev"
	_btn_prev.text = "◀ Назад"
	_btn_prev.custom_minimum_size = Vector2(76, 26)
	_btn_prev.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	BrutalistTheme.apply_button_styles(_btn_prev)
	_btn_prev.pressed.connect(prev_step)
	nav_row.add_child(_btn_prev)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_row.add_child(spacer)

	_btn_next = Button.new()
	_btn_next.name = "BtnTutorialNext"
	_btn_next.text = "Далее ▶"
	_btn_next.custom_minimum_size = Vector2(96, 26)
	_btn_next.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	BrutalistTheme.apply_button_styles(_btn_next)
	_btn_next.pressed.connect(next_step)
	nav_row.add_child(_btn_next)

func _connect_events() -> void:
	if not EventBus:
		return
	if EventBus.has_signal("building_placed"):
		EventBus.building_placed.connect(_on_building_placed)
	if EventBus.has_signal("overlay_toggled"):
		EventBus.overlay_toggled.connect(_on_overlay_toggled)
	if EventBus.has_signal("layer_created"):
		EventBus.layer_created.connect(_on_layer_created)

func set_compact_mode(compact: bool) -> void:
	_is_compact = compact
	if is_instance_valid(_lbl_title):
		_lbl_title.add_theme_font_size_override("font_size", 11 if compact else 12)
	if is_instance_valid(_lbl_body):
		_lbl_body.add_theme_font_size_override("font_size", 10 if compact else 11)

func set_open(open: bool) -> void:
	visible = open
	tutorial_visibility_changed.emit(open)

func toggle() -> void:
	set_open(not visible)

func set_step(index: int) -> void:
	current_step = clampi(index, 0, STEPS.size() - 1)
	_refresh_step_ui()

func prev_step() -> void:
	if current_step > 0:
		current_step -= 1
		_refresh_step_ui()

func next_step() -> void:
	if current_step < STEPS.size() - 1:
		current_step += 1
		_refresh_step_ui()
	else:
		_is_completed = true
		set_open(false)

func _refresh_step_ui() -> void:
	var step: Dictionary = STEPS[current_step]
	var shortcut := SettingsManager.key_label(&"toggle_tutorial")
	_btn_close.tooltip_text = "Скрыть обучение [%s]" % shortcut
	if is_instance_valid(_lbl_title):
		_lbl_title.text = str(step["title"])
	if is_instance_valid(_lbl_body):
		_lbl_body.text = str(step["body"]).replace("[F8]", "[%s]" % shortcut)
	if is_instance_valid(_btn_prev):
		_btn_prev.disabled = (current_step == 0)
	if is_instance_valid(_btn_next):
		_btn_next.text = "Завершить ✓" if current_step == STEPS.size() - 1 else "Далее ▶"

func _on_building_placed(b: Node2D) -> void:
	if not visible or _is_completed or b == null or not ("data" in b) or b.data == null:
		return
	var b_id := str(b.data.id)
	if current_step == 1 and b_id == "fusion_reactor":
		next_step()
	elif current_step == 2 and b_id == "quarry":
		next_step()
	elif current_step == 3 and b_id in ["factory", "conveyor"]:
		next_step()
	elif current_step == 4 and b_id == "habitation_block":
		next_step()
	elif current_step == 5 and b_id in ["support_pillar", "excavation_rig", "shaft_elevator"]:
		next_step()
	elif current_step == 6 and b.data.is_defense:
		next_step()

func _on_overlay_toggled(overlay_name: String, is_vis: bool) -> void:
	if visible and not _is_completed and is_vis and current_step == 2 and overlay_name in ["power", "supply"]:
		next_step()

func _on_layer_created(z: int) -> void:
	if visible and not _is_completed and current_step == 5 and z != 0:
		next_step()
