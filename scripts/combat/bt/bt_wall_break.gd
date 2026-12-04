class_name BTWallBreak
extends ActionLeaf

func tick(actor: Node, blackboard: Blackboard) -> int:
	var unit := actor as EnemyUnit
	if unit == null or unit.is_dead:
		return FAILURE
	if not unit.is_breaching_wall:
		return FAILURE
	if not is_instance_valid(unit.current_target) or unit.current_target.current_hp <= 0:
		unit.is_breaching_wall = false
		unit.needs_repath = true
		return FAILURE

	var reach := unit._get_attack_reach()
	if EnemyAI.distance_to_building(unit.grid_pos_float, unit.current_target) <= reach:
		if unit.attack_cooldown <= 0.0:
			var ds := blackboard.get_value("defense_system", null) as DefenseSystem
			unit.perform_attack(ds)
		return SUCCESS

	var dt := float(blackboard.get_value("dt", 0.0))
	if unit.current_path.is_empty() or unit.path_index >= unit.current_path.size():
		unit.needs_repath = true
		return FAILURE

	var reached := unit.advance_along_path(dt)
	return SUCCESS if reached else RUNNING
