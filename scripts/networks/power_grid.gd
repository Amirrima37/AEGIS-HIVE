class_name PowerGrid
extends NetworkGraph

@export var shaft_elevator: ShaftElevator = null
@export var occupancy: OccupancyGrid = null
@export var cataclysm_controller: Node = null

func get_effective_connection_range(b: Building) -> int:
	var base_range := b.data.connection_range if (b != null and b.data != null) else 1
	if b != null and b.data != null and b.data.network_type == "power_cable":
		if GameState and GameState.is_tech_unlocked(&"cable_resonance"):
			base_range += 1
	if GameState and GameState.is_tech_unlocked(&"cascade_network") and is_power_conductor(b):
		base_range = maxi(base_range, 2)
	return maxi(1, base_range)

func _get_cataclysm_controller() -> Node:
	if cataclysm_controller and is_instance_valid(cataclysm_controller):
		return cataclysm_controller
	if is_inside_tree():
		cataclysm_controller = get_tree().root.find_child("CataclysmController", true, false)
		return cataclysm_controller
	return null

func _is_building_ion_disrupted(b: Building) -> bool:
	if b != null and b.data != null:
		# Резонантные щиты: устойчивость генераторов щита к ионному шторму
		if GameState and GameState.is_tech_unlocked(&"resonant_shields"):
			if b.data.defense_role == "shield" or b.data.id in [&"shield_generator", &"planetary_shield"]:
				return false
		# Сверхпроводимость: устойчивость силовых кабелей к ионному шторму
		if GameState and GameState.is_tech_unlocked(&"superconductivity"):
			if b.data.network_type == "power_cable":
				return false
	var cc := _get_cataclysm_controller()
	if cc == null or not cc.has_method("is_tile_ion_disrupted"):
		return false
	var sz := b.data.tile_size if b.data else Vector2i(1, 1)
	for dx in range(maxi(1, sz.x)):
		for dy in range(maxi(1, sz.y)):
			if cc.is_tile_ion_disrupted(b.z_level, b.grid_position + Vector2i(dx, dy)):
				return true
	return false

func is_power_conductor(b: Building) -> bool:
	if not is_instance_valid(b) or b.data == null:
		return false
	var nt = b.data.network_type
	return nt in ["power_source", "power_cable", "elevator"]

func is_valid_power_node(b: Building) -> bool:
	if not is_instance_valid(b) or b.data == null:
		return false
	var nt = b.data.network_type
	if nt in ["power_source", "power_cable", "power_consumer", "elevator"]:
		return true
	if b.data.energy_production > 0 or b.data.energy_consumption > 0:
		return true
	return false

func recalculate_grid(all_buildings: Array[Building]) -> void:
	clear()
	
	# 1. Filter and add valid power nodes
	var power_buildings: Array[Building] = []
	for b in all_buildings:
		if is_valid_power_node(b):
			power_buildings.append(b)
			add_node(b)
			
	# 2. Add edges between adjacent buildings on the same layer (extended by cable_resonance / cascade_network)
	# At least one building must be a power conductor (source, cable, elevator)
	if occupancy:
		# Оптимальный поиск O(N) через пространственный периметр OccupancyGrid
		for b1 in power_buildings:
			var z = b1.z_level
			var origin = b1.grid_position
			var size = b1.data.tile_size if b1.data else Vector2i(1, 1)
			var reach := get_effective_connection_range(b1)

			if reach <= 1:
				# Верх и низ периметра
				for x in range(origin.x, origin.x + size.x):
					var top_b = occupancy.get_building_at(z, Vector2i(x, origin.y - 1)) as Building
					if top_b and top_b != b1 and is_valid_power_node(top_b):
						if is_power_conductor(b1) or is_power_conductor(top_b):
							add_edge(b1, top_b)
					var bot_b = occupancy.get_building_at(z, Vector2i(x, origin.y + size.y)) as Building
					if bot_b and bot_b != b1 and is_valid_power_node(bot_b):
						if is_power_conductor(b1) or is_power_conductor(bot_b):
							add_edge(b1, bot_b)
							
				# Лево и право периметра
				for y in range(origin.y, origin.y + size.y):
					var left_b = occupancy.get_building_at(z, Vector2i(origin.x - 1, y)) as Building
					if left_b and left_b != b1 and is_valid_power_node(left_b):
						if is_power_conductor(b1) or is_power_conductor(left_b):
							add_edge(b1, left_b)
					var right_b = occupancy.get_building_at(z, Vector2i(origin.x + size.x, y)) as Building
					if right_b and right_b != b1 and is_valid_power_node(right_b):
						if is_power_conductor(b1) or is_power_conductor(right_b):
							add_edge(b1, right_b)

				# 4 диагональных угла периметра (подключение энергосети по диагонали)
				var diag_corners := [
					Vector2i(origin.x - 1, origin.y - 1),
					Vector2i(origin.x + size.x, origin.y - 1),
					Vector2i(origin.x - 1, origin.y + size.y),
					Vector2i(origin.x + size.x, origin.y + size.y)
				]
				for corner_pos in diag_corners:
					var diag_b = occupancy.get_building_at(z, corner_pos) as Building
					if diag_b and diag_b != b1 and is_valid_power_node(diag_b):
						if is_power_conductor(b1) or is_power_conductor(diag_b):
							add_edge(b1, diag_b)
			else:
				# Расширенный радиус подключения (cable_resonance / cascade_network)
				for x in range(origin.x - reach, origin.x + size.x + reach):
					for y in range(origin.y - reach, origin.y + size.y + reach):
						if x >= origin.x and x < origin.x + size.x and y >= origin.y and y < origin.y + size.y:
							continue
						var cand = occupancy.get_building_at(z, Vector2i(x, y)) as Building
						if cand and cand != b1 and is_valid_power_node(cand):
							if is_power_conductor(b1) or is_power_conductor(cand):
								add_edge(b1, cand)
	else:
		# Fallback: попарная проверка, если OccupancyGrid не подключен
		var by_layer: Dictionary = {}
		for b in power_buildings:
			var z = b.z_level
			if not by_layer.has(z):
				by_layer[z] = []
			by_layer[z].append(b)
			
		for z in by_layer.keys():
			var layer_list: Array = by_layer[z]
			var count = layer_list.size()
			for i in range(count):
				var b1 = layer_list[i]
				for j in range(i + 1, count):
					var b2 = layer_list[j]
					if is_power_conductor(b1) or is_power_conductor(b2):
						if are_buildings_adjacent_diagonal(b1, b2):
							add_edge(b1, b2)
					
	# 3. Add vertical elevator bridges
	if shaft_elevator:
		var vert_pairs = shaft_elevator.get_vertical_connections(all_buildings)
		for pair in vert_pairs:
			var e1 = pair[0]
			var e2 = pair[1]
			if is_valid_power_node(e1) and is_valid_power_node(e2):
				add_edge(e1, e2)
				
	# 4. Multi-source BFS from all power_source nodes (blocked by open-air ion-disrupted cables)
	var disrupted_map: Dictionary = {}
	var cc := _get_cataclysm_controller()
	if cc and "active_ion_storm_ticks" in cc and int(cc.active_ion_storm_ticks) > 0:
		for b in power_buildings:
			if is_instance_valid(b) and b.z_level >= 0 and _is_building_ion_disrupted(b):
				disrupted_map[b] = true

	var powered_set: Dictionary = {}
	var disrupted_reachable: Dictionary = {}
	var queue: Array[Building] = []
	
	for b in power_buildings:
		if b.data and b.data.network_type == "power_source" and b.current_hp > 0:
			powered_set[b] = true
			queue.append(b)
			
	while queue.size() > 0:
		var curr = queue.pop_front()
		if not is_instance_valid(curr):
			continue
		if not is_power_conductor(curr):
			continue
		if _adjacency.has(curr):
			for neighbor in _adjacency[curr]:
				if is_instance_valid(neighbor) and neighbor.current_hp > 0:
					if neighbor.data and neighbor.data.network_type == "power_cable" and disrupted_map.get(neighbor, false):
						disrupted_reachable[neighbor] = true
						continue
					if not powered_set.has(neighbor):
						powered_set[neighbor] = true
						if is_power_conductor(neighbor):
							queue.append(neighbor)
						
	# 5. Apply power state to all buildings
	for b in all_buildings:
		if not is_instance_valid(b):
			continue
		var disrupted := false
		if b.data and b.data.network_type == "power_source":
			b.connected_to_power = true
		elif is_valid_power_node(b):
			var is_powered := powered_set.has(b)
			if disrupted_reachable.has(b):
				is_powered = false
				disrupted = true
			elif is_powered and disrupted_map.get(b, false):
				is_powered = false
				disrupted = true
			b.connected_to_power = is_powered
		else:
			b.connected_to_power = true
		if "is_ion_disrupted" in b:
			b.is_ion_disrupted = disrupted
			if b.has_method("refresh_status_badges"):
				b.refresh_status_badges()
			
	if EventBus and EventBus.has_signal("network_updated"):
		EventBus.network_updated.emit("power")

func get_conducting_edges() -> Array:
	var result: Array = []
	for edge in get_all_edges():
		var u := edge[0] as Building
		var v := edge[1] as Building
		if not is_instance_valid(u) or not is_instance_valid(v):
			continue
		if u.current_hp <= 0 or v.current_hp <= 0:
			continue
		if not u.connected_to_power or not v.connected_to_power:
			continue
		if not (is_power_conductor(u) or is_power_conductor(v)):
			continue
		result.append(edge)
	return result
