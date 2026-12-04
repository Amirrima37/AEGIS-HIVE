class_name BuildingPlacer
extends Node2D

enum Mode { IDLE, BUILDING, DEMOLISHING, CABLING }

@export var building_manager: BuildingManager = null
@export var layer_manager: Node = null

var current_mode: Mode = Mode.IDLE
var current_building_data: BuildingData = null
var current_grid_pos: Vector2i = Vector2i.ZERO
var can_place_current: bool = false

var _ghost_node: Node2D = null
var _ghost_sprite: Sprite2D = null
var _highlighted_building: Building = null
var _is_cabling_mouse_down: bool = false
var _last_cabled_pos: Vector2i = Vector2i(999999, 999999)
var _orientation_step: int = 0

func _ready() -> void:
	z_index = 95
	_setup_ghost()
	_find_dependencies()
	
	if EventBus:
		EventBus.build_mode_entered.connect(_on_build_mode_entered)
		EventBus.build_mode_exited.connect(_on_build_mode_exited)
		EventBus.demolish_mode_entered.connect(_on_demolish_mode_entered)
		EventBus.demolish_mode_exited.connect(_on_demolish_mode_exited)
		if EventBus.has_signal("cable_mode_entered"):
			EventBus.cable_mode_entered.connect(_on_cable_mode_entered)
		if EventBus.has_signal("cable_mode_exited"):
			EventBus.cable_mode_exited.connect(_on_cable_mode_exited)
		if EventBus.has_signal("game_mode_changed"):
			EventBus.game_mode_changed.connect(_on_game_mode_changed)
		if EventBus.has_signal("active_layer_changed"):
			EventBus.active_layer_changed.connect(func(_l):
				_clear_demolish_highlight()
				queue_redraw()
			)
		if EventBus.has_signal("layer_created"):
			EventBus.layer_created.connect(func(_l): queue_redraw())
		if EventBus.has_signal("building_placed"):
			EventBus.building_placed.connect(func(_b): queue_redraw())
		if EventBus.has_signal("building_removed"):
			EventBus.building_removed.connect(func(_b): queue_redraw())

func _setup_ghost() -> void:
	_ghost_node = Node2D.new()
	_ghost_node.name = "GhostPreview"
	_ghost_node.visible = false
	_ghost_node.z_index = 5
	add_child(_ghost_node)
	
	_ghost_sprite = Sprite2D.new()
	_ghost_sprite.name = "GhostSprite"
	_ghost_sprite.centered = true
	_ghost_node.add_child(_ghost_sprite)

func _find_dependencies() -> void:
	if building_manager == null or not is_instance_valid(building_manager):
		if is_inside_tree():
			building_manager = get_tree().root.find_child("BuildingManager", true, false)
			
	if layer_manager == null or not is_instance_valid(layer_manager):
		if is_inside_tree():
			layer_manager = get_tree().root.find_child("LayerManager", true, false)

func _get_active_tile_map_layer() -> TileMapLayer:
	_find_dependencies()
	if layer_manager and "layers" in layer_manager:
		var z = GameState.current_layer
		if layer_manager.layers.has(z):
			return layer_manager.layers[z].tile_map_layer
	return null

func _unhandled_input(event: InputEvent) -> void:
	if current_mode == Mode.IDLE:
		return
		
	# Exit mode on ESC or rotate on R
	if event.is_action_pressed("cancel_build", false, true):
		_cancel_current_mode()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("rotate_build", true, true):
		if (current_mode == Mode.BUILDING or current_mode == Mode.CABLING) and current_building_data and current_building_data.supports_rotation:
			_orientation_step = (_orientation_step + 1) % 4
			_update_ghost_rotation()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_cancel_current_mode()
			get_viewport().set_input_as_handled()
			return
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if current_mode == Mode.BUILDING:
					_handle_build_click()
					get_viewport().set_input_as_handled()
				elif current_mode == Mode.CABLING:
					_is_cabling_mouse_down = true
					_last_cabled_pos = current_grid_pos
					_handle_cable_click()
					get_viewport().set_input_as_handled()
				elif current_mode == Mode.DEMOLISHING:
					_handle_demolish_click()
					get_viewport().set_input_as_handled()
			else: # Released
				if current_mode == Mode.CABLING:
					_is_cabling_mouse_down = false
					_last_cabled_pos = Vector2i(999999, 999999)

func _process(_delta: float) -> void:
	if current_mode == Mode.IDLE:
		return
	if is_inside_tree() and get_viewport() and get_viewport().gui_get_hovered_control() != null:
		if _ghost_node:
			_ghost_node.visible = false
		_clear_demolish_highlight()
		_is_cabling_mouse_down = false
		return
	if current_mode == Mode.BUILDING or current_mode == Mode.CABLING:
		_update_ghost_cursor()
		if current_mode == Mode.CABLING and _is_cabling_mouse_down:
			if current_grid_pos != _last_cabled_pos and can_place_current:
				_last_cabled_pos = current_grid_pos
				_handle_cable_click()
	elif current_mode == Mode.DEMOLISHING:
		_update_demolish_cursor()

func _update_ghost_cursor() -> void:
	if current_building_data == null:
		return
		
	var tml = _get_active_tile_map_layer()
	if tml == null:
		_ghost_node.visible = false
		return
		
	var mouse_world = get_global_mouse_position()
	var local_pos = tml.to_local(mouse_world)
	current_grid_pos = tml.local_to_map(local_pos)
	
	var size = current_building_data.tile_size
	var origin_local = tml.map_to_local(current_grid_pos)
	var end_local = tml.map_to_local(current_grid_pos + size - Vector2i(1, 1))
	var center_local = (origin_local + end_local) * 0.5
	
	_ghost_node.global_position = tml.to_global(center_local)
	_ghost_node.visible = true
	
	if _ghost_sprite and _ghost_sprite.texture:
		var base_y_offset = (size.x + size.y) * 16.0 + 3.0
		if current_building_data and "base_offset_y" in current_building_data:
			base_y_offset += current_building_data.base_offset_y
		BuildingData.align_sprite_base(_ghost_sprite, base_y_offset)
	
	# Check placement validity
	var z = GameState.current_layer
	var is_area_free = false
	if building_manager and building_manager.occupancy:
		is_area_free = building_manager.occupancy.is_area_free(z, current_grid_pos, size)
		
	var costs = {
		"ore": current_building_data.cost_ore,
		"materials": current_building_data.cost_materials
	}
	var can_afford = ResourceManager.can_afford(costs)
	
	var layer_allowed = true
	if current_building_data.allowed_layers == "surface_only" and z != 0:
		layer_allowed = false
	elif (current_building_data.allowed_layers == "underground_only" or current_building_data.allowed_layers == "below") and z >= 0:
		layer_allowed = false
	elif current_building_data.allowed_layers == "above_only" and z <= 0:
		layer_allowed = false

	var tech_ok = true
	if current_building_data.required_tech_id != &"":
		var is_unl_t = GameState and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
		if not is_unl_t and not GameState.is_tech_unlocked(current_building_data.required_tech_id):
			tech_ok = false
		
	var unique_ok = true
	if current_building_data.id == &"command_center" and building_manager and building_manager.get_building_count(&"command_center") > 0:
		unique_ok = false

	var support_ok = true
	var is_unl = GameState and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
	if z > 0 and not is_unl and building_manager and building_manager.has_method("is_position_supported"):
		support_ok = building_manager.is_position_supported(z, current_grid_pos, size)
		
	can_place_current = is_area_free and can_afford and layer_allowed and tech_ok and unique_ok and support_ok
	queue_redraw()
	
	if can_place_current:
		if current_building_data and current_building_data.connects_layers:
			var is_aligned = false
			if building_manager and building_manager.occupancy:
				for adj_z in [z - 1, z + 1]:
					var adj_b = building_manager.occupancy.get_building_at(adj_z, current_grid_pos)
					if adj_b and is_instance_valid(adj_b) and adj_b.data and adj_b.data.connects_layers:
						is_aligned = true
						break
			if is_aligned:
				_ghost_sprite.modulate = Color(0.1, 1.5, 0.4, 0.85) # Изумрудный: точное попадание в шахту лифта
			else:
				_ghost_sprite.modulate = Color(1.0, 0.85, 0.2, 0.75) # Янтарный: лифт без вертикальной связки
		else:
			_ghost_sprite.modulate = Color(0.3, 1.0, 0.3, 0.6) # Green
	else:
		_ghost_sprite.modulate = Color(1.0, 0.3, 0.3, 0.6) # Red

func _draw() -> void:
	var tml := _get_active_tile_map_layer() as TileMapLayer
	if tml == null or building_manager == null:
		return

	var cur_z = GameState.current_layer
	var font = ThemeDB.fallback_font

	# 1. ВСЕГДА рисуем зелёную рамку грузовых лифтов со смежного нижнего яруса (cur_z - 1)
	# Чтобы на новом ярусе сразу было видно, где находится шахта лифта снизу!
	var lower_green = Color(0.20, 0.96, 0.42, 0.92)
	var lower_buildings = building_manager.get_buildings_on_layer(cur_z - 1)
	for b in lower_buildings:
		if is_instance_valid(b) and b.data and b.data.connects_layers:
			var pos = b.grid_position
			var size = b.data.tile_size
			var origin_l = tml.map_to_local(pos)
			var end_l = tml.map_to_local(pos + size - Vector2i(1, 1))
			var center_local = to_local(tml.to_global((origin_l + end_l) * 0.5))
			var sx = float(size.x)
			var sy = float(size.y)
			var top = center_local + Vector2((sy - sx) * 32.0, -(sx + sy) * 16.0)
			var right = center_local + Vector2((sx + sy) * 32.0, (sx - sy) * 16.0)
			var bottom = center_local + Vector2((sx - sy) * 32.0, (sx + sy) * 16.0)
			var left = center_local + Vector2(-(sx + sy) * 32.0, -(sx - sy) * 16.0)
			var pts = PackedVector2Array([top, right, bottom, left, top])
			draw_colored_polygon(PackedVector2Array([top, right, bottom, left]), Color(0.18, 0.92, 0.40, 0.14))
			draw_polyline(pts, lower_green, 3.0, true)
			draw_circle(center_local, 4.5, lower_green)
			if font:
				var lbl_txt := "▲ ЛИФТ НИЖЕ"
				var ts := font.get_string_size(lbl_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
				draw_string(font, top + Vector2(-ts.x * 0.5 + 1.0, -5.0), lbl_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0, 0, 0, 0.85))
				draw_string(font, top + Vector2(-ts.x * 0.5, -6.0), lbl_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, lower_green)

	# 2. Если выбран грузовой лифт — подсвечиваем также верхние лифты (cur_z + 1) голубым
	if current_mode == Mode.BUILDING and current_building_data != null and current_building_data.connects_layers:
		var upper_cyan = Color(0.0, 0.9, 1.0, 0.70)
		for b in building_manager.get_buildings_on_layer(cur_z + 1):
			if is_instance_valid(b) and b.data and b.data.connects_layers:
				var pos = b.grid_position
				var size = b.data.tile_size
				var origin_l = tml.map_to_local(pos)
				var end_l = tml.map_to_local(pos + size - Vector2i(1, 1))
				var center_local = to_local(tml.to_global((origin_l + end_l) * 0.5))
				var sx = float(size.x)
				var sy = float(size.y)
				var top = center_local + Vector2((sy - sx) * 32.0, -(sx + sy) * 16.0)
				var right = center_local + Vector2((sx + sy) * 32.0, (sx - sy) * 16.0)
				var bottom = center_local + Vector2((sx - sy) * 32.0, (sx + sy) * 16.0)
				var left = center_local + Vector2(-(sx + sy) * 32.0, -(sx - sy) * 16.0)
				var pts = PackedVector2Array([top, right, bottom, left, top])
				draw_polyline(pts, upper_cyan, 2.5, true)
				draw_circle(center_local, 4.0, upper_cyan)

	# 3. Зона опоры колонн на верхних ярусах (cur_z > 0 при стройке) и предпросмотр радиуса новой колонны
	if current_mode == Mode.BUILDING and current_building_data != null:
		var eff_radius: float = building_manager.get_effective_pillar_support_radius() if building_manager.has_method("get_effective_pillar_support_radius") else BuildingManager.PILLAR_SUPPORT_RADIUS
		var rad_px: float = eff_radius * 64.0 * sqrt(2.0)
		if cur_z > 0 and building_manager.has_method("get_support_pillars_on_layer"):
			var zone_col := Color(0.28, 0.92, 0.55, 0.60)
			for pillar in building_manager.get_support_pillars_on_layer(cur_z - 1):
				if not is_instance_valid(pillar) or pillar.data == null:
					continue
				var origin_l: Vector2 = tml.map_to_local(pillar.grid_position)
				var end_l: Vector2 = tml.map_to_local(pillar.grid_position + pillar.data.tile_size - Vector2i(1, 1))
				var p_local: Vector2 = to_local(tml.to_global((origin_l + end_l) * 0.5))
				draw_set_transform(p_local, 0.0, Vector2(1.0, 0.5))
				draw_circle(Vector2.ZERO, rad_px, Color(zone_col.r, zone_col.g, zone_col.b, 0.08))
				draw_arc(Vector2.ZERO, rad_px, 0.0, TAU, 48, zone_col, 2.0, true)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if current_building_data.unlocks_layer_above:
			var g_local: Vector2 = to_local(_ghost_node.global_position)
			var g_col: Color = Color(0.35, 0.85, 1.0, 0.72) if can_place_current else Color(0.95, 0.35, 0.30, 0.55)
			draw_set_transform(g_local, 0.0, Vector2(1.0, 0.5))
			draw_circle(Vector2.ZERO, rad_px, Color(g_col.r, g_col.g, g_col.b, 0.10))
			draw_arc(Vector2.ZERO, rad_px, 0.0, TAU, 48, g_col, 2.0, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _update_demolish_cursor() -> void:
	var tml = _get_active_tile_map_layer()
	if tml == null or building_manager == null:
		_clear_demolish_highlight()
		return
		
	var mouse_world = get_global_mouse_position()
	var local_pos = tml.to_local(mouse_world)
	var grid_pos = tml.local_to_map(local_pos)
	
	var target_b = null
	if building_manager.occupancy:
		target_b = building_manager.occupancy.get_building_at(GameState.current_layer, grid_pos)
	if target_b and is_instance_valid(target_b) and target_b.data and target_b.data.id == &"command_center":
		target_b = null
		
	if target_b != _highlighted_building:
		_clear_demolish_highlight()
		if target_b and is_instance_valid(target_b):
			_highlighted_building = target_b
			_highlighted_building.modulate = Color(1.5, 0.3, 0.3, 0.8)

func _clear_demolish_highlight() -> void:
	if _highlighted_building and is_instance_valid(_highlighted_building):
		_highlighted_building.modulate = Color(1.0, 1.0, 1.0, 1.0)
		if _highlighted_building.has_method("_update_operational_visuals"):
			_highlighted_building._update_operational_visuals()
	_highlighted_building = null

func _update_ghost_rotation() -> void:
	if _ghost_sprite and current_building_data:
		BuildingData.set_sprite_art(_ghost_sprite, current_building_data.get_orientation_sprite(_orientation_step))

func _handle_build_click() -> void:
	if not can_place_current or current_building_data == null:
		return
	if building_manager == null:
		return
		
	var placed = building_manager.place_building(current_building_data, current_grid_pos, GameState.current_layer, _orientation_step)
	if placed:
		# Сохраняем выбранную постройку после установки для серийного строительства (выход только ПКМ / ESC)
		if current_building_data.id == &"command_center" and building_manager.get_building_count(&"command_center") > 0:
			_cancel_current_mode()
		else:
			_update_ghost_cursor()
			queue_redraw()

func _handle_cable_click() -> void:
	if not can_place_current or current_building_data == null:
		return
	if building_manager == null:
		return
		
	# Place the cable/conveyor and stay in CABLING mode for continuous laying
	var placed = building_manager.place_building(current_building_data, current_grid_pos, GameState.current_layer, _orientation_step)
	if placed:
		_update_ghost_cursor()

func _handle_demolish_click() -> void:
	if _highlighted_building and is_instance_valid(_highlighted_building):
		var b = _highlighted_building
		if b.data and b.data.id == &"command_center":
			_clear_demolish_highlight()
			return
		if b.data and b.data.is_structural:
			print("[WARN] Внимание: снос опорной конструкции может нарушить целостность верхних ярусов!")
		_clear_demolish_highlight()
		building_manager.remove_building(b)

func _reset_mode_for_switch() -> void:
	current_mode = Mode.IDLE
	current_building_data = null
	_orientation_step = 0
	_is_cabling_mouse_down = false
	_last_cabled_pos = Vector2i(999999, 999999)
	if _ghost_node:
		_ghost_node.visible = false
	_clear_demolish_highlight()

func _cancel_current_mode() -> void:
	queue_redraw()
	_orientation_step = 0
	if current_mode == Mode.BUILDING:
		current_mode = Mode.IDLE
		current_building_data = null
		_ghost_node.visible = false
		EventBus.build_mode_exited.emit()
	elif current_mode == Mode.CABLING:
		current_mode = Mode.IDLE
		current_building_data = null
		_is_cabling_mouse_down = false
		_last_cabled_pos = Vector2i(999999, 999999)
		_ghost_node.visible = false
		EventBus.cable_mode_exited.emit()
	elif current_mode == Mode.DEMOLISHING:
		current_mode = Mode.IDLE
		_clear_demolish_highlight()
		EventBus.demolish_mode_exited.emit()

func _on_build_mode_entered(building_data: Resource) -> void:
	if current_mode != Mode.IDLE:
		_reset_mode_for_switch()
	_clear_demolish_highlight()
	_orientation_step = 0
	if building_data is BuildingData:
		current_building_data = building_data
		current_mode = Mode.BUILDING
		_update_ghost_rotation()
		_update_ghost_cursor()
	queue_redraw()

func _on_build_mode_exited() -> void:
	queue_redraw()
	_orientation_step = 0
	if current_mode == Mode.BUILDING:
		current_mode = Mode.IDLE
		current_building_data = null
		_ghost_node.visible = false

func _on_cable_mode_entered(cable_data: Resource) -> void:
	if current_mode != Mode.IDLE:
		_reset_mode_for_switch()
	_clear_demolish_highlight()
	_orientation_step = 0
	if cable_data is BuildingData:
		current_building_data = cable_data
		current_mode = Mode.CABLING
		_update_ghost_rotation()
		_update_ghost_cursor()
	queue_redraw()

func _on_cable_mode_exited() -> void:
	_orientation_step = 0
	if current_mode == Mode.CABLING:
		current_mode = Mode.IDLE
		current_building_data = null
		_is_cabling_mouse_down = false
		_last_cabled_pos = Vector2i(999999, 999999)
		_ghost_node.visible = false

func _on_demolish_mode_entered() -> void:
	if current_mode != Mode.IDLE:
		_reset_mode_for_switch()
	current_mode = Mode.DEMOLISHING
	current_building_data = null
	_ghost_node.visible = false
	queue_redraw()

func _on_demolish_mode_exited() -> void:
	if current_mode == Mode.DEMOLISHING:
		current_mode = Mode.IDLE
		_clear_demolish_highlight()

func _on_game_mode_changed(_mode: String) -> void:
	if current_mode == Mode.BUILDING or current_mode == Mode.CABLING:
		_update_ghost_cursor()
