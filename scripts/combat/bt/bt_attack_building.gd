class_name BTAttackBuilding
extends ActionLeaf

func tick(actor: Node, blackboard: Blackboard) -> int:
	var unit := actor as EnemyUnit
	if unit == null or unit.is_dead:
		return FAILURE
	if unit.is_breaching_wall:
		return FAILURE
	if not is_instance_valid(unit.current_target) or unit.current_target.current_hp <= 0:
		return FAILURE

	var reach := unit._get_attack_reach()
	if EnemyAI.distance_to_building(unit.grid_pos_float, unit.current_target) > reach:
		return FAILURE

	if unit.attack_cooldown <= 0.0:
		var ds := blackboard.get_value("defense_system", null) as DefenseSystem
		unit.perform_attack(ds)
	return SUCCESS
