class_name WorkforceGauge
extends HBoxContainer

const BrutalistTheme = preload("res://ui/brutalist_theme.gd")

const COLOR_UNEMPLOYMENT := Color(0.28, 0.74, 0.96, 1.0)
const COLOR_OPTIMAL := Color(0.22, 0.88, 0.45, 1.0)
const COLOR_OVERLOAD := Color(0.96, 0.28, 0.24, 1.0)

var title_label: Label = null
var _bar_canvas: Control = null
var status_label: Label = null

var _stats: Dictionary = {
	"available": 10,
	"required": 0,
	"assigned": 0,
	"ratio": 0.0,
	"zone": "unemployment"
}
var _is_compact: bool = false

func _ready() -> void:
	add_theme_constant_override("separation", 6)
	alignment = BoxContainer.ALIGNMENT_BEGIN

	title_label = Label.new()
	title_label.name = "LabelWorkforceTitle"
	title_label.text = "👷 ЗАНЯТОСТЬ:"
	title_label.add_theme_font_size_override("font_size", 11)
	title_label.add_theme_color_override("font_color", BrutalistTheme.TEXT_MUTED)
	add_child(title_label)

	_bar_canvas = Control.new()
	_bar_canvas.name = "WorkforceBarCanvas"
	_bar_canvas.custom_minimum_size = Vector2(150, 14)
	_bar_canvas.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_canvas.draw.connect(_on_draw_bar)
	add_child(_bar_canvas)

	status_label = Label.new()
	status_label.name = "LabelWorkforceStatus"
	status_label.text = "0/10 (Безработица)"
	status_label.add_theme_font_size_override("font_size", 11)
	status_label.add_theme_color_override("font_color", COLOR_UNEMPLOYMENT)
	add_child(status_label)

	mouse_filter = Control.MOUSE_FILTER_PASS
	_refresh_labels()

func set_compact_mode(compact: bool) -> void:
	_is_compact = compact
	if is_instance_valid(_bar_canvas):
		_bar_canvas.custom_minimum_size = Vector2(104, 12) if compact else Vector2(150, 14)
	var fz := 10 if compact else 11
	if is_instance_valid(title_label):
		title_label.text = "👷 КАДРЫ:" if compact else "👷 ЗАНЯТОСТЬ:"
		title_label.add_theme_font_size_override("font_size", fz)
	if is_instance_valid(status_label):
		status_label.add_theme_font_size_override("font_size", fz)
	_refresh_labels()

func update_stats(stats: Dictionary) -> void:
	_stats = stats.duplicate()
	_refresh_labels()
	if is_instance_valid(_bar_canvas):
		_bar_canvas.queue_redraw()

func get_zone() -> String:
	return str(_stats.get("zone", "unemployment"))

func get_stats() -> Dictionary:
	return _stats.duplicate()

func _refresh_labels() -> void:
	var avail := int(_stats.get("available", 10))
	var req := int(_stats.get("required", 0))
	var ratio := float(_stats.get("ratio", 0.0))
	var zone := str(_stats.get("zone", "unemployment"))
	var pct := int(round(ratio * 100.0))

	var zone_text := "Безработица"
	var col := COLOR_UNEMPLOYMENT
	if zone == "optimal":
		zone_text = "Зелёная зона" if not _is_compact else "Норма"
		col = COLOR_OPTIMAL
	elif zone == "overload":
		zone_text = "Перегруженность" if not _is_compact else "Перегруз!"
		col = COLOR_OVERLOAD

	if is_instance_valid(status_label):
		status_label.text = "%d/%d (%d%% — %s)" % [req, avail, pct, zone_text]
		status_label.add_theme_color_override("font_color", col)

	tooltip_text = (
		"Шкала занятости колонии: %d / %d (%d%%)\n"
		+ "Текущая зона: %s\n"
		+ "• < 70%%: Безработица (есть свободные кадры)\n"
		+ "• 70%%–100%%: Зелёная зона (оптимальная загрузка)\n"
		+ "• > 100%%: Перегруженность (дефицит кадров снижает КПД нижнеприоритетных зданий; стройте Жилые блоки)"
	) % [req, avail, pct, zone_text]

func _on_draw_bar() -> void:
	if not is_instance_valid(_bar_canvas):
		return
	var sz := _bar_canvas.size
	if sz.x <= 4.0 or sz.y <= 4.0:
		return

	var max_scale := 1.5
	var x_green_start := sz.x * (0.70 / max_scale)
	var x_over_start := sz.x * (1.00 / max_scale)

	# 3-zone semantic tracks: Unemployment | Green Zone | Overload
	_bar_canvas.draw_rect(Rect2(0.0, 0.0, x_green_start, sz.y), Color(0.08, 0.14, 0.20, 0.95), true)
	_bar_canvas.draw_rect(Rect2(x_green_start, 0.0, x_over_start - x_green_start, sz.y), Color(0.06, 0.18, 0.10, 0.95), true)
	_bar_canvas.draw_rect(Rect2(x_over_start, 0.0, sz.x - x_over_start, sz.y), Color(0.22, 0.07, 0.07, 0.95), true)

	# Active fill up to ratio (clamped at 150%)
	var ratio := float(_stats.get("ratio", 0.0))
	var clamped := clampf(ratio, 0.0, max_scale)
	var fill_w := sz.x * (clamped / max_scale)
	var zone := get_zone()
	var fill_col := COLOR_UNEMPLOYMENT
	if zone == "optimal":
		fill_col = COLOR_OPTIMAL
	elif zone == "overload":
		fill_col = COLOR_OVERLOAD

	if fill_w > 1.0:
		_bar_canvas.draw_rect(Rect2(1.0, 2.0, maxf(0.0, fill_w - 1.0), sz.y - 4.0), fill_col, true)
		# Crisp needle tip
		_bar_canvas.draw_line(Vector2(fill_w, 0.0), Vector2(fill_w, sz.y), Color(0.96, 0.98, 1.0, 0.95), 2.0)

	# Zone threshold dividers (70% & 100%)
	_bar_canvas.draw_line(Vector2(x_green_start, 0.0), Vector2(x_green_start, sz.y), Color(0.55, 0.85, 0.65, 0.75), 1.5)
	_bar_canvas.draw_line(Vector2(x_over_start, 0.0), Vector2(x_over_start, sz.y), Color(0.95, 0.55, 0.45, 0.85), 1.5)
	# Outer frame
	_bar_canvas.draw_rect(Rect2(0.0, 0.0, sz.x, sz.y), BrutalistTheme.BORDER_DARK, false, 1.5)
