class_name BTChooseTarget
extends ActionLeaf

func tick(actor: Node, blackboard: Blackboard) -> int:
	var unit := actor as EnemyUnit
	if unit == null or unit.is_dead:
		return FAILURE

	var bm := blackboard.get_value("building_manager", null) as BuildingManager
	var occ := blackboard.get_value("occupancy", null) as OccupancyGrid
	var em: Node = blackboard.get_value("enemy_manager", null)

	if occ and unit.last_grid_revision != occ.grid_revision:
		unit.needs_repath = true

	if not is_instance_valid(unit.current_target) or unit.current_target.current_hp <= 0:
		unit.current_target = null
		unit.is_breaching_wall = false
		unit.needs_repath = true

	if unit.needs_repath:
		if em and em.has_method("request_repath"):
			em.request_repath(unit)
		else:
			unit.recalculate_path(occ, bm)

	if not is_instance_valid(unit.current_target) or unit.current_target.current_hp <= 0:
		return FAILURE

	return SUCCESS
