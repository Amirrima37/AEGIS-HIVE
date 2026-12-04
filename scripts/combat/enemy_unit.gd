class_name EnemyUnit
extends Node2D

signal enemy_died(enemy: EnemyUnit)

var data: EnemyData = null
var z_level: int = 0
var grid_position: Vector2i = Vector2i.ZERO
var grid_pos_float: Vector2 = Vector2.ZERO
var current_hp: int = 100
var hp: int = 100
var is_dead: bool = false

var current_target: Building = null
var current_path: Array[Vector2i] = []
var path_index: int = 0
var is_breaching_wall: bool = false
var needs_repath: bool = true
var last_grid_revision: int = -1
var attack_cooldown: float = 0.0

var ai_tree: EnemyAI = null
var sprite_node: Sprite2D = null
var _hp_bar_node: Node2D = null
var _tile_map_layer: TileMapLayer = null
var _tml_origin: Vector2 = Vector2.ZERO
var _tml_basis_x: Vector2 = Vector2(64.0, 32.0)
var _tml_basis_y: Vector2 = Vector2(-64.0, 32.0)
var _flash_timer: float = 0.0

func _ready() -> void:
	if sprite_node == null:
		_setup_visuals()
	if ai_tree == null:
		_setup_ai_tree()

func init(p_data: EnemyData, p_pos: Vector2i, p_z: int, p_tml: TileMapLayer = null) -> void:
	data = p_data
	grid_position = p_pos
	grid_pos_float = Vector2(p_pos)
	z_level = p_z
	is_dead = false
	is_breaching_wall = false
	needs_repath = true
	attack_cooldown = 0.0
	if data:
		current_hp = data.max_hp
		hp = current_hp
	else:
		current_hp = 100
		hp = 100
	_tile_map_layer = p_tml
	_cache_tml_basis(p_tml)
	_setup_visuals()
	_setup_ai_tree()
	_sync_world_position()

func _setup_ai_tree() -> void:
	if ai_tree == null or not is_instance_valid(ai_tree):
		ai_tree = get_node_or_null("EnemyAI") as EnemyAI
		if ai_tree == null:
			ai_tree = EnemyAI.new()
			ai_tree.name = "EnemyAI"
			ai_tree.setup_for_unit(self)
			add_child(ai_tree)
			return
	ai_tree.setup_for_unit(self)

func set_layer_context(new_z: int, new_pos: Vector2i, new_tml: TileMapLayer = null) -> void:
	z_level = new_z
	grid_position = new_pos
	grid_pos_float = Vector2(new_pos)
	current_target = null
	current_path.clear()
	path_index = 0
	is_breaching_wall = false
	needs_repath = true
	last_grid_revision = -1
	_tile_map_layer = new_tml
	_cache_tml_basis(new_tml)
	_sync_world_position()

func _cache_tml_basis(tml: TileMapLayer) -> void:
	if tml and is_instance_valid(tml):
		_tml_origin = tml.map_to_local(Vector2i.ZERO)
		_tml_basis_x = tml.map_to_local(Vector2i(1, 0)) - _tml_origin
		_tml_basis_y = tml.map_to_local(Vector2i(0, 1)) - _tml_origin

func _setup_visuals() -> void:
	if sprite_node == null:
		sprite_node = Sprite2D.new()
		sprite_node.name = "Sprite2D"
		sprite_node.centered = true
		add_child(sprite_node)
	if data and data.sprite:
		sprite_node.texture = data.sprite
		sprite_node.offset = Vector2(0.0, data.base_offset_y)
	if _hp_bar_node == null:
		_hp_bar_node = Node2D.new()
		_hp_bar_node.name = "StatusBar"
		_hp_bar_node.z_index = 4
		_hp_bar_node.draw.connect(_on_draw_status_bar)
		add_child(_hp_bar_node)

func _sync_world_position() -> void:
	if _tile_map_layer and is_instance_valid(_tile_map_layer):
		position = _tml_origin + _tml_basis_x * grid_pos_float.x + _tml_basis_y * grid_pos_float.y
	else:
		position = Vector2(
			(grid_pos_float.x - grid_pos_float.y) * 64.0,
			(grid_pos_float.x + grid_pos_float.y) * 32.0
		)

func _on_draw_status_bar() -> void:
	if is_dead or _hp_bar_node == null or data == null:
		return
	var max_hp := maxi(1, data.max_hp)
	if current_hp >= max_hp:
		return
	var w := 42.0 if data.tile_size.x <= 1 else 96.0
	var h := 5.0
	var y_off := -52.0 if data.tile_size.x <= 1 else -145.0
	var ratio := clampf(float(current_hp) / float(max_hp), 0.0, 1.0)
	var rect_bg := Rect2(-w * 0.5, y_off, w, h)
	var rect_fg := Rect2(-w * 0.5, y_off, w * ratio, h)
	_hp_bar_node.draw_rect(rect_bg, Color(0.08, 0.09, 0.12, 0.85))
	_hp_bar_node.draw_rect(rect_fg, Color(0.95, 0.28, 0.22, 0.95))

func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if is_instance_valid(sprite_node):
			sprite_node.modulate = Color(1.6, 0.45, 0.45, 1.0) if _flash_timer > 0.0 else Color.WHITE

func recalculate_path(occupancy: OccupancyGrid, building_manager: BuildingManager) -> void:
	if is_dead:
		return
	var priority := data.target_priority if data else "conduit_first"
	var res := EnemyAI.compute_path_or_breach(z_level, grid_position, priority, building_manager, occupancy)
	current_target = res.get("target", null) as Building
	is_breaching_wall = bool(res.get("is_breach", false))
	var raw_path: Array = res.get("path", [])
	current_path.clear()
	for pt in raw_path:
		if pt is Vector2i:
			current_path.append(pt)
	path_index = 0
	if current_path.size() > 1 and current_path[0] == grid_position:
		path_index = 1
	needs_repath = false
	if occupancy:
		last_grid_revision = occupancy.grid_revision

func _get_attack_reach() -> float:
	if data and data.tile_size.x >= 3:
		return 2.2
	return 1.35

func perform_attack(defense_system: DefenseSystem) -> void:
	if not is_instance_valid(current_target) or current_target.current_hp <= 0:
		return
	var dmg := data.attack_damage if data else 20
	var interval := data.attack_interval if data else 1.0
	attack_cooldown = interval
	if defense_system and defense_system.has_method("route_building_damage"):
		defense_system.route_building_damage(current_target, dmg)
	else:
		current_target.take_damage(dmg)

func advance_along_path(delta: float) -> bool:
	var reach := _get_attack_reach()
	var speed := data.move_speed if data else 2.0
	var step_dist := speed * delta
	var reached := false
	while step_dist > 0.0 and path_index < current_path.size():
		var next_cell := Vector2(current_path[path_index])
		var to_next := next_cell - grid_pos_float
		var dist := to_next.length()
		if dist <= step_dist:
			grid_pos_float = next_cell
			grid_position = current_path[path_index]
			step_dist -= dist
			path_index += 1
		else:
			grid_pos_float += to_next.normalized() * step_dist
			grid_position = Vector2i(roundi(grid_pos_float.x), roundi(grid_pos_float.y))
			step_dist = 0.0

		if is_instance_valid(current_target) and EnemyAI.distance_to_building(grid_pos_float, current_target) <= reach:
			reached = true
			break

	_sync_world_position()
	return reached

func step_ai(delta: float, context: Dictionary) -> void:
	if is_dead:
		return
	if attack_cooldown > 0.0:
		attack_cooldown = maxf(0.0, attack_cooldown - delta)
	if ai_tree == null or not is_instance_valid(ai_tree):
		_setup_ai_tree()
	ai_tree.step_behavior(delta, context)

func take_typed_damage(amount: int, damage_source: String) -> void:
	take_damage(amount, damage_source)

func take_damage(amount: int, _damage_source: String = "generic") -> void:
	if is_dead or amount <= 0:
		return
	current_hp = maxi(0, current_hp - amount)
	hp = current_hp
	_flash_timer = 0.12
	if is_instance_valid(sprite_node):
		sprite_node.modulate = Color(1.6, 0.45, 0.45, 1.0)
	if is_instance_valid(_hp_bar_node):
		_hp_bar_node.queue_redraw()
	if current_hp <= 0:
		_die()

func _on_death() -> void:
	pass

func _die() -> void:
	if is_dead:
		return
	is_dead = true
	current_hp = 0
	hp = 0
	_on_death()
	var drop := data.core_drop if data else 0
	enemy_died.emit(self)
	if EventBus and EventBus.has_signal("enemy_died"):
		EventBus.enemy_died.emit(self, z_level, drop)
	queue_free()
