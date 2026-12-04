class_name EnemyManager
extends Node2D

const MAX_REPATHS_PER_FRAME: int = 12
const BASE_OVERLOAD_ENERGY_COST: int = 400

@export var layer_manager: LayerManager = null
@export var building_manager: BuildingManager = null
@export var defense_system: DefenseSystem = null

var occupancy: OccupancyGrid = null

var _enemies_by_layer: Dictionary = {} # int -> Array[EnemyUnit]
var _repath_queue: Array[EnemyUnit] = []
var _repaths_this_frame: int = 0
var _rng := RandomNumberGenerator.new()

var _enemy_catalog: Dictionary = {} # StringName -> EnemyData
static var _shared_shockwave_shader: Shader = null
var last_shockwave_vfx: Node2D = null

func _ready() -> void:
	_rng.randomize()
	_preload_catalog()
	_find_dependencies()
	if EventBus:
		if EventBus.has_signal("wall_destroyed"):
			EventBus.wall_destroyed.connect(_on_wall_destroyed)
		if EventBus.has_signal("layer_removed"):
			EventBus.layer_removed.connect(_on_layer_removed)

func _preload_catalog() -> void:
	for eid in ["fauna_swarmer", "fauna_stalker", "fauna_burrower", "entity_core_harbinger"]:
		var path := "res://data/enemies/%s.tres" % eid
		if ResourceLoader.exists(path):
			var res := load(path) as EnemyData
			if res:
				_enemy_catalog[StringName(eid)] = res

func _find_dependencies() -> void:
	if (layer_manager == null or not is_instance_valid(layer_manager)) and is_inside_tree():
		layer_manager = get_tree().root.find_child("LayerManager", true, false)
	if (building_manager == null or not is_instance_valid(building_manager)) and is_inside_tree():
		building_manager = get_tree().root.find_child("BuildingManager", true, false)
	if (defense_system == null or not is_instance_valid(defense_system)) and is_inside_tree():
		defense_system = get_tree().root.find_child("DefenseSystem", true, false)
	if (occupancy == null or not is_instance_valid(occupancy)) and building_manager:
		occupancy = building_manager.occupancy

func get_enemy_data(enemy_id: StringName) -> EnemyData:
	if _enemy_catalog.has(enemy_id):
		return _enemy_catalog[enemy_id]
	var path := "res://data/enemies/%s.tres" % str(enemy_id)
	if ResourceLoader.exists(path):
		var res := load(path) as EnemyData
		if res:
			_enemy_catalog[enemy_id] = res
			return res
	return null

func _on_wall_destroyed(wall: Node2D) -> void:
	if not is_instance_valid(wall) or not ("z_level" in wall):
		return
	var z: int = wall.z_level
	for unit in get_alive_enemies_on_layer(z):
		unit.needs_repath = true

func _on_layer_removed(z: int) -> void:
	if _enemies_by_layer.has(z):
		for u in _enemies_by_layer[z]:
			if is_instance_valid(u):
				u.queue_free()
		_enemies_by_layer.erase(z)

func get_valid_edge_spawn_cells(z: int) -> Array[Vector2i]:
	_find_dependencies()
	var result: Array[Vector2i] = []
	if layer_manager == null or not layer_manager.layers.has(z):
		return result
	var layer: LayerData = layer_manager.layers[z]
	var target_components := {}
	if building_manager:
		for building in building_manager.get_buildings_on_layer(z):
			if building.current_hp > 0 and layer.terrain_components.has(building.grid_position):
				if building.data.id == &"command_center":
					target_components.clear()
					target_components[layer.terrain_components[building.grid_position]] = true
					break
				target_components[layer.terrain_components[building.grid_position]] = true
	var fallback_rim: Array[Vector2i] = []
	for c in layer.rim_cells:
		if not target_components.has(layer.terrain_components[c]):
			continue
		if occupancy and occupancy.is_blocked(z, c):
			continue
		if occupancy and occupancy.get_building_at(z, c) == null:
			result.append(c)
		else:
			fallback_rim.append(c)

	if result.is_empty():
		return fallback_rim
	return result

func spawn_enemy(enemy_id: StringName, z: int = 0, spawn_pos: Vector2i = Vector2i(999999, 999999)) -> EnemyUnit:
	_find_dependencies()
	var e_data := get_enemy_data(enemy_id)
	if e_data == null:
		push_warning("EnemyData not found for id: %s" % str(enemy_id))
		return null

	var actual_pos := spawn_pos
	if actual_pos == Vector2i(999999, 999999):
		var edge_cells := get_valid_edge_spawn_cells(z)
		if edge_cells.is_empty():
			return null
		actual_pos = edge_cells[_rng.randi_range(0, edge_cells.size() - 1)]

	var unit: EnemyUnit
	if e_data.enemy_role == "entity" or enemy_id == &"entity_core_harbinger":
		unit = EntityBoss.new()
	else:
		unit = EnemyUnit.new()
	unit.name = "%s_%d_%d" % [str(enemy_id), z, _rng.randi_range(1000, 9999)]

	var tml: TileMapLayer = null
	if layer_manager and layer_manager.layers.has(z):
		tml = layer_manager.layers[z].tile_map_layer

	if tml:
		var b_container := tml.get_node_or_null("Buildings")
		if b_container == null:
			b_container = Node2D.new()
			b_container.name = "Buildings"
			b_container.y_sort_enabled = true
			b_container.z_index = 1
			tml.add_child(b_container)
		b_container.add_child(unit)
	else:
		add_child(unit)

	unit.init(e_data, actual_pos, z, tml)
	unit.enemy_died.connect(_on_unit_died)

	if not _enemies_by_layer.has(z):
		var arr: Array[EnemyUnit] = []
		_enemies_by_layer[z] = arr
	_enemies_by_layer[z].append(unit)

	if EventBus and EventBus.has_signal("enemy_spawned"):
		EventBus.enemy_spawned.emit(unit, z)
	if unit is EntityBoss and EventBus and EventBus.has_signal("entity_spawned"):
		EventBus.entity_spawned.emit(unit, z)

	return unit

func _on_unit_died(unit: EnemyUnit) -> void:
	if unit == null:
		return
	var z := unit.z_level
	if _enemies_by_layer.has(z):
		_enemies_by_layer[z].erase(unit)
	_repath_queue.erase(unit)

func request_repath(unit: EnemyUnit) -> void:
	if not is_instance_valid(unit) or unit.is_dead:
		return
	if _repaths_this_frame < MAX_REPATHS_PER_FRAME:
		_repaths_this_frame += 1
		unit.recalculate_path(occupancy, building_manager)
		_repath_queue.erase(unit)
	elif not _repath_queue.has(unit):
		_repath_queue.append(unit)

func _process(delta: float) -> void:
	if GameState and (GameState.is_paused or GameState.game_speed <= 0.0 or GameState.colony_collapsed):
		return
	var speed := GameState.game_speed if GameState else 1.0
	step_all(delta * speed)

func step_all(dt: float) -> void:
	_find_dependencies()
	_repaths_this_frame = 0

	# Drain queued repaths up to frame budget first
	while not _repath_queue.is_empty() and _repaths_this_frame < MAX_REPATHS_PER_FRAME:
		var queued_unit: EnemyUnit = _repath_queue.pop_front()
		if is_instance_valid(queued_unit) and not queued_unit.is_dead:
			_repaths_this_frame += 1
			queued_unit.recalculate_path(occupancy, building_manager)

	var ctx := {
		"building_manager": building_manager,
		"occupancy": occupancy,
		"defense_system": defense_system,
		"enemy_manager": self,
		"layer_manager": layer_manager
	}

	for z in _enemies_by_layer.keys():
		var list: Array = _enemies_by_layer[z].duplicate()
		var stale: Array = []
		for u in list:
			if not is_instance_valid(u) or u.is_dead:
				stale.append(u)
				continue
			if u.z_level != int(z):
				continue
			u.step_ai(dt, ctx)
		if _enemies_by_layer.has(z):
			for s in stale:
				_enemies_by_layer[z].erase(s)

func transfer_enemy_to_layer(unit: EnemyUnit, target_z: int) -> bool:
	_find_dependencies()
	if not is_instance_valid(unit) or unit.is_dead or layer_manager == null or not layer_manager.layers.has(target_z):
		return false
	var old_z := unit.z_level
	if old_z == target_z:
		return false

	var edge_cells := get_valid_edge_spawn_cells(target_z)
	if edge_cells.is_empty():
		return false
	var dest_pos := edge_cells[_rng.randi_range(0, edge_cells.size() - 1)]

	var tml: TileMapLayer = layer_manager.layers[target_z].tile_map_layer
	if tml == null:
		return false
	var b_container := tml.get_node_or_null("Buildings")
	if b_container == null:
		b_container = Node2D.new()
		b_container.name = "Buildings"
		b_container.y_sort_enabled = true
		b_container.z_index = 1
		tml.add_child(b_container)

	if _enemies_by_layer.has(old_z):
		_enemies_by_layer[old_z].erase(unit)
	if not _enemies_by_layer.has(target_z):
		var arr: Array[EnemyUnit] = []
		_enemies_by_layer[target_z] = arr
	if not _enemies_by_layer[target_z].has(unit):
		_enemies_by_layer[target_z].append(unit)

	if unit.get_parent() != b_container:
		if unit.get_parent():
			unit.get_parent().remove_child(unit)
		b_container.add_child(unit)

	unit.set_layer_context(target_z, dest_pos, tml)
	return true

func get_alive_enemies() -> Array[EnemyUnit]:
	var result: Array[EnemyUnit] = []
	for z in _enemies_by_layer.keys():
		for u in _enemies_by_layer[z]:
			if is_instance_valid(u) and not u.is_dead and u.current_hp > 0:
				result.append(u)
	return result

func get_alive_enemies_on_layer(z: int) -> Array[EnemyUnit]:
	var result: Array[EnemyUnit] = []
	if not _enemies_by_layer.has(z):
		return result
	for u in _enemies_by_layer[z]:
		if is_instance_valid(u) and not u.is_dead and u.current_hp > 0:
			result.append(u)
	return result

func get_alive_count() -> int:
	var cnt := 0
	for z in _enemies_by_layer.keys():
		for u in _enemies_by_layer[z]:
			if is_instance_valid(u) and not u.is_dead and u.current_hp > 0:
				cnt += 1
	return cnt

func get_active_bosses() -> Array[EntityBoss]:
	var bosses: Array[EntityBoss] = []
	for u in get_alive_enemies():
		if u is EntityBoss:
			bosses.append(u)
	return bosses

func has_active_boss() -> bool:
	return not get_active_bosses().is_empty()

func get_overload_energy_cost() -> int:
	var cost := BASE_OVERLOAD_ENERGY_COST
	if GameState and GameState.has_method("is_combat_mode_active") and GameState.is_combat_mode_active():
		cost = int(round(float(cost) * 0.75))
	return cost

func activate_city_energy_overload() -> bool:
	var bosses := get_active_bosses()
	if bosses.is_empty():
		return false
	var cost := get_overload_energy_cost()
	if ResourceManager == null or not ResourceManager.can_afford({"energy": cost}):
		return false
	if not ResourceManager.spend({"energy": cost}):
		return false
	var surge_power := 500
	if GameState and GameState.has_method("is_combat_mode_active") and GameState.is_combat_mode_active():
		surge_power = 625
	for boss in bosses:
		boss.apply_energy_overload(surge_power)
		_spawn_overload_shockwave(boss)
	if EventBus and EventBus.has_signal("energy_overload_triggered"):
		EventBus.energy_overload_triggered.emit(cost)
	return true

static func get_shockwave_shader() -> Shader:
	if _shared_shockwave_shader == null and ResourceLoader.exists("res://shaders/shockwave_2d.gdshader"):
		_shared_shockwave_shader = load("res://shaders/shockwave_2d.gdshader") as Shader
	return _shared_shockwave_shader

func _spawn_overload_shockwave(target_node: Node2D) -> void:
	if not is_inside_tree() or not is_instance_valid(target_node):
		return
	var sw_shader := get_shockwave_shader()
	if sw_shader == null:
		return
	var parent_node: Node = target_node.get_parent() if is_instance_valid(target_node.get_parent()) else self
	var fx := Node2D.new()
	fx.name = "OverloadShockwave"
	fx.position = target_node.position
	fx.z_index = 8
	fx.scale = Vector2(1.0, 0.5)

	var rect := ColorRect.new()
	rect.name = "ShockwaveRect"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = Vector2(768.0, 768.0)
	rect.position = Vector2(-384.0, -384.0)
	rect.color = Color.WHITE
	var mat := ShaderMaterial.new()
	mat.shader = sw_shader
	mat.set_shader_parameter("progress", 0.05)
	mat.set_shader_parameter("fade_alpha", 1.0)
	rect.material = mat
	fx.add_child(rect)

	parent_node.add_child(fx)
	last_shockwave_vfx = fx

	var tween := fx.create_tween()
	tween.set_parallel(true)
	tween.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.05, 1.0, 0.65)
	tween.tween_method(func(v: float): mat.set_shader_parameter("fade_alpha", v), 1.0, 0.0, 0.65)
	tween.chain().tween_callback(fx.queue_free)

func clear_all_enemies() -> void:
	for z in _enemies_by_layer.keys():
		for u in _enemies_by_layer[z]:
			if is_instance_valid(u):
				u.queue_free()
	_enemies_by_layer.clear()
	_repath_queue.clear()
