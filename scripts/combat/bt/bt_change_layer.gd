class_name BTChangeLayer
extends ActionLeaf

func tick(actor: Node, blackboard: Blackboard) -> int:
	var unit := actor as EnemyUnit
	if unit == null or unit.is_dead:
		return FAILURE

	var bm := blackboard.get_value("building_manager", null) as BuildingManager
	var lm := blackboard.get_value("layer_manager", null) as LayerManager
	var em: Node = blackboard.get_value("enemy_manager", null)
	if bm == null or lm == null or em == null or not em.has_method("transfer_enemy_to_layer"):
		return FAILURE

	var best_z := unit.z_level
	var best_delta := 999999
	for z_key in lm.layers.keys():
		var z := int(z_key)
		if z == unit.z_level:
			continue
		var has_alive := false
		for b in bm.get_buildings_on_layer(z):
			if is_instance_valid(b) and b.data != null and b.current_hp > 0:
				has_alive = true
				break
		if not has_alive:
			continue
		var dz := absi(z - unit.z_level)
		if dz < best_delta:
			best_delta = dz
			best_z = z

	if best_z == unit.z_level:
		return FAILURE

	if em.transfer_enemy_to_layer(unit, best_z):
		return SUCCESS
	return FAILURE
