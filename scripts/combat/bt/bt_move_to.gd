class_name BTMoveTo
extends ActionLeaf

func tick(actor: Node, blackboard: Blackboard) -> int:
	var unit := actor as EnemyUnit
	if unit == null or unit.is_dead:
		return FAILURE
	if not is_instance_valid(unit.current_target) or unit.current_target.current_hp <= 0:
		return FAILURE

	if unit.current_path.is_empty() or unit.path_index >= unit.current_path.size():
		unit.needs_repath = true
		return FAILURE

	var dt := float(blackboard.get_value("dt", 0.0))
	var reached := unit.advance_along_path(dt)
	return SUCCESS if reached else RUNNING
