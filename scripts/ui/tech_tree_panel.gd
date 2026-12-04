class_name TechTreePanel
extends PanelContainer

const BrutalistTheme = preload("res://ui/brutalist_theme.gd")
const TechTreeNodeScript = preload("res://scripts/ui/tech_tree_node.gd")

const BRANCH_ORDER: Array[String] = ["energy", "defense", "infrastructure", "xenoscience"]
const BRANCH_HEADERS: Dictionary = {
	"energy": "⚡ ЭНЕРГЕТИКА",
	"defense": "🛡 ОБОРОНА",
	"infrastructure": "🔧 ИНФРАСТРУКТУРА",
	"xenoscience": "🧬 КСЕНОНАУКА"
}

const BRANCH_CHAINS: Dictionary = {
	"energy": [&"cable_resonance", &"powerful_reactor", &"cascade_network", &"superconductivity", &"positron_accel_tech"],
	"defense": [&"improved_ammo", &"heavy_caliber", &"resonant_shields", &"planetary_shield_tech", &"aegis_protocol"],
	"infrastructure": [&"expanded_logistics", &"reinforced_pillars", &"deep_drilling", &"deep_drill_tech"],
	"xenoscience": [&"xenology_tier1", &"anomalous_materials", &"xeno_integration"]
}
const GRID_SIZE := Vector2(1360, 576)
const COLUMN_SPACING := 270.0
const ROW_SPACING := 138.0
const FIRST_CARD := Vector2(140, 101)

@onready var rp_label: Label = $MainVBox/HeaderBar/LabelRP
@onready var btn_close: Button = $MainVBox/HeaderBar/BtnClose
@onready var graph_view: Panel = $MainVBox/GraphView
@onready var graph: Node2D = $MainVBox/GraphView/Graph
@onready var tree_map: TreeMap = $MainVBox/GraphView/Graph/TreeMap
@onready var branch_labels: Node2D = $MainVBox/GraphView/Graph/BranchLabels
@onready var detail_label: Label = $MainVBox/FooterBar/DetailLabel
@onready var btn_research_selected: Button = $MainVBox/FooterBar/BtnResearchSelected

var _tech_nodes: Dictionary = {} # StringName -> TechTreeNode
var _selected_tech_id: StringName = &""
var _is_dragging: bool = false
var _last_mouse_pos: Vector2 = Vector2.ZERO
var _drag_distance: float = 0.0
var _cached_research_manager: ResearchManager = null
var _graph_fitted := false
var _graph_view_size := Vector2.ZERO

func _ready() -> void:
	visible = false
	add_theme_stylebox_override("panel", BrutalistTheme.create_panel_style(
		Color(0.06, 0.08, 0.11, 0.94),
		BrutalistTheme.BORDER_AMBER,
		4,
		12
	))

	if btn_close:
		BrutalistTheme.apply_button_styles(btn_close, true)
		btn_close.pressed.connect(_on_close_pressed)

	if btn_research_selected:
		BrutalistTheme.apply_button_styles(btn_research_selected)
		btn_research_selected.pressed.connect(_on_research_selected_pressed)

	graph_view.add_theme_stylebox_override("panel", BrutalistTheme.create_panel_style(
		Color(0.035, 0.052, 0.072), BrutalistTheme.BORDER_DARK, 1, 0
	))
	graph_view.gui_input.connect(_on_graph_gui_input)
	graph_view.resized.connect(_on_graph_resized)

	_connect_events()
	call_deferred("_build_tech_tree")

func _connect_events() -> void:
	if EventBus == null:
		return
	if EventBus.has_signal("tech_tree_opened"):
		EventBus.tech_tree_opened.connect(_on_tech_tree_opened)
	if EventBus.has_signal("tech_tree_loaded"):
		EventBus.tech_tree_loaded.connect(_build_tech_tree)
	if EventBus.has_signal("tech_unlocked"):
		EventBus.tech_unlocked.connect(func(_id): refresh_all_nodes())
	if EventBus.has_signal("research_started"):
		EventBus.research_started.connect(func(_id): refresh_all_nodes())
	if EventBus.has_signal("research_progress_updated"):
		EventBus.research_progress_updated.connect(func(_id, _c, _t): refresh_all_nodes())
	if EventBus.has_signal("research_completed"):
		EventBus.research_completed.connect(func(_id): refresh_all_nodes())
	if EventBus.has_signal("resource_changed"):
		EventBus.resource_changed.connect(_on_resource_changed)
	if EventBus.has_signal("game_mode_changed"):
		EventBus.game_mode_changed.connect(func(_m): refresh_all_nodes())

func _get_research_manager() -> ResearchManager:
	if is_instance_valid(_cached_research_manager):
		return _cached_research_manager
	if is_inside_tree():
		_cached_research_manager = get_tree().root.find_child("ResearchManager", true, false) as ResearchManager
	return _cached_research_manager

func _build_tech_tree() -> void:
	if tree_map == null:
		return
	var rm := _get_research_manager()
	if rm == null:
		return

	for child in tree_map.get_children():
		tree_map.remove_child(child)
		child.queue_free()
	for label in branch_labels.get_children():
		branch_labels.remove_child(label)
		label.queue_free()
	_tech_nodes.clear()

	for row_idx in range(BRANCH_ORDER.size()):
		var branch := BRANCH_ORDER[row_idx]
		var row_origin := FIRST_CARD + Vector2(0, ROW_SPACING * row_idx)
		var heading := Label.new()
		heading.text = BRANCH_HEADERS[branch]
		heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heading.position = row_origin - Vector2(TechTreeNode.CARD_SIZE.x * 0.5, 76)
		heading.add_theme_color_override("font_color", TechTreeNode.BRANCH_COLORS[branch])
		heading.add_theme_font_size_override("font_size", 15)
		branch_labels.add_child(heading)
		var chain: Array = BRANCH_CHAINS.get(branch, [])
		for col_idx in range(chain.size()):
			var tid: StringName = chain[col_idx]
			var tdata: TechData = rm.get_tech(tid)
			if tdata == null:
				continue
			var node := TechTreeNodeScript.new() as TechTreeNode
			node.name = "Node_" + str(tid)
			node.position = row_origin + Vector2(COLUMN_SPACING * col_idx, 0)
			tree_map.add_child(node)
			node.setup_tech(tdata)
			node.node_clicked.connect(_on_tech_node_clicked)
			_tech_nodes[tid] = node

	# 2. Connect prerequisite links via TreeMap.connect_nodes()
	for tid in _tech_nodes.keys():
		var target_node: TechTreeNode = _tech_nodes[tid]
		if target_node.tech_data == null:
			continue
		for prereq_id in target_node.tech_data.prerequisites:
			if _tech_nodes.has(prereq_id):
				var src_node: TechTreeNode = _tech_nodes[prereq_id]
				tree_map.connect_nodes([src_node], target_node)

	tree_map._setup()
	refresh_all_nodes()

func _on_graph_resized() -> void:
	if _graph_fitted:
		graph.position += (graph_view.size - _graph_view_size) * 0.5
	_graph_view_size = graph_view.size

func _fit_graph() -> void:
	_graph_view_size = graph_view.size
	var fit := graph_view.size / GRID_SIZE
	var zoom := clampf(minf(fit.x, fit.y), 0.60, 1.24)
	graph.scale = Vector2.ONE * zoom
	graph.position = ((graph_view.size - GRID_SIZE * zoom) * 0.5).round()
	_graph_fitted = true
	_redraw_cards()

func _redraw_cards() -> void:
	for node: TechTreeNode in _tech_nodes.values():
		node.queue_redraw()

func refresh_all_nodes() -> void:
	var rm := _get_research_manager()
	if is_instance_valid(rp_label):
		var rp := ResourceManager.get_resource("research_points") if ResourceManager else 0
		var cores := ResourceManager.get_resource("entity_cores") if ResourceManager else 0
		rp_label.text = "🔬 ОИ: %d   |   🔮 Ядра: %d" % [rp, cores]

	for tid in _tech_nodes.keys():
		var node: TechTreeNode = _tech_nodes[tid]
		if not is_instance_valid(node) or node.tech_data == null:
			continue
		var st := rm.get_tech_status(tid) if rm else "locked"
		if st == "available" and not rm.can_start_research(tid):
			st = "waiting"
		var cur := GameState.active_research_progress if (GameState and GameState.active_research_id == tid) else 0
		var tot := maxi(1, node.tech_data.ticks_required)
		node.is_selected = (tid == _selected_tech_id)
		node.refresh_visual_state(st, cur, tot)

	_update_detail_footer()

func _update_detail_footer() -> void:
	if not is_instance_valid(detail_label) or not is_instance_valid(btn_research_selected):
		return
	var rm := _get_research_manager()
	if _selected_tech_id == &"" or rm == null:
		detail_label.text = "Выберите технологию. Перетаскивание перемещает дерево, колесо меняет масштаб."
		btn_research_selected.visible = false
		return

	var tech := rm.get_tech(_selected_tech_id)
	if tech == null:
		btn_research_selected.visible = false
		return

	var branch_title: String = BRANCH_HEADERS.get(tech.branch, tech.branch)
	var eff := (" | Эффект: " + tech.effect_description) if tech.effect_description != "" else ""
	var required := "%d тиков" % tech.ticks_required if tech.min_stage <= 4 else "%d ОИ" % tech.ticks_required
	detail_label.text = "%s · %s · %s\n%s%s" % [branch_title, tech.title, required, tech.description, eff]

	btn_research_selected.visible = true
	var status := rm.get_tech_status(_selected_tech_id)
	if status == "unlocked":
		btn_research_selected.text = "✅ ИЗУЧЕНО"
		btn_research_selected.disabled = true
	elif status == "researching":
		btn_research_selected.text = "🔵 ИССЛЕДУЕТСЯ..."
		btn_research_selected.disabled = true
	elif rm.can_start_research(_selected_tech_id):
		btn_research_selected.text = "🔬 ИССЛЕДОВАТЬ"
		btn_research_selected.disabled = false
	else:
		btn_research_selected.text = "🔒 НЕДОСТУПНО"
		btn_research_selected.disabled = true

func get_tech_node(tech_id: StringName) -> TechTreeNode:
	return _tech_nodes.get(tech_id, null)

func get_tech_node_count() -> int:
	return _tech_nodes.size()

func set_panel_open(is_open: bool) -> void:
	visible = is_open
	_is_dragging = false
	if is_open:
		if _tech_nodes.is_empty():
			_build_tech_tree()
		if not _graph_fitted:
			_fit_graph.call_deferred()
		refresh_all_nodes()

func focus_tech(tech_id: StringName) -> void:
	var node := get_tech_node(tech_id)
	if node:
		_selected_tech_id = tech_id
		var center := graph.position + node.position * graph.scale
		var card_size := TechTreeNode.CARD_SIZE * graph.scale
		if _graph_fitted and not Rect2(Vector2.ZERO, graph_view.size).encloses(Rect2(center - card_size * 0.5, card_size)):
			graph.position += graph_view.size * 0.5 - center
		refresh_all_nodes()

func _on_tech_tree_opened(is_open: bool) -> void:
	set_panel_open(is_open)

func _on_close_pressed() -> void:
	if EventBus and EventBus.has_signal("tech_tree_opened"):
		EventBus.tech_tree_opened.emit(false)
	else:
		visible = false

func _on_research_selected_pressed() -> void:
	if _selected_tech_id == &"":
		return
	var rm := _get_research_manager()
	if rm and rm.start_research(_selected_tech_id):
		refresh_all_nodes()

func _on_tech_node_clicked(tech_id: StringName) -> void:
	_selected_tech_id = tech_id
	var rm := _get_research_manager()
	if rm and rm.can_start_research(tech_id):
		rm.start_research(tech_id)
	refresh_all_nodes()

func _on_resource_changed(_res_name: String, _val: int) -> void:
	if visible:
		refresh_all_nodes()

func _on_graph_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			var factor := 1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12
			var zoom := clampf(graph.scale.x * factor, 0.60, 1.60)
			var anchor: Vector2 = (event.position - graph.position) / graph.scale
			graph.scale = Vector2.ONE * zoom
			graph.position = event.position - anchor * zoom
			_redraw_cards()
			graph_view.accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_is_dragging = true
				_last_mouse_pos = event.position
				_drag_distance = 0.0
			else:
				if _is_dragging and _drag_distance < 8.0:
					_handle_tree_click(event.position)
				_is_dragging = false
			graph_view.accept_event()
	elif event is InputEventMouseMotion:
		if _is_dragging:
			var delta: Vector2 = event.position - _last_mouse_pos
			_last_mouse_pos = event.position
			_drag_distance += delta.length()
			graph.position += delta
		else:
			_update_hover(event.position)

func _handle_tree_click(local_pos: Vector2) -> void:
	var world_pt := graph_view.get_global_transform() * local_pos
	for tid in _tech_nodes.keys():
		var node: TechTreeNode = _tech_nodes[tid]
		if is_instance_valid(node) and node.contains_world_point(world_pt):
			node.trigger_click()
			return

func _update_hover(local_pos: Vector2) -> void:
	var world_pt := graph_view.get_global_transform() * local_pos
	for tid in _tech_nodes.keys():
		var node: TechTreeNode = _tech_nodes[tid]
		if is_instance_valid(node):
			var hov := node.contains_world_point(world_pt)
			if node.is_hovered != hov:
				node.is_hovered = hov
				node.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var code = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if code == KEY_ESCAPE:
			_on_close_pressed()
			get_viewport().set_input_as_handled()
