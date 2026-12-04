class_name TechTreeNode
extends TreeMapNode

signal node_clicked(tech_id: StringName)

const CARD_SIZE := Vector2(234, 98)

const BRANCH_COLORS: Dictionary = {
	"energy": Color(0.96, 0.80, 0.22, 1.0),
	"defense": Color(0.94, 0.32, 0.30, 1.0),
	"infrastructure": Color(0.68, 0.74, 0.82, 1.0),
	"xenoscience": Color(0.76, 0.44, 0.98, 1.0)
}

@export var tech_id: StringName = &""

var tech_data: TechData = null
var status: String = "locked" # "locked" | "waiting" | "available" | "researching" | "unlocked"
var progress_current: int = 0
var progress_total: int = 1
var is_hovered: bool = false
var is_selected: bool = false

func setup_tech(data: TechData) -> void:
	tech_data = data
	if tech_data:
		tech_id = tech_data.id
		progress_total = maxi(1, tech_data.ticks_required)
	refresh_visual_state()

func refresh_visual_state(p_status: String = "", cur_prog: int = 0, total_prog: int = 1) -> void:
	if p_status != "":
		status = p_status
	progress_current = cur_prog
	progress_total = maxi(1, total_prog)

	match status:
		"unlocked":
			line_color = Color(0.32, 0.88, 0.50, 0.95)
			arrow_color = Color(0.38, 0.95, 0.56, 1.0)
		"researching":
			line_color = Color(0.30, 0.82, 1.0, 0.95)
			arrow_color = Color(0.40, 0.88, 1.0, 1.0)
		"available":
			line_color = Color(0.95, 0.78, 0.28, 0.85)
			arrow_color = Color(0.98, 0.82, 0.32, 0.95)
		_:
			line_color = Color(0.38, 0.42, 0.48, 0.70)
			arrow_color = Color(0.45, 0.50, 0.56, 0.75)
	queue_redraw()

func get_card_rect() -> Rect2:
	return Rect2(-CARD_SIZE * 0.5, CARD_SIZE)

func contains_world_point(world_pt: Vector2) -> bool:
	var local_pt := to_local(world_pt)
	return get_card_rect().has_point(local_pt)

func trigger_click() -> void:
	node_clicked.emit(tech_id)

func _draw_connection() -> void:
	draw_set_transform(Vector2.ZERO, 0.0)
	for output_idx: int in outputs:
		var target := get_parent().get_child(output_idx) as TechTreeNode
		var start := Vector2(CARD_SIZE.x * 0.5, 0)
		var end := target.position - position - start
		draw_line(start, end, line_color, parent_line_thickness, true)
		var tip := end - Vector2(3, 0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-7, -4), tip + Vector2(-7, 4)]), arrow_color)

func _draw_card_text(font: Font, baseline: Vector2, value: String, width: float, point_size: int, color: Color) -> void:
	# Rasterize glyphs at the graph's displayed size instead of scaling a bitmap of the text.
	var graph_zoom := get_global_transform().get_scale().x
	var font_size := roundi(point_size * graph_zoom)
	var text_width := width * graph_zoom
	while font_size > roundi(14 * graph_zoom) and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > text_width:
		font_size -= 1
	draw_set_transform(baseline, 0.0, Vector2.ONE / graph_zoom)
	draw_string(font, Vector2.ZERO, value, HORIZONTAL_ALIGNMENT_LEFT, text_width, font_size, color)
	draw_set_transform(Vector2.ZERO, 0.0)

func _draw_node() -> void:
	draw_set_transform(Vector2.ZERO, 0.0)
	var rect := get_card_rect()
	var branch := tech_data.branch if tech_data else "infrastructure"
	var branch_col: Color = BRANCH_COLORS.get(branch, Color(0.68, 0.74, 0.82, 1.0))

	var bg_col: Color
	var border_col: Color
	var border_w: float = 2.0
	var status_text: String
	var status_col: Color

	match status:
		"unlocked":
			bg_col = Color(0.08, 0.17, 0.12, 0.96)
			border_col = Color(0.30, 0.92, 0.52, 1.0)
			border_w = 2.5
			status_text = "Изучено"
			status_col = Color(0.40, 0.95, 0.58, 1.0)
		"researching":
			bg_col = Color(0.08, 0.15, 0.22, 0.96)
			border_col = Color(0.30, 0.86, 1.0, 1.0)
			border_w = 2.5
			status_text = "В процессе · %d / %d" % [progress_current, progress_total]
			status_col = Color(0.42, 0.90, 1.0, 1.0)
		"available":
			bg_col = Color(0.13, 0.14, 0.18, 0.96)
			border_col = Color(0.98, 0.80, 0.25, 1.0)
			border_w = 2.5
			status_text = "Доступно"
			status_col = Color(0.98, 0.84, 0.34, 1.0)
		"waiting":
			bg_col = Color(0.11, 0.12, 0.15)
			border_col = Color(0.54, 0.46, 0.30)
			status_text = "Ожидает запуска"
			status_col = Color(0.83, 0.73, 0.53)
		_:
			bg_col = Color(0.10, 0.11, 0.13, 0.90)
			border_col = Color(0.34, 0.38, 0.44, 0.85)
			status_text = "Заблокировано"
			status_col = Color(0.66, 0.71, 0.78)

	if is_hovered or is_selected:
		border_col = border_col.lightened(0.25)
		border_w += 1.0

	# Drop shadow
	draw_rect(Rect2(rect.position + Vector2(3, 3), rect.size), Color(0, 0, 0, 0.55), true)
	# Card fill
	draw_rect(rect, bg_col, true)
	# Left branch stripe
	draw_rect(Rect2(rect.position, Vector2(6.0, rect.size.y)), branch_col, true)
	# Card border
	draw_rect(rect, border_col, false, border_w)

	var font := ThemeDB.fallback_font
	if font == null or tech_data == null:
		return

	var x0 := rect.position.x + 12.0
	var max_w := rect.size.x - 18.0

	var title_col := Color(0.94, 0.97, 1.0) if status != "locked" else Color(0.79, 0.83, 0.88)
	_draw_card_text(font, Vector2(x0, rect.position.y + 26), tech_data.title, max_w, 18, title_col)

	# Line 2: Cost summary
	var cost_parts: PackedStringArray = []
	if tech_data.cost_ore > 0:
		cost_parts.append("%d руды" % tech_data.cost_ore)
	if tech_data.cost_materials > 0:
		cost_parts.append("%d мат." % tech_data.cost_materials)
	if tech_data.cost_entity_cores > 0:
		cost_parts.append("%d ядер" % tech_data.cost_entity_cores)
	var cost_str := " · ".join(cost_parts)
	_draw_card_text(font, Vector2(x0, rect.position.y + 49), cost_str, max_w, 14, Color(0.79, 0.80, 0.82))

	# Line 3: Status label
	_draw_card_text(font, Vector2(x0, rect.position.y + 73), status_text, max_w, 14, status_col)

	# Line 4: Progress bar (when researching or unlocked)
	var bar_rect := Rect2(x0, rect.position.y + 82, max_w, 5)
	draw_rect(bar_rect, Color(0.05, 0.06, 0.08, 0.95), true)
	var ratio := 0.0
	if status == "unlocked":
		ratio = 1.0
	elif status == "researching":
		ratio = clampf(float(progress_current) / float(maxi(1, progress_total)), 0.0, 1.0)
	if ratio > 0.0:
		var fill_col := Color(0.28, 0.88, 0.50, 1.0) if status == "unlocked" else Color(0.28, 0.82, 1.0, 1.0)
		draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * ratio, bar_rect.size.y)), fill_col, true)
	draw_rect(bar_rect, Color(0.32, 0.38, 0.46, 0.8), false, 1.0)
