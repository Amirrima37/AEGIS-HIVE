class_name GameHUD
extends CanvasLayer

const BrutalistTheme = preload("res://ui/brutalist_theme.gd")
const WorkforceGauge = preload("res://ui/workforce_gauge.gd")
const TutorialPanel = preload("res://ui/tutorial_panel.gd")
const MenuUI = preload("res://ui/menu/menu_ui.gd")
const PAUSE_MENU = preload("res://ui/menu/pause_menu.tscn")

@onready var topbar_hbox: HBoxContainer = $TopBar/MarginContainer/HBoxContainer
@onready var label_energy: Label = $TopBar/MarginContainer/HBoxContainer/ResEnergy
@onready var label_ore: Label = $TopBar/MarginContainer/HBoxContainer/ResOre
@onready var label_materials: Label = $TopBar/MarginContainer/HBoxContainer/ResMaterials
@onready var label_ammo: Label = $TopBar/MarginContainer/HBoxContainer/ResAmmo
@onready var label_population: Label = $TopBar/MarginContainer/HBoxContainer/ResPopulation
@onready var label_wave: Label = $TopBar/MarginContainer/HBoxContainer/WaveCountdown
@onready var directive_status_badge: Label = $TopBar/MarginContainer/HBoxContainer/DirectiveStatusBadge
@onready var btn_game_mode: Button = $TopBar/MarginContainer/HBoxContainer/BtnGameMode

@onready var overlay_toggle: OverlayToggle = $OverlayToggle
@onready var layer_indicator: LayerIndicator = $LayerIndicator
@onready var command_panel: CommandPanel = $CommandPanel
@onready var build_toolbar: BuildToolbar = $BuildToolbar
@onready var minimap_panel: MinimapPanel = $MinimapPanel
@onready var speed_control: SpeedControl = $SpeedControl

var _is_compact_viewport: bool = false
var _wave_idx: int = 1
var _wave_seconds: float = 90.0
var _wave_threat_type: String = "РОЙ ФАУНЫ"
var _wave_alive_enemies: int = 0
var _active_cataclysms: Dictionary = {} # String -> bool
var _active_entity_boss: Node2D = null

var threat_status_badge: Label = null
var collapse_overlay: Control = null
var collapse_restart_btn: Button = null
var pause_menu: CanvasLayer
var btn_menu: Button

var topbar_vbox: VBoxContainer = null
var topbar_row2: HBoxContainer = null
var label_entity_cores: Label = null
var label_research_points: Label = null
var workforce_gauge: WorkforceGauge = null
var btn_tutorial: Button = null
var tutorial_panel: TutorialPanel = null
var _cached_tick_manager: Node = null

func _ready() -> void:
	_setup_stage4_hud_elements()
	btn_menu = Button.new()
	btn_menu.name = "BtnMenu"
	btn_menu.text = "☰ Меню"
	BrutalistTheme.apply_button_styles(btn_menu)
	topbar_hbox.add_child(btn_menu)
	btn_menu.pressed.connect(open_pause_menu)
	SettingsManager.settings_applied.connect(_apply_responsive_layout)
	if EventBus:
		EventBus.resource_changed.connect(_on_resource_changed)
		if EventBus.has_signal("tick"):
			EventBus.tick.connect(_on_tick_updated)
		if EventBus.has_signal("building_placed"):
			EventBus.building_placed.connect(_on_world_economy_changed)
		if EventBus.has_signal("building_removed"):
			EventBus.building_removed.connect(_on_world_economy_changed)
		if EventBus.has_signal("network_updated"):
			EventBus.network_updated.connect(_on_network_economy_changed)
		if EventBus.has_signal("game_mode_changed"):
			EventBus.game_mode_changed.connect(_on_game_mode_changed)
		if EventBus.has_signal("combat_power_shift_toggled"):
			EventBus.combat_power_shift_toggled.connect(_on_directive_signal)
		if EventBus.has_signal("aegis_protocol_toggled"):
			EventBus.aegis_protocol_toggled.connect(_on_directive_signal)
		if EventBus.has_signal("threat_countdown_updated"):
			EventBus.threat_countdown_updated.connect(_on_threat_countdown_updated)
		if EventBus.has_signal("enemy_wave_start"):
			EventBus.enemy_wave_start.connect(_on_enemy_wave_start)
		if EventBus.has_signal("enemy_wave_ended"):
			EventBus.enemy_wave_ended.connect(_on_enemy_wave_ended)
		if EventBus.has_signal("cataclysm_started"):
			EventBus.cataclysm_started.connect(_on_cataclysm_started)
		if EventBus.has_signal("cataclysm_ended"):
			EventBus.cataclysm_ended.connect(_on_cataclysm_ended)
		if EventBus.has_signal("entity_spawned"):
			EventBus.entity_spawned.connect(_on_entity_spawned)
		if EventBus.has_signal("entity_shield_broken"):
			EventBus.entity_shield_broken.connect(_on_entity_shield_changed)
		if EventBus.has_signal("entity_defeated"):
			EventBus.entity_defeated.connect(_on_entity_defeated)
		if EventBus.has_signal("energy_overload_triggered"):
			EventBus.energy_overload_triggered.connect(_on_energy_overload_triggered)
		if EventBus.has_signal("command_center_destroyed"):
			EventBus.command_center_destroyed.connect(_on_command_center_destroyed)
			
	if btn_game_mode:
		btn_game_mode.pressed.connect(_on_btn_game_mode_pressed)
		btn_game_mode.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		BrutalistTheme.apply_button_styles(btn_game_mode)
		
	# Apply styling to TopBar
	var topbar_panel = $TopBar as PanelContainer
	if topbar_panel:
		topbar_panel.add_theme_stylebox_override("panel", BrutalistTheme.create_panel_style(
			BrutalistTheme.BG_PANEL,
			BrutalistTheme.BORDER_DARK,
			3,
			6
		))
		
	if command_panel:
		command_panel.tab_expanded_changed.connect(_on_command_panel_expanded)
	if build_toolbar:
		build_toolbar.shelf_visibility_changed.connect(_on_build_shelf_visibility_changed)
	if get_viewport():
		get_viewport().size_changed.connect(_apply_responsive_layout)
		
	_sync_initial_threat_state()
	_update_mode_button()
	_update_directive_badge()
	_update_threat_badge()
	_update_all_resources()
	_update_workforce_ui()
	_apply_responsive_layout()

func _setup_stage4_hud_elements() -> void:
	# Upgrade TopBar into a clean 2-row layout:
	# Row 1: Title | Resources (+net/tick rates & Entity Cores) | [? Гид] | [Mode]
	# Row 2: Workforce 3-zone Gauge | Wave Countdown | Active Cataclysm/Boss Badge | Directive Badge
	var top_margin := get_node_or_null("TopBar/MarginContainer") as MarginContainer
	if is_instance_valid(top_margin) and is_instance_valid(topbar_hbox) and topbar_vbox == null:
		top_margin.add_theme_constant_override("margin_top", 4)
		top_margin.add_theme_constant_override("margin_bottom", 4)
		top_margin.add_theme_constant_override("margin_left", 14)
		top_margin.add_theme_constant_override("margin_right", 14)

		top_margin.remove_child(topbar_hbox)
		topbar_vbox = VBoxContainer.new()
		topbar_vbox.name = "TopBarVBox"
		topbar_vbox.add_theme_constant_override("separation", 4)
		top_margin.add_child(topbar_vbox)
		topbar_vbox.add_child(topbar_hbox)

		topbar_row2 = HBoxContainer.new()
		topbar_row2.name = "TopBarRow2"
		topbar_row2.add_theme_constant_override("separation", 12)
		topbar_vbox.add_child(topbar_row2)

		# Insert Entity Cores label after population in Row 1
		if label_entity_cores == null:
			label_entity_cores = Label.new()
			label_entity_cores.name = "ResEntityCores"
			label_entity_cores.text = "🔮 0"
			label_entity_cores.tooltip_text = "Ядра Сущностей (добываются при уничтожении боссов и врагов)"
			topbar_hbox.add_child(label_entity_cores)
			if is_instance_valid(label_population):
				topbar_hbox.move_child(label_entity_cores, label_population.get_index() + 1)

		# Insert Research Points label after Entity Cores in Row 1
		if label_research_points == null:
			label_research_points = Label.new()
			label_research_points.name = "ResResearchPoints"
			label_research_points.text = "🔬 0"
			label_research_points.tooltip_text = "Очки исследований (ОИ), производимые Исследовательскими центрами"
			topbar_hbox.add_child(label_research_points)
			if is_instance_valid(label_entity_cores):
				topbar_hbox.move_child(label_research_points, label_entity_cores.get_index() + 1)

		# Insert Tutorial toggle button before BtnGameMode in Row 1
		if btn_tutorial == null:
			btn_tutorial = Button.new()
			btn_tutorial.name = "BtnTutorial"
			btn_tutorial.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
			BrutalistTheme.apply_button_styles(btn_tutorial)
			btn_tutorial.pressed.connect(_on_btn_tutorial_pressed)
			topbar_hbox.add_child(btn_tutorial)
			if is_instance_valid(btn_game_mode):
				topbar_hbox.move_child(btn_tutorial, btn_game_mode.get_index())

		# Hide optional Row 1 separator2 so Row 1 stays clean
		var sep2 := topbar_hbox.get_node_or_null("Separator2") as Control
		if sep2:
			sep2.visible = false

		# Build Row 2 contents: WorkforceGauge + Spacer + WaveCountdown + Badges
		workforce_gauge = WorkforceGauge.new()
		workforce_gauge.name = "WorkforceGauge"
		topbar_row2.add_child(workforce_gauge)

		var row2_spacer := Control.new()
		row2_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		topbar_row2.add_child(row2_spacer)

		if is_instance_valid(label_wave):
			topbar_hbox.remove_child(label_wave)
			topbar_row2.add_child(label_wave)

		if threat_status_badge == null:
			threat_status_badge = Label.new()
			threat_status_badge.name = "ThreatStatusBadge"
			threat_status_badge.visible = false
			topbar_row2.add_child(threat_status_badge)

		if is_instance_valid(directive_status_badge):
			topbar_hbox.remove_child(directive_status_badge)
			topbar_row2.add_child(directive_status_badge)
	elif is_instance_valid(topbar_hbox) and threat_status_badge == null:
		threat_status_badge = Label.new()
		threat_status_badge.name = "ThreatStatusBadge"
		threat_status_badge.visible = false
		topbar_hbox.add_child(threat_status_badge)
		if is_instance_valid(directive_status_badge):
			topbar_hbox.move_child(threat_status_badge, directive_status_badge.get_index())

	if tutorial_panel == null:
		tutorial_panel = TutorialPanel.new()
		tutorial_panel.name = "TutorialPanel"
		tutorial_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		var is_headless := DisplayServer.get_name() == "headless"
		var preference: Variant = GameState.new_game_config["show_tutorial"]
		if preference == null:
			preference = SettingsManager.values["show_tutorial"]
		var start_open := not is_headless and bool(preference) and GameState.tick_count <= 1
		tutorial_panel.visible = start_open
		tutorial_panel.tutorial_visibility_changed.connect(_on_tutorial_visibility_changed)
		add_child(tutorial_panel)
		_sync_tutorial_button_state()

	if collapse_overlay == null:
		collapse_overlay = Control.new()
		collapse_overlay.name = "ColonyCollapseOverlay"
		collapse_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		collapse_overlay.visible = (GameState != null and GameState.colony_collapsed)
		add_child(collapse_overlay)

		var dim := ColorRect.new()
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		dim.color = Color(0.03, 0.04, 0.06, 0.78)
		collapse_overlay.add_child(dim)

		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		collapse_overlay.add_child(center)

		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(440, 200)
		panel.add_theme_stylebox_override("panel", BrutalistTheme.create_panel_style(
			Color(0.09, 0.10, 0.13, 0.96),
			Color(0.85, 0.24, 0.20, 0.95),
			4,
			16
		))
		center.add_child(panel)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 12)
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		panel.add_child(vbox)

		var title := Label.new()
		title.text = "☠ КОМАНДНЫЙ ЦЕНТР УНИЧТОЖЕН"
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size", 18)
		title.add_theme_color_override("font_color", Color(0.98, 0.32, 0.26))
		vbox.add_child(title)

		var subtitle := Label.new()
		subtitle.text = "Энергетическое ядро и координация улья потеряны.\nАванпост утрачен под натиском угроз."
		subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		subtitle.add_theme_font_size_override("font_size", 12)
		subtitle.add_theme_color_override("font_color", BrutalistTheme.TEXT_MUTED)
		vbox.add_child(subtitle)

		collapse_restart_btn = Button.new()
		collapse_restart_btn.name = "BtnRestartColony"
		collapse_restart_btn.text = "Начать заново"
		collapse_restart_btn.custom_minimum_size = Vector2(200, 36)
		collapse_restart_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		BrutalistTheme.apply_button_styles(collapse_restart_btn)
		collapse_restart_btn.pressed.connect(_on_restart_colony_pressed)
		var actions := HBoxContainer.new()
		actions.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_child(actions)
		actions.add_child(collapse_restart_btn)
		var main_menu_button := Button.new()
		main_menu_button.name = "BtnMainMenu"
		main_menu_button.text = "В главное меню"
		main_menu_button.custom_minimum_size = Vector2(200, 36)
		BrutalistTheme.apply_button_styles(main_menu_button)
		main_menu_button.pressed.connect(func(): _get_pause_menu().return_to_main_menu())
		actions.add_child(main_menu_button)

func _sync_initial_threat_state() -> void:
	if not is_inside_tree():
		return
	var tm := get_tree().root.find_child("ThreatManager", true, false)
	if tm:
		_wave_idx = tm.current_wave if tm.wave_active else (tm.current_wave + 1)
		_wave_seconds = tm.countdown_seconds
		_wave_threat_type = tm.next_threat_type
	var em := get_tree().root.find_child("EnemyManager", true, false)
	if em and em.has_method("get_alive_count"):
		_wave_alive_enemies = em.get_alive_count()
		if em.has_method("get_active_bosses"):
			var bosses: Array = em.get_active_bosses()
			if not bosses.is_empty():
				_active_entity_boss = bosses[0]
	var cc := get_tree().root.find_child("CataclysmController", true, false)
	if cc:
		if "active_acid_rain_ticks" in cc and int(cc.active_acid_rain_ticks) > 0:
			_active_cataclysms["acid_rain"] = true
		if "active_ion_storm_ticks" in cc and int(cc.active_ion_storm_ticks) > 0:
			_active_cataclysms["ion_storm"] = true
		if "active_seismic_ticks" in cc and int(cc.active_seismic_ticks) > 0:
			_active_cataclysms["seismic_quake"] = true

func _on_directive_signal(_arg: Variant) -> void:
	_update_directive_badge()
	_update_all_resources()

func _on_threat_countdown_updated(wave_idx: int, seconds_left: float, threat_type: String, alive_enemies: int) -> void:
	_wave_idx = wave_idx
	_wave_seconds = seconds_left
	_wave_threat_type = threat_type
	_wave_alive_enemies = alive_enemies
	_update_wave_label()
	_update_threat_badge()

func _on_enemy_wave_start(wave_index: int) -> void:
	_wave_idx = wave_index
	if is_inside_tree():
		var em := get_tree().root.find_child("EnemyManager", true, false)
		if em and em.has_method("get_alive_count"):
			_wave_alive_enemies = em.get_alive_count()
	_update_wave_label()
	_update_all_resources()

func _on_enemy_wave_ended(_wave_index: int) -> void:
	_wave_alive_enemies = 0
	_update_wave_label()
	_update_all_resources()

func _on_cataclysm_started(cataclysm_type: String, _target_z: int) -> void:
	_active_cataclysms[cataclysm_type] = true
	_update_threat_badge()

func _on_cataclysm_ended(cataclysm_type: String) -> void:
	_active_cataclysms.erase(cataclysm_type)
	_update_threat_badge()

func _on_entity_spawned(entity: Node2D, _z_level: int) -> void:
	_active_entity_boss = entity
	_update_threat_badge()

func _on_entity_shield_changed(_entity: Node2D) -> void:
	_update_threat_badge()

func _on_energy_overload_triggered(_cost: int) -> void:
	_update_threat_badge()

func _on_entity_defeated(entity: Node2D, _core_drop: int) -> void:
	if _active_entity_boss == entity:
		_active_entity_boss = null
	_update_threat_badge()

func _on_command_center_destroyed() -> void:
	show_collapse_overlay()

func show_collapse_overlay() -> void:
	if is_instance_valid(collapse_overlay):
		collapse_overlay.visible = true

func hide_collapse_overlay() -> void:
	if is_instance_valid(collapse_overlay):
		collapse_overlay.visible = false

func _on_restart_colony_pressed() -> void:
	_get_pause_menu().restart_colony()

func open_pause_menu() -> void:
	if not GameState.colony_collapsed:
		_get_pause_menu().open()

func _get_pause_menu() -> CanvasLayer:
	if not is_instance_valid(pause_menu):
		pause_menu = PAUSE_MENU.instantiate()
		add_child(pause_menu)
	return pause_menu

func _input(event: InputEvent) -> void:
	if get_tree().paused or not MenuUI.is_cancel(event):
		return
	get_viewport().set_input_as_handled()
	var colony := get_parent()
	var tech_tree := colony.get_node_or_null("World/TechTreeOverlayLayer/TechTreePanel") as Control
	var placer := colony.get_node_or_null("World/BuildingPlacer") as BuildingPlacer
	if tech_tree and tech_tree.visible:
		EventBus.tech_tree_opened.emit(false)
	elif placer and placer.current_mode != BuildingPlacer.Mode.IDLE:
		placer._cancel_current_mode()
	elif build_toolbar.cancel_build_input():
		return
	else:
		open_pause_menu()

func _apply_responsive_layout() -> void:
	if not is_inside_tree() or not get_viewport():
		return
	var sz: Vector2 = get_viewport().get_visible_rect().size
	var compact = (sz.x < 1900.0 or sz.y < 960.0)
	var constrain_y = (sz.y < 960.0)
	_is_compact_viewport = compact
	
	if is_instance_valid(topbar_hbox):
		topbar_hbox.add_theme_constant_override("separation", 6 if compact else 14)
	if is_instance_valid(topbar_row2):
		topbar_row2.add_theme_constant_override("separation", 8 if compact else 14)
	for lbl in [label_energy, label_ore, label_materials, label_ammo, label_population, label_entity_cores, label_research_points, label_wave, threat_status_badge, directive_status_badge]:
		if is_instance_valid(lbl):
			lbl.add_theme_font_size_override("font_size", 11 if compact else 13)
	if is_instance_valid(btn_game_mode):
		btn_game_mode.add_theme_font_size_override("font_size", 11 if compact else 12)
	btn_menu.add_theme_font_size_override("font_size", 11 if compact else 12)
	if is_instance_valid(btn_tutorial):
		var shortcut := SettingsManager.key_label(&"toggle_tutorial")
		btn_tutorial.text = "? Гид" if compact else "? Обучение [%s]" % shortcut
		btn_tutorial.tooltip_text = "Открыть или скрыть интерактивный инструктаж [%s]" % shortcut
		btn_tutorial.add_theme_font_size_override("font_size", 11 if compact else 12)
	if is_instance_valid(workforce_gauge):
		workforce_gauge.set_compact_mode(compact)

	var topbar_panel = get_node_or_null("TopBar") as PanelContainer
	var top_h := 64.0 if compact else 72.0
	if is_instance_valid(topbar_panel):
		top_h = maxf(top_h, topbar_panel.get_combined_minimum_size().y)
		topbar_panel.offset_bottom = top_h
	
	if is_instance_valid(overlay_toggle):
		overlay_toggle.offset_top = top_h + 8.0
		overlay_toggle.offset_bottom = overlay_toggle.offset_top + (162.0 if compact else 196.0)
		overlay_toggle.offset_left = -182.0 if compact else -204.0
		overlay_toggle.offset_right = -16.0
		if overlay_toggle.has_method("set_compact_mode"):
			overlay_toggle.set_compact_mode(compact)

	if is_instance_valid(tutorial_panel):
		tutorial_panel.offset_left = 16.0
		tutorial_panel.offset_right = 328.0 if compact else 372.0
		tutorial_panel.offset_top = top_h + 8.0
		var max_tut_bottom := sz.y * 0.5 - 12.0
		var desired_h := 206.0 if compact else 228.0
		tutorial_panel.offset_bottom = minf(max_tut_bottom, tutorial_panel.offset_top + desired_h)
		tutorial_panel.set_compact_mode(compact)

	if is_instance_valid(layer_indicator):
		if compact or constrain_y:
			layer_indicator.offset_left = -202.0
			layer_indicator.offset_right = -16.0
			layer_indicator.offset_top = -115.0
			layer_indicator.offset_bottom = 115.0
		else:
			layer_indicator.offset_left = -224.0
			layer_indicator.offset_right = -16.0
			layer_indicator.offset_top = -145.0
			layer_indicator.offset_bottom = 145.0
		if layer_indicator.has_method("set_compact_mode"):
			layer_indicator.set_compact_mode(compact or constrain_y)
		var li_min = layer_indicator.get_combined_minimum_size()
		var li_h = maxf(230.0 if (compact or constrain_y) else 290.0, li_min.y)
		if constrain_y:
			li_h = minf(li_h, 230.0)
		layer_indicator.offset_top = -li_h * 0.5
		layer_indicator.offset_bottom = li_h * 0.5
		layer_indicator.offset_left = -maxf(196.0 if compact else 212.0, li_min.x) - 16.0
		layer_indicator.offset_right = -16.0
		layer_indicator.size = Vector2(maxf(196.0 if compact else 212.0, li_min.x), li_h)
			
	if is_instance_valid(minimap_panel):
		if compact or constrain_y:
			minimap_panel.offset_left = -256.0
			minimap_panel.offset_top = -196.0
			minimap_panel.offset_right = -16.0
			minimap_panel.offset_bottom = -16.0
		else:
			minimap_panel.offset_left = -460.0
			minimap_panel.offset_top = -320.0
			minimap_panel.offset_right = -16.0
			minimap_panel.offset_bottom = -16.0
		if minimap_panel.has_method("set_compact_mode"):
			minimap_panel.set_compact_mode(compact or constrain_y)
			
	if is_instance_valid(speed_control):
		speed_control.offset_left = 16.0
		speed_control.offset_right = 276.0 if compact else 356.0
		if speed_control.has_method("set_compact_mode"):
			speed_control.set_compact_mode(compact)
			
	if is_instance_valid(command_panel):
		command_panel.offset_left = 16.0
		command_panel.offset_right = 328.0 if compact else 372.0
		if command_panel.has_method("set_compact_mode"):
			command_panel.set_compact_mode(compact)
		if compact and command_panel.is_expanded() and build_toolbar and build_toolbar.shelf_panel and build_toolbar.shelf_panel.visible:
			command_panel.set_expanded(false)
			
	if is_instance_valid(build_toolbar) and build_toolbar.has_method("set_compact_mode"):
		build_toolbar.set_compact_mode(compact)
	_update_mode_button()
	_update_directive_badge()
	_update_threat_badge()
	_update_wave_label()

func _on_command_panel_expanded(expanded: bool) -> void:
	if expanded and _is_compact_viewport and is_instance_valid(build_toolbar):
		build_toolbar._close_shelf()

func _on_build_shelf_visibility_changed(is_open: bool) -> void:
	if is_open and _is_compact_viewport and is_instance_valid(command_panel):
		command_panel.set_expanded(false)

func _update_directive_badge() -> void:
	if not is_instance_valid(directive_status_badge):
		return
	if GameState and GameState.aegis_protocol_active:
		directive_status_badge.visible = true
		directive_status_badge.text = "🛡 ЭГИДА" if _is_compact_viewport else "🛡 ЭГИДА АКТИВНА"
		directive_status_badge.add_theme_color_override("font_color", Color(0.35, 0.90, 1.0))
	elif GameState and GameState.combat_power_shift_active:
		directive_status_badge.visible = true
		directive_status_badge.text = "⚡ ПЕРЕБРОС" if _is_compact_viewport else "⚡ ЭНЕРГОПЕРЕБРОС"
		directive_status_badge.add_theme_color_override("font_color", BrutalistTheme.TEXT_AMBER)
	else:
		directive_status_badge.visible = false

func _update_threat_badge() -> void:
	if not is_instance_valid(threat_status_badge):
		return
	var parts: Array[String] = []
	if _active_cataclysms.has("acid_rain"):
		parts.append("☣ КИСЛОТА" if _is_compact_viewport else "☣ КИСЛОТНЫЙ ДОЖДЬ")
	if _active_cataclysms.has("ion_storm"):
		parts.append("🌩 ШТОРМ" if _is_compact_viewport else "🌩 ИОННЫЙ ШТОРМ")
	if _active_cataclysms.has("seismic_quake"):
		parts.append("🌋 СЕЙСМИКА" if _is_compact_viewport else "🌋 ЗЕМЛЕТРЯСЕНИЕ")
	if is_instance_valid(_active_entity_boss) and ("is_dead" in _active_entity_boss) and not _active_entity_boss.is_dead:
		var shield_hp := int(_active_entity_boss.anomaly_shield_hp) if ("anomaly_shield_hp" in _active_entity_boss) else 0
		var boss_name := "СУЩНОСТЬ"
		if not _is_compact_viewport and "data" in _active_entity_boss and _active_entity_boss.data:
			boss_name = _active_entity_boss.data.display_name
		parts.append("👁 %s [Щ:%d]" % [boss_name, shield_hp])

	if parts.is_empty():
		threat_status_badge.visible = false
	else:
		threat_status_badge.visible = true
		threat_status_badge.text = " | ".join(parts)
		var badge_color := Color(1.0, 0.45, 0.35)
		if parts.size() == 1:
			if _active_cataclysms.has("acid_rain"):
				badge_color = Color(0.72, 0.96, 0.32)
			elif _active_cataclysms.has("ion_storm"):
				badge_color = Color(0.44, 0.83, 1.0)
			elif _active_cataclysms.has("seismic_quake"):
				badge_color = Color(1.0, 0.68, 0.31)
		threat_status_badge.add_theme_color_override("font_color", badge_color)

func _update_wave_label() -> void:
	if not is_instance_valid(label_wave):
		return
	if _wave_alive_enemies > 0:
		label_wave.text = "🔴 ВОЛНА %02d: БОЙ [ВРАГОВ: %d]" % [_wave_idx, _wave_alive_enemies]
		label_wave.add_theme_color_override("font_color", Color(1.0, 0.35, 0.32))
		return
	if not GameState.new_game_config["auto_waves_enabled"] or GameState.is_unlimited_mode():
		label_wave.text = "ВОЛНЫ УГРОЗ ОТКЛЮЧЕНЫ"
		label_wave.add_theme_color_override("font_color", BrutalistTheme.TEXT_MUTED)
		return
	var total_sec := maxi(0, ceili(_wave_seconds))
	var mins := int(total_sec / 60)
	var secs := int(total_sec % 60)
	if _is_compact_viewport:
		label_wave.text = "⚠️ ВОЛНА %02d: %02d:%02d [%s]" % [_wave_idx, mins, secs, _wave_threat_type]
	else:
		label_wave.text = "⚠️ ВОЛНА %02d: %02d:%02d [УГРОЗА: %s]" % [_wave_idx, mins, secs, _wave_threat_type]
	label_wave.add_theme_color_override("font_color", Color(0.95, 0.72, 0.42) if total_sec <= 15 else Color(0.95, 0.55, 0.55))

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_unlimited", false, true):
		if GameState and GameState.has_method("toggle_unlimited_mode"):
			GameState.toggle_unlimited_mode()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_tutorial", false, true):
		if is_instance_valid(tutorial_panel):
			tutorial_panel.toggle()
			get_viewport().set_input_as_handled()

func _on_btn_tutorial_pressed() -> void:
	if is_instance_valid(tutorial_panel):
		tutorial_panel.toggle()

func _on_tutorial_visibility_changed(_is_open: bool) -> void:
	_sync_tutorial_button_state()

func _sync_tutorial_button_state() -> void:
	if is_instance_valid(btn_tutorial) and is_instance_valid(tutorial_panel):
		BrutalistTheme.set_button_active(btn_tutorial, tutorial_panel.visible)

func _get_tick_manager() -> Node:
	if (_cached_tick_manager == null or not is_instance_valid(_cached_tick_manager)) and is_inside_tree():
		_cached_tick_manager = get_tree().root.find_child("TickManager", true, false)
	return _cached_tick_manager

func _on_btn_game_mode_pressed() -> void:
	if GameState and GameState.has_method("toggle_unlimited_mode"):
		GameState.toggle_unlimited_mode()

func _on_game_mode_changed(_mode_name: String) -> void:
	_update_mode_button()
	_update_wave_label()
	_update_all_resources()
	_update_workforce_ui()

func _on_tick_updated(_tick_count: int) -> void:
	_update_all_resources()
	_update_workforce_ui()

func _on_world_economy_changed(_arg = null) -> void:
	_update_all_resources()
	_update_workforce_ui()

func _on_network_economy_changed(_type: String) -> void:
	_update_all_resources()
	_update_workforce_ui()

func _update_workforce_ui() -> void:
	if not is_instance_valid(workforce_gauge):
		return
	var tm := _get_tick_manager()
	if tm and tm.has_method("get_workforce_stats"):
		workforce_gauge.update_stats(tm.get_workforce_stats())

func _format_rate_text(rate_dict: Dictionary) -> String:
	var net: int = int(rate_dict.get("net", 0))
	if net > 0:
		return "(+%d)" % net
	if net < 0:
		return "(%d)" % net
	return "(0)"

func _build_rate_tooltip(title: String, rate_dict: Dictionary, unit: String) -> String:
	var prod := int(rate_dict.get("prod", 0))
	var cons := int(rate_dict.get("cons", 0))
	var net := int(rate_dict.get("net", 0))
	var net_str := ("+%d" % net) if net > 0 else str(net)
	return "%s\nПрибыль: +%d %s/тик\nУбыль: -%d %s/тик\nИтого: %s %s/тик" % [title, prod, unit, cons, unit, net_str, unit]

func _apply_rate_color(lbl: Label, net: int, default_col: Color) -> void:
	if not is_instance_valid(lbl):
		return
	if net > 0:
		lbl.add_theme_color_override("font_color", Color(0.55, 0.96, 0.68))
	elif net < 0:
		lbl.add_theme_color_override("font_color", Color(0.98, 0.45, 0.40))
	else:
		lbl.add_theme_color_override("font_color", default_col)

func _update_mode_button() -> void:
	if not is_instance_valid(btn_game_mode):
		return
	var is_unl = GameState and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
	var shortcut := SettingsManager.key_label(&"toggle_unlimited")
	if is_unl:
		btn_game_mode.text = ("♾ Безлимит [%s]" if _is_compact_viewport else "♾ Режим: Неограниченный [%s]") % shortcut
		btn_game_mode.add_theme_color_override("font_color", BrutalistTheme.TEXT_AMBER)
	else:
		btn_game_mode.text = ("🛠 Стандарт [%s]" if _is_compact_viewport else "🛠 Режим: Стандарт [%s]") % shortcut
		btn_game_mode.add_theme_color_override("font_color", BrutalistTheme.TEXT_MUTED)

func _update_all_resources() -> void:
	var is_unl = GameState and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
	var tm := _get_tick_manager()
	var rates: Dictionary = tm.get_resource_rates() if (tm and tm.has_method("get_resource_rates")) else {}
	var r_e: Dictionary = rates.get("energy", {"prod": 0, "cons": 0, "net": 0})
	var r_o: Dictionary = rates.get("ore", {"prod": 0, "cons": 0, "net": 0})
	var r_m: Dictionary = rates.get("materials", {"prod": 0, "cons": 0, "net": 0})
	var r_a: Dictionary = rates.get("ammo", {"prod": 0, "cons": 0, "net": 0})
	var r_p: Dictionary = rates.get("population", {"prod": 0, "cons": 0, "net": 0})
	var r_c: Dictionary = rates.get("entity_cores", {"prod": 0, "cons": 0, "net": 0})
	var r_rp: Dictionary = rates.get("research_points", {"prod": 0, "cons": 0, "net": 0})

	if label_energy:
		if is_unl:
			label_energy.text = "⚡ ∞ %s" % _format_rate_text(r_e)
		else:
			var e_unit := "" if _is_compact_viewport else " МВт"
			label_energy.text = "⚡ %d%s %s" % [ResourceManager.get_resource("energy"), e_unit, _format_rate_text(r_e)]
		label_energy.tooltip_text = _build_rate_tooltip("Энергия колонии", r_e, "МВт")
		_apply_rate_color(label_energy, int(r_e.get("net", 0)), BrutalistTheme.TEXT_BRIGHT)

	if label_ore:
		if is_unl:
			label_ore.text = "⛏ ∞ %s" % _format_rate_text(r_o)
		else:
			var o_unit := "" if _is_compact_viewport else " т"
			label_ore.text = "⛏ %d%s %s" % [ResourceManager.get_resource("ore"), o_unit, _format_rate_text(r_o)]
		label_ore.tooltip_text = _build_rate_tooltip("Сырая руда", r_o, "т")
		_apply_rate_color(label_ore, int(r_o.get("net", 0)), BrutalistTheme.TEXT_BRIGHT)

	if label_materials:
		if is_unl:
			label_materials.text = "🏗 ∞ %s" % _format_rate_text(r_m)
		else:
			var m_unit := "" if _is_compact_viewport else " т"
			label_materials.text = "🏗 %d%s %s" % [ResourceManager.get_resource("materials"), m_unit, _format_rate_text(r_m)]
		label_materials.tooltip_text = _build_rate_tooltip("Композитные материалы", r_m, "т")
		_apply_rate_color(label_materials, int(r_m.get("net", 0)), BrutalistTheme.TEXT_BRIGHT)

	if label_ammo:
		var ammo_val = ResourceManager.get_resource("ammo")
		var ammo_prefix := "🪖 Боеприпасы: "
		if is_unl:
			label_ammo.text = "%s∞ %s" % [ammo_prefix, _format_rate_text(r_a)]
		else:
			label_ammo.text = "%s%d %s" % [ammo_prefix, ammo_val, _format_rate_text(r_a)]
		label_ammo.tooltip_text = _build_rate_tooltip("Боезапас турелей", r_a, "ед.")
		_apply_rate_color(label_ammo, int(r_a.get("net", 0)), BrutalistTheme.TEXT_BRIGHT)

	if label_population:
		var cur_pop = ResourceManager.get_resource("population")
		var cap_pop = ResourceManager.get_resource("population_capacity")
		var p_rate := _format_rate_text(r_p)
		if is_unl:
			label_population.text = "👥 %d/%d [∞] %s" % [cur_pop, cap_pop, p_rate]
		else:
			label_population.text = "👥 %d/%d %s" % [cur_pop, cap_pop, p_rate]
		label_population.tooltip_text = _build_rate_tooltip("Население улья (прирост к лимиту жилья)", r_p, "чел.")
		_apply_rate_color(label_population, int(r_p.get("net", 0)), BrutalistTheme.TEXT_BRIGHT)

	if label_entity_cores:
		var cores_val := ResourceManager.get_resource("entity_cores")
		var c_rate := _format_rate_text(r_c)
		if is_unl:
			label_entity_cores.text = "🔮 ∞ %s" % c_rate
		else:
			label_entity_cores.text = "🔮 %d %s" % [cores_val, c_rate]
		label_entity_cores.tooltip_text = _build_rate_tooltip("Ядра Сущностей (добываются при уничтожении боссов)", r_c, "шт.")
		var default_c := Color(0.82, 0.65, 1.0) if cores_val > 0 else BrutalistTheme.TEXT_MUTED
		_apply_rate_color(label_entity_cores, int(r_c.get("net", 0)), default_c)

	if label_research_points:
		var rp_val := ResourceManager.get_resource("research_points")
		var rp_rate := _format_rate_text(r_rp)
		if is_unl:
			label_research_points.text = "🔬 ∞ %s" % rp_rate
		else:
			label_research_points.text = "🔬 %d %s" % [rp_val, rp_rate]
		label_research_points.tooltip_text = _build_rate_tooltip("Очки исследований (ОИ)", r_rp, "ОИ")
		var default_rp := Color(0.45, 0.88, 1.0) if rp_val > 0 else BrutalistTheme.TEXT_MUTED
		_apply_rate_color(label_research_points, int(r_rp.get("net", 0)), default_rp)

	_update_wave_label()

func _on_resource_changed(_res_name: String, _new_amount: int) -> void:
	_update_all_resources()
	if _res_name == "population" or _res_name == "population_capacity":
		_update_workforce_ui()
