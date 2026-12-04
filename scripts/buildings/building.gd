class_name Building
extends Node2D

signal facade_appearance_changed

var data: BuildingData
var grid_position: Vector2i = Vector2i.ZERO
var z_level: int = 0
var current_hp: int = 100
var max_hp_override: int = 0

var connected_to_power: bool = true:
	set(value):
		if connected_to_power == value:
			return
		connected_to_power = value
		update_operational_state()

var connected_to_supply: bool = true:
	set(value):
		if connected_to_supply == value:
			return
		connected_to_supply = value
		update_operational_state()

var is_operational: bool = true:
	set(value):
		if is_operational == value:
			return
		is_operational = value
		_update_operational_visuals()

var is_understaffed: bool = false:
	set(value):
		if is_understaffed == value:
			return
		is_understaffed = value
		refresh_status_badges()

var has_input_shortage: bool = false:
	set(value):
		if has_input_shortage == value:
			return
		has_input_shortage = value
		refresh_status_badges()

var is_ammo_depleted: bool = false:
	set(value):
		if is_ammo_depleted == value:
			return
		is_ammo_depleted = value
		refresh_status_badges()

var is_brownout_offline: bool = false:
	set(value):
		if is_brownout_offline == value:
			return
		is_brownout_offline = value
		refresh_status_badges()

var is_ion_disrupted: bool = false:
	set(value):
		if is_ion_disrupted == value:
			return
		is_ion_disrupted = value
		refresh_status_badges()

var is_structurally_unsupported: bool = false:
	set(value):
		if is_structurally_unsupported == value:
			return
		is_structurally_unsupported = value
		refresh_status_badges()

var workforce_efficiency: float = 1.0
var is_occlusion_faded: bool = false

var sprite_node: Sprite2D = null
var visual_root: Node2D = null
var orientation_step: int = 0
var _autotile_sprite: Texture2D
@export var hide_base_sprite: bool = false:
	set(value):
		hide_base_sprite = value
		if is_instance_valid(sprite_node):
			sprite_node.visible = not hide_base_sprite

var status_rim_node: Node2D = null
var damage_overlay_node: Node2D = null
var status_badges_node: Node2D = null
var _cached_badge_key: String = ""
var _last_facade_light := -1.0
var facade_repairs := 0
var _cached_issues: Array[Dictionary] = []
static var _shared_rim_material: ShaderMaterial = null

func _ready() -> void:
	if sprite_node == null:
		_setup_sprite()
	if damage_overlay_node == null:
		_setup_damage_overlay()
	if status_rim_node == null:
		_setup_status_rim()
	if status_badges_node == null:
		_setup_status_badges()
	_update_position_from_parent()
	set_process(false)

func get_max_hp() -> int:
	if max_hp_override > 0:
		return max_hp_override
	return data.max_hp if data else 100

func init(p_data: BuildingData, pos: Vector2i, z: int, tml: TileMapLayer = null) -> void:
	data = p_data
	grid_position = pos
	z_level = z
	if data:
		current_hp = get_max_hp()
		if data.network_type == "power_source":
			connected_to_power = true
		elif data.network_type == "supply_source":
			connected_to_supply = true
	_setup_sprite()
	_setup_damage_overlay()
	_setup_status_rim()
	_setup_status_badges()
	if tml:
		update_world_position(tml)
	if data and data.is_connector:
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)
	update_operational_state()

func _get_rotated_base_sprite() -> Texture2D:
	return data.get_orientation_sprite(orientation_step) if data else null

func _setup_sprite() -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		visual_root = get_node_or_null("VisualRoot") as Node2D
		if visual_root == null:
			visual_root = Node2D.new()
			visual_root.name = "VisualRoot"
			visual_root.position = Vector2.ZERO
			visual_root.y_sort_enabled = false
			add_child(visual_root)
	if sprite_node == null:
		sprite_node = Sprite2D.new()
		sprite_node.name = "Sprite2D"
		visual_root.add_child(sprite_node)
	elif sprite_node.get_parent() != visual_root:
		if sprite_node.get_parent():
			sprite_node.get_parent().remove_child(sprite_node)
		visual_root.add_child(sprite_node)
	
	if data and data.sprite:
		BuildingData.set_sprite_art(sprite_node, _get_rotated_base_sprite())
		sprite_node.centered = true
	sprite_node.visible = not hide_base_sprite

func set_autotile_sprite(tex: Texture2D) -> void:
	if not tex or _autotile_sprite == tex:
		return
	_autotile_sprite = tex
	if sprite_node == null:
		_setup_sprite()
	_update_damage_visuals()

func restore_base_sprite() -> void:
	_autotile_sprite = null
	if sprite_node == null:
		_setup_sprite()
	_update_damage_visuals()

func _setup_damage_overlay() -> void:
	if damage_overlay_node == null:
		damage_overlay_node = Node2D.new()
		damage_overlay_node.name = "DamageOverlay"
		damage_overlay_node.z_index = 3
		damage_overlay_node.visible = false
		damage_overlay_node.draw.connect(_on_draw_damage_overlay)
		add_child(damage_overlay_node)

func _on_draw_damage_overlay() -> void:
	if not is_instance_valid(damage_overlay_node) or not data:
		return
	var max_hp = max(1, get_max_hp())
	var ratio = float(current_hp) / float(max_hp)
	var size = data.tile_size
	var sx = float(size.x)
	var sy = float(size.y)
	var top = Vector2((sy - sx) * 32.0, -(sx + sy) * 16.0)
	var right = Vector2((sx + sy) * 32.0, (sx - sy) * 16.0)
	var bottom = Vector2((sx - sy) * 32.0, (sx + sy) * 16.0)
	var left = Vector2(-(sx + sy) * 32.0, -(sx - sy) * 16.0)

	if current_hp <= 0:
		# Ruined state (0 HP): dark debris bed + crossed twisted beams
		var rubble = PackedVector2Array([top * 0.85, right * 0.85, bottom * 0.85, left * 0.85])
		damage_overlay_node.draw_colored_polygon(rubble, Color(0.12, 0.11, 0.10, 0.72))
		damage_overlay_node.draw_line(left * 0.72, right * 0.72, Color(0.85, 0.30, 0.20, 0.90), 3.0, true)
		damage_overlay_node.draw_line(top * 0.72, bottom * 0.72, Color(0.85, 0.30, 0.20, 0.90), 3.0, true)
		damage_overlay_node.draw_line(left * 0.45 + Vector2(0, -14), right * 0.40 + Vector2(0, -4), Color(0.35, 0.38, 0.42, 0.95), 4.0, true)
	elif ratio < 0.5:
		# Heavily damaged (< 50% HP): soot cracks and hazard sparks
		damage_overlay_node.draw_line(Vector2(-14, -18), Vector2(4, -6), Color(0.10, 0.08, 0.08, 0.85), 2.5, true)
		damage_overlay_node.draw_line(Vector2(4, -6), Vector2(-6, 6), Color(0.10, 0.08, 0.08, 0.85), 2.0, true)
		damage_overlay_node.draw_line(Vector2(4, -6), Vector2(18, 2), Color(0.96, 0.62, 0.07, 0.85), 2.0, true)
		damage_overlay_node.draw_circle(Vector2(0, -14), 3.5, Color(0.96, 0.48, 0.08, 0.85))

func _setup_status_rim() -> void:
	if _shared_rim_material == null:
		var rim_shader = load("res://shaders/status_rim_pulse.gdshader") as Shader
		if rim_shader:
			_shared_rim_material = ShaderMaterial.new()
			_shared_rim_material.shader = rim_shader
	if status_rim_node == null:
		status_rim_node = Node2D.new()
		status_rim_node.name = "StatusRim"
		status_rim_node.z_index = 2
		if _shared_rim_material:
			status_rim_node.material = _shared_rim_material
		status_rim_node.draw.connect(_on_draw_status_rim)
		add_child(status_rim_node)
	_update_operational_visuals()

func _on_draw_status_rim() -> void:
	if not status_rim_node or not is_instance_valid(status_rim_node):
		return
	var size = data.tile_size if data else Vector2i(1, 1)
	var sx = float(size.x)
	var sy = float(size.y)
	
	# Isometric diamond vertices matching grid footprint centered at (0, 0)
	var top = Vector2((sy - sx) * 32.0, -(sx + sy) * 16.0)
	var right = Vector2((sx + sy) * 32.0, (sx - sy) * 16.0)
	var bottom = Vector2((sx - sy) * 32.0, (sx + sy) * 16.0)
	var left = Vector2(-(sx + sy) * 32.0, -(sx - sy) * 16.0)
	var points = PackedVector2Array([top, right, bottom, left, top])
	
	# Static double neon outline; pulsing alpha is driven by shared GPU shader
	status_rim_node.draw_polyline(points, Color(1.0, 0.1, 0.1, 0.65), 4.0, true)
	status_rim_node.draw_polyline(points, Color(1.0, 0.25, 0.25, 1.0), 2.0, true)

func update_world_position(tml: TileMapLayer) -> void:
	if not tml:
		return
	var size = data.tile_size if data else Vector2i(1, 1)
	var origin_local = tml.map_to_local(grid_position)
	var end_local = tml.map_to_local(grid_position + size - Vector2i(1, 1))
	position = (origin_local + end_local) * 0.5
	
	if sprite_node and sprite_node.texture:
		# Стандартизированная формула идеального попадания основания здания на ромб сетки:
		# Нижняя вершина ромба основания находится на tex_h - 3 (с сохранением 2px антиалиасинга)
		var base_y_offset = (size.x + size.y) * 16.0 + 3.0
		if data and "base_offset_y" in data:
			base_y_offset += data.base_offset_y
		BuildingData.align_sprite_base(sprite_node, base_y_offset)
	refresh_status_badges()

func _update_position_from_parent() -> void:
	var p = get_parent()
	if p is TileMapLayer:
		update_world_position(p)
	elif p and p.get_parent() is TileMapLayer:
		update_world_position(p.get_parent())

func set_occlusion_fade(faded: bool) -> void:
	if is_occlusion_faded == faded:
		return
	is_occlusion_faded = faded
	if is_instance_valid(visual_root):
		visual_root.modulate.a = 0.35 if faded else 1.0

func _setup_status_badges() -> void:
	if status_badges_node == null:
		status_badges_node = Node2D.new()
		status_badges_node.name = "StatusBadges"
		status_badges_node.z_index = 6
		status_badges_node.visible = false
		status_badges_node.draw.connect(_on_draw_status_badges)
		add_child(status_badges_node)

func get_status_issues() -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	if data == null:
		return issues

	var is_conn := data.is_connector
	if current_hp <= 0:
		issues.append({
			"id": "ruined",
			"icon": "☠",
			"label": "РАЗРУШЕНО",
			"bg": Color(0.18, 0.06, 0.06, 0.92),
			"border": Color(0.95, 0.22, 0.22, 1.0),
			"fg": Color(1.0, 0.55, 0.55, 1.0)
		})
		return issues

	if is_conn:
		if float(current_hp) / float(maxi(1, get_max_hp())) < 0.5:
			issues.append({
				"id": "damaged",
				"icon": "🔧",
				"label": "ПОВРЕЖДЕНО",
				"bg": Color(0.16, 0.12, 0.05, 0.90),
				"border": Color(0.96, 0.62, 0.08, 1.0),
				"fg": Color(1.0, 0.85, 0.45, 1.0)
			})
		return issues

	var combat_locked := GameState != null and GameState.has_method("is_blocked_by_combat_mode") and GameState.is_blocked_by_combat_mode(data)
	if combat_locked:
		issues.append({
			"id": "combat_lock",
			"icon": "⏸",
			"label": "БОЕВОЙ ПЕРЕБРОС",
			"bg": Color(0.08, 0.14, 0.18, 0.92),
			"border": Color(0.35, 0.85, 1.0, 1.0),
			"fg": Color(0.75, 0.95, 1.0, 1.0)
		})

	var needs_power := data.network_type != "power_source" and (data.energy_consumption > 0 or data.network_type in ["power_consumer", "supply_consumer", "supply_source"])
	if needs_power and not connected_to_power:
		if is_ion_disrupted:
			issues.append({
				"id": "ion_storm",
				"icon": "🌩",
				"label": "ИОННЫЙ ШТОРМ",
				"bg": Color(0.12, 0.09, 0.20, 0.94),
				"border": Color(0.65, 0.55, 1.0, 1.0),
				"fg": Color(0.85, 0.82, 1.0, 1.0)
			})
		else:
			issues.append({
				"id": "no_power",
				"icon": "⚡",
				"label": "НЕТ ЭНЕРГИИ",
				"bg": Color(0.20, 0.07, 0.06, 0.94),
				"border": Color(0.98, 0.30, 0.22, 1.0),
				"fg": Color(1.0, 0.82, 0.30, 1.0)
			})
	elif is_brownout_offline and not combat_locked:
		issues.append({
			"id": "brownout",
			"icon": "⚡!",
			"label": "ДЕФИЦИТ МВт",
			"bg": Color(0.20, 0.10, 0.05, 0.94),
			"border": Color(0.98, 0.50, 0.14, 1.0),
			"fg": Color(1.0, 0.72, 0.32, 1.0)
		})

	if data.network_type == "supply_consumer" and not connected_to_supply:
		issues.append({
			"id": "no_supply",
			"icon": "📦",
			"label": "НЕТ ЛОГИСТИКИ",
			"bg": Color(0.18, 0.11, 0.04, 0.94),
			"border": Color(0.96, 0.62, 0.08, 1.0),
			"fg": Color(1.0, 0.82, 0.45, 1.0)
		})
	elif has_input_shortage and not combat_locked and connected_to_power and connected_to_supply:
		issues.append({
			"id": "input_shortage",
			"icon": "⛏!",
			"label": "НЕТ СЫРЬЯ",
			"bg": Color(0.18, 0.10, 0.05, 0.94),
			"border": Color(0.95, 0.52, 0.12, 1.0),
			"fg": Color(1.0, 0.76, 0.40, 1.0)
		})

	if is_understaffed and not combat_locked:
		issues.append({
			"id": "workers",
			"icon": "👷",
			"label": "НЕХВАТКА КАДРОВ",
			"bg": Color(0.17, 0.14, 0.04, 0.94),
			"border": Color(0.96, 0.82, 0.22, 1.0),
			"fg": Color(1.0, 0.92, 0.45, 1.0)
		})

	if is_ammo_depleted:
		issues.append({
			"id": "no_ammo",
			"icon": "🪖",
			"label": "НЕТ ПАТРОНОВ",
			"bg": Color(0.20, 0.06, 0.07, 0.94),
			"border": Color(0.95, 0.26, 0.26, 1.0),
			"fg": Color(1.0, 0.70, 0.65, 1.0)
		})

	if is_structurally_unsupported:
		issues.append({
			"id": "unsupported",
			"icon": "⚠",
			"label": "НЕТ ОПОРЫ",
			"bg": Color(0.20, 0.09, 0.04, 0.94),
			"border": Color(1.0, 0.42, 0.16, 1.0),
			"fg": Color(1.0, 0.75, 0.35, 1.0)
		})

	if float(current_hp) / float(maxi(1, get_max_hp())) < 0.5:
		issues.append({
			"id": "damaged",
			"icon": "🔧",
			"label": "ПОВРЕЖДЕНО",
			"bg": Color(0.16, 0.12, 0.05, 0.90),
			"border": Color(0.96, 0.62, 0.08, 1.0),
			"fg": Color(1.0, 0.85, 0.45, 1.0)
		})

	return issues

func get_facade_light() -> float:
	if current_hp <= 0 or not connected_to_power or is_brownout_offline or is_ion_disrupted:
		return 0.0
	if current_hp * 2 < get_max_hp():
		return 0.5
	return 1.0

func record_facade_repair(amount: int) -> void:
	if facade_repairs >= 3 or amount <= 0:
		return
	var critical_hp := ceili(get_max_hp() * 0.5)
	if current_hp - amount < critical_hp and current_hp >= critical_hp:
		facade_repairs += 1
		facade_appearance_changed.emit()

func refresh_status_badges() -> void:
	var light := get_facade_light()
	if light != _last_facade_light:
		_last_facade_light = light
		facade_appearance_changed.emit()
	if not is_instance_valid(status_badges_node):
		return
	var issues := get_status_issues()
	_cached_issues = issues
	var keys: PackedStringArray = []
	for item in issues:
		keys.append(str(item["id"]))
	var next_key := "|".join(keys)
	var was_visible := status_badges_node.visible
	var should_show := not issues.is_empty()
	status_badges_node.visible = should_show
	if next_key != _cached_badge_key or (should_show and not was_visible):
		_cached_badge_key = next_key
		if should_show:
			status_badges_node.queue_redraw()

func _on_draw_status_badges() -> void:
	if not is_instance_valid(status_badges_node) or _cached_issues.is_empty():
		return
	var font := ThemeDB.fallback_font
	var sz := data.tile_size if data else Vector2i(1, 1)
	var base_y := -42.0 - float(sz.x + sz.y) * 9.0
	if is_instance_valid(sprite_node) and sprite_node.texture:
		var sprite_top := sprite_node.get_rect().position.y * sprite_node.scale.y
		base_y = clampf(sprite_top + 6.0, -92.0, -34.0)

	var shown_count := mini(_cached_issues.size(), 3)
	var pill_w := 24.0
	var pill_h := 20.0
	var gap := 4.0
	var extra_overflow := _cached_issues.size() > 3
	var total_pills := shown_count + (1 if extra_overflow else 0)
	var total_w := float(total_pills) * pill_w + float(maxi(0, total_pills - 1)) * gap
	var start_x := -total_w * 0.5

	for i in range(shown_count):
		var issue: Dictionary = _cached_issues[i]
		var rx := start_x + float(i) * (pill_w + gap)
		var rect := Rect2(rx, base_y - pill_h, pill_w, pill_h)
		# Drop shadow
		status_badges_node.draw_rect(Rect2(rx + 1.0, rect.position.y + 1.5, pill_w, pill_h), Color(0, 0, 0, 0.65), true)
		# Pill background + crisp border
		status_badges_node.draw_rect(rect, issue["bg"], true)
		status_badges_node.draw_rect(rect, issue["border"], false, 1.5)
		# CS2-style bottom pointer pin
		var pin_cx := rx + pill_w * 0.5
		var pin_top := base_y - 0.5
		var tri := PackedVector2Array([
			Vector2(pin_cx - 3.5, pin_top),
			Vector2(pin_cx + 3.5, pin_top),
			Vector2(pin_cx, pin_top + 4.5)
		])
		status_badges_node.draw_colored_polygon(tri, issue["border"])
		if font:
			var icon_str := str(issue["icon"])
			var ts := font.get_string_size(icon_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
			var text_pos := Vector2(rx + (pill_w - ts.x) * 0.5, base_y - 5.0)
			status_badges_node.draw_string(font, text_pos, icon_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, issue["fg"])

	if extra_overflow:
		var rx := start_x + float(shown_count) * (pill_w + gap)
		var rect := Rect2(rx, base_y - pill_h, pill_w, pill_h)
		status_badges_node.draw_rect(rect, Color(0.10, 0.12, 0.16, 0.92), true)
		status_badges_node.draw_rect(rect, Color(0.75, 0.80, 0.88, 0.90), false, 1.5)
		if font:
			var more_str := "+%d" % (_cached_issues.size() - shown_count)
			var ts := font.get_string_size(more_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
			status_badges_node.draw_string(font, Vector2(rx + (pill_w - ts.x) * 0.5, base_y - 6.0), more_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.97, 1.0, 1.0))

func get_efficiency() -> float:
	if current_hp <= 0:
		return 0.0
	var max_hp = max(1, get_max_hp())
	var ratio = float(current_hp) / float(max_hp)
	var hp_eff := 1.0 if ratio >= 0.5 else clampf(0.4 + 0.6 * (ratio / 0.5), 0.4, 1.0)
	var staff_eff := workforce_efficiency if (is_understaffed and workforce_efficiency < 1.0) else 1.0
	return hp_eff * staff_eff

func update_operational_state() -> void:
	var op = (current_hp > 0)
	if data:
		if data.network_type == "power_source":
			# Power sources are always powered
			pass
		elif data.is_connector:
			# Connectors only depend on HP
			pass
		else:
			if data.energy_consumption > 0 or data.network_type in ["power_consumer", "supply_consumer", "supply_source"]:
				if not connected_to_power:
					op = false
					is_brownout_offline = false
			if data.network_type == "supply_consumer":
				if not connected_to_supply:
					op = false
			if GameState and GameState.has_method("is_blocked_by_combat_mode") and GameState.is_blocked_by_combat_mode(data):
				op = false
	var op_changed = (is_operational != op)
	is_operational = op
	if not op_changed:
		_update_operational_visuals()

func _update_damage_visuals() -> void:
	var max_hp = max(1, get_max_hp())
	var ratio = float(current_hp) / float(max_hp)
	if is_instance_valid(sprite_node) and data:
		var art := _autotile_sprite if _autotile_sprite else _get_rotated_base_sprite()
		var tint := Color.WHITE
		if current_hp <= 0:
			if data.ruined_sprite:
				art = data.ruined_sprite
			else:
				tint = Color(0.32, 0.30, 0.28, 0.85)
		elif ratio < 0.5:
			if data.damaged_sprite:
				art = data.damaged_sprite
			else:
				tint = Color(0.65, 0.60, 0.58)
		if BuildingData.set_sprite_art(sprite_node, art):
			_update_position_from_parent()
		sprite_node.modulate = tint
	if is_instance_valid(damage_overlay_node):
		damage_overlay_node.visible = (current_hp <= 0 or ratio < 0.5)
		if damage_overlay_node.visible:
			damage_overlay_node.queue_redraw()

func _update_operational_visuals() -> void:
	_update_damage_visuals()
	
	if status_rim_node and is_instance_valid(status_rim_node):
		var is_conn = (data != null and data.is_connector)
		var should_show = (not is_operational) and (not is_conn) and (current_hp > 0)
		status_rim_node.visible = should_show
		set_process(false)
		if should_show:
			status_rim_node.queue_redraw()
	else:
		set_process(false)
	refresh_status_badges()

func take_damage(amount: int) -> void:
	var was_alive := current_hp > 0
	current_hp = max(0, current_hp - amount)
	update_operational_state()
	if EventBus and EventBus.has_signal("building_damaged"):
		EventBus.building_damaged.emit(self, amount, current_hp)
	if was_alive and current_hp <= 0 and data and data.id == &"command_center":
		if EventBus and EventBus.has_signal("command_center_destroyed"):
			EventBus.command_center_destroyed.emit()

func get_refund() -> Dictionary:
	if not data:
		return {"ore": 0, "materials": 0}
	var rate = 0.25 if current_hp <= 0 else 0.5
	return {
		"ore": int(data.cost_ore * rate),
		"materials": int(data.cost_materials * rate)
	}
