class_name EnemyAI
extends BeehaveTree

var _tree_built: bool = false

func _init() -> void:
	name = "EnemyAI"
	process_thread = ProcessThread.MANUAL
	enabled = false

func _ready() -> void:
	if not _tree_built:
		build_default_tree()
	if EngineDebugger.is_active() and is_inside_tree() and get_tree().root.has_node("BeehaveGlobalDebugger"):
		super._ready()
	else:
		if actor == null:
			actor = get_parent()
		if blackboard == null:
			blackboard = null
	set_physics_process(false)
	set_process(false)

func setup_for_unit(unit: Node) -> void:
	actor = unit
	if not _tree_built:
		process_thread = ProcessThread.MANUAL
		build_default_tree()
	set_physics_process(false)
	set_process(false)

func build_default_tree() -> void:
	if _tree_built or get_child_count() > 0:
		_tree_built = true
		return
	_tree_built = true

	var root_selector := SelectorReactiveComposite.new()
	root_selector.name = "RootSelector"
	add_child(root_selector)

	var combat_seq := SequenceReactiveComposite.new()
	combat_seq.name = "CombatSequence"
	root_selector.add_child(combat_seq)

	var choose_target := BTChooseTarget.new()
	choose_target.name = "ChooseTarget"
	combat_seq.add_child(choose_target)

	var engage_selector := SelectorReactiveComposite.new()
	engage_selector.name = "EngageSelector"
	combat_seq.add_child(engage_selector)

	var attack_leaf := BTAttackBuilding.new()
	attack_leaf.name = "AttackBuilding"
	engage_selector.add_child(attack_leaf)

	var wall_break_leaf := BTWallBreak.new()
	wall_break_leaf.name = "WallBreak"
	engage_selector.add_child(wall_break_leaf)

	var move_to_leaf := BTMoveTo.new()
	move_to_leaf.name = "MoveTo"
	engage_selector.add_child(move_to_leaf)

	var change_layer_leaf := BTChangeLayer.new()
	change_layer_leaf.name = "ChangeLayer"
	root_selector.add_child(change_layer_leaf)

func step_behavior(dt: float, context: Dictionary) -> int:
	if not _tree_built:
		build_default_tree()
	if actor == null:
		actor = get_parent()
	if actor == null:
		return FAILURE
	var bb := blackboard
	bb.set_value("dt", dt)
	bb.set_value("building_manager", context.get("building_manager", null))
	bb.set_value("occupancy", context.get("occupancy", null))
	bb.set_value("defense_system", context.get("defense_system", null))
	bb.set_value("enemy_manager", context.get("enemy_manager", null))
	bb.set_value("layer_manager", context.get("layer_manager", null))
	return tick()

func get_leaf_names() -> Array[String]:
	var names: Array[String] = []
	_collect_leaf_names(self, names)
	return names

func _collect_leaf_names(node: Node, out: Array[String]) -> void:
	for c in node.get_children():
		if c is Leaf:
			out.append(c.name)
		_collect_leaf_names(c, out)

# ---------------------------------------------------------------------------
# Shared static pathfinding & target-selection utilities (used by BT leaves)
# ---------------------------------------------------------------------------

static func distance_to_building(pos: Vector2, building: Building) -> float:
	if not is_instance_valid(building):
		return INF
	var origin := Vector2(building.grid_position)
	var sz := Vector2(building.data.tile_size if building.data else Vector2i(1, 1))
	var clamped := Vector2(
		clampf(pos.x, origin.x, origin.x + maxf(0.0, sz.x - 1.0)),
		clampf(pos.y, origin.y, origin.y + maxf(0.0, sz.y - 1.0))
	)
	return pos.distance_to(clamped)

static func _get_priority_tier(building: Building, priority: String) -> int:
	if building == null or building.data == null:
		return 99
	var bid: StringName = building.data.id
	var is_wall: bool = (building is WallNode) or building.data.defense_role == "wall" or bid == &"defense_wall"
	match priority:
		"conduit_first":
			if bid in [&"power_cable", &"conveyor"] or building.data.is_connector:
				return 0
			if bid in [&"quarry", &"factory", &"munitions_factory", &"warehouse"]:
				return 1
			if not is_wall:
				return 2
			return 3
		"structural_and_walls":
			if building.data.is_structural or bid in [&"support_pillar", &"excavation_rig", &"habitation_block", &"command_center"]:
				return 0
			if not is_wall:
				return 1
			return 2
		"underground_core":
			if bid in [&"excavation_rig", &"shaft_elevator", &"quarry", &"support_pillar"]:
				return 0
			if not is_wall:
				return 1
			return 2
		"command_center":
			if bid == &"command_center":
				return 0
			if bid in [&"heavy_railgun", &"shield_generator", &"fusion_reactor", &"autocannon_turret"]:
				return 1
			if not is_wall:
				return 2
			return 3
		_:
			return 1 if is_wall else 0

static func select_target_building(z_level: int, from_pos: Vector2i, priority: String, building_manager: BuildingManager) -> Building:
	if building_manager == null:
		return null
	var candidates: Array[Building] = building_manager.get_buildings_on_layer(z_level)
	var best: Building = null
	var best_tier: int = 999
	var best_dist: float = INF
	var layer: LayerData = building_manager.layer_manager.get_layer_data(z_level) if building_manager.layer_manager else null
	var p_f := Vector2(from_pos)
	for b in candidates:
		if not is_instance_valid(b) or b.data == null or b.current_hp <= 0:
			continue
		if layer and layer.terrain_components.get(from_pos, -1) != layer.terrain_components.get(b.grid_position, -2):
			continue
		var tier := _get_priority_tier(b, priority)
		var d := distance_to_building(p_f, b)
		if tier < best_tier or (tier == best_tier and d < best_dist):
			best_tier = tier
			best_dist = d
			best = b
	return best

static func find_path_to_building(z_level: int, start_pos: Vector2i, target: Building, occupancy: OccupancyGrid) -> Array[Vector2i]:
	if occupancy == null or not is_instance_valid(target) or target.data == null:
		return []
	var origin: Vector2i = target.grid_position
	var sz: Vector2i = target.data.tile_size
	var goals: Array[Vector2i] = []

	# 4-way orthogonal perimeter cells adjacent to target's footprint
	for dx in range(sz.x):
		goals.append(origin + Vector2i(dx, -1))
		goals.append(origin + Vector2i(dx, sz.y))
	for dy in range(sz.y):
		goals.append(origin + Vector2i(-1, dy))
		goals.append(origin + Vector2i(sz.x, dy))

	# If target itself is non-solid (e.g. cable, reactor, command center), allow walking onto it too
	if not occupancy.is_blocked(z_level, origin):
		goals.append(origin)

	var walkable_goals: Array[Vector2i] = []
	for g in goals:
		if occupancy.has_tile(z_level, g) and not occupancy.is_blocked(z_level, g):
			if g == start_pos:
				return [start_pos]
			if not walkable_goals.has(g):
				walkable_goals.append(g)

	if walkable_goals.is_empty():
		return []

	var start_f := Vector2(start_pos)
	walkable_goals.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return start_f.distance_squared_to(Vector2(a)) < start_f.distance_squared_to(Vector2(b))
	)

	for g in walkable_goals:
		var path := occupancy.find_path(z_level, start_pos, g)
		if not path.is_empty():
			return path
	return []

static func find_nearest_blocking_wall(
	z_level: int,
	start_pos: Vector2i,
	primary_target: Building,
	building_manager: BuildingManager,
	occupancy: OccupancyGrid
) -> Dictionary:
	if building_manager == null or occupancy == null:
		return {}
	var walls: Array[Building] = []
	for b in building_manager.get_buildings_on_layer(z_level):
		if not is_instance_valid(b) or b.data == null or b.current_hp <= 0:
			continue
		if (b is WallNode) or b.data.defense_role == "wall" or b.data.is_solid:
			walls.append(b)
	if walls.is_empty():
		return {}

	var p_start := Vector2(start_pos)
	var p_goal := Vector2(primary_target.grid_position) if is_instance_valid(primary_target) else p_start
	walls.sort_custom(func(a: Building, b: Building) -> bool:
		var sa := distance_to_building(p_start, a) + 0.5 * distance_to_building(p_goal, a)
		var sb := distance_to_building(p_start, b) + 0.5 * distance_to_building(p_goal, b)
		return sa < sb
	)

	for wall in walls:
		if distance_to_building(p_start, wall) <= 1.35:
			return {"target": wall, "path": [start_pos], "is_breach": true}
		var path := find_path_to_building(z_level, start_pos, wall, occupancy)
		if not path.is_empty():
			return {"target": wall, "path": path, "is_breach": true}
	return {}

static func compute_path_or_breach(
	z_level: int,
	start_pos: Vector2i,
	priority: String,
	building_manager: BuildingManager,
	occupancy: OccupancyGrid
) -> Dictionary:
	var primary := select_target_building(z_level, start_pos, priority, building_manager)
	if primary == null:
		return {}

	if distance_to_building(Vector2(start_pos), primary) <= 1.35:
		return {"target": primary, "path": [start_pos], "is_breach": false}

	var path := find_path_to_building(z_level, start_pos, primary, occupancy)
	if not path.is_empty():
		return {"target": primary, "path": path, "is_breach": false}

	var breach := find_nearest_blocking_wall(z_level, start_pos, primary, building_manager, occupancy)
	if not breach.is_empty():
		return breach

	# Fallback: try any other reachable non-wall building on the layer
	if building_manager:
		var fallback_list := building_manager.get_buildings_on_layer(z_level)
		var p_start := Vector2(start_pos)
		fallback_list.sort_custom(func(a: Building, b: Building) -> bool:
			return distance_to_building(p_start, a) < distance_to_building(p_start, b)
		)
		for b in fallback_list:
			if not is_instance_valid(b) or b.current_hp <= 0 or b == primary:
				continue
			var fb_path := find_path_to_building(z_level, start_pos, b, occupancy)
			if not fb_path.is_empty():
				return {"target": b, "path": fb_path, "is_breach": false}

	return {"target": primary, "path": [], "is_breach": false}
