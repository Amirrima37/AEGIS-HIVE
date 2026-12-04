class_name BuildingManager
extends Node2D

const PILLAR_SUPPORT_RADIUS: float = 5.5

@export var layer_manager: Node = null
@onready var occupancy: OccupancyGrid = $OccupancyGrid

var _buildings_by_chunk: Dictionary = {} # Vector3i -> Dictionary[Building, bool]
var _buildings: Dictionary = {} # int (z) -> Array[Building]

func _ready() -> void:
	if occupancy == null:
		var child = get_node_or_null("OccupancyGrid")
		if child is OccupancyGrid:
			occupancy = child
		else:
			occupancy = OccupancyGrid.new()
			occupancy.name = "OccupancyGrid"
			add_child(occupancy)
	
	_find_layer_manager()
	if occupancy:
		occupancy.init_grid(layer_manager)
		
	if EventBus:
		EventBus.layer_removed.connect(_on_layer_removed)
		if EventBus.has_signal("tech_effect_applied"):
			EventBus.tech_effect_applied.connect(_on_tech_effect_applied)

func _on_tech_effect_applied(tech_id: StringName) -> void:
	if tech_id == &"reinforced_pillars":
		for b in get_all_buildings():
			if is_instance_valid(b) and b.data and b.data.id == &"support_pillar":
				var boosted_hp := int(round(float(b.data.max_hp) * 1.5))
				var delta_hp := maxi(0, boosted_hp - b.get_max_hp())
				b.max_hp_override = boosted_hp
				if b.current_hp > 0:
					b.current_hp = mini(boosted_hp, b.current_hp + delta_hp)
				b.update_operational_state()
	elif tech_id == &"resonant_shields":
		for b in get_all_buildings():
			if is_instance_valid(b) and b.data and (b.data.defense_role == "shield" or b.data.id in [&"shield_generator", &"planetary_shield"]):
				var boosted_hp := int(round(float(b.data.max_hp) * 1.5))
				var delta_hp := maxi(0, boosted_hp - b.get_max_hp())
				b.max_hp_override = boosted_hp
				if b.current_hp > 0:
					b.current_hp = mini(boosted_hp, b.current_hp + delta_hp)
				b.update_operational_state()

func get_effective_pillar_support_radius() -> float:
	if GameState and GameState.is_tech_unlocked(&"reinforced_pillars"):
		return PILLAR_SUPPORT_RADIUS + 1.0
	return PILLAR_SUPPORT_RADIUS

func _find_layer_manager() -> void:
	if layer_manager and is_instance_valid(layer_manager):
		return
	if is_inside_tree():
		layer_manager = get_tree().root.find_child("LayerManager", true, false)

func _on_layer_removed(z: int) -> void:
	if _buildings.has(z):
		for b in _buildings[z]:
			if is_instance_valid(b):
				b.queue_free()
		_buildings.erase(z)

func place_building(data: BuildingData, pos: Vector2i, z: int, orientation: int = 0) -> Building:
	if data == null:
		push_warning("place_building called with null data")
		return null
	
	_find_layer_manager()
	if occupancy:
		occupancy.init_grid(layer_manager)
	
	# Check layer constraints
	if data.allowed_layers == "surface_only" and z != 0:
		push_warning("Building %s is only allowed on surface layer (z=0)" % data.id)
		return null
	if (data.allowed_layers == "underground_only" or data.allowed_layers == "below") and z >= 0:
		push_warning("Building %s is only allowed on underground layers (z<0)" % data.id)
		return null
	if data.allowed_layers == "above_only" and z <= 0:
		push_warning("Building %s is only allowed on upper platform layers (z>0)" % data.id)
		return null

	# Check tech unlock gate (e.g. megaprojects)
	if data.required_tech_id != &"":
		var is_unl_t := GameState != null and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
		if not is_unl_t and not GameState.is_tech_unlocked(data.required_tech_id):
			push_warning("Building %s requires technology %s" % [data.id, data.required_tech_id])
			return null
		
	# Unique building check (command center can only exist once in the world)
	if data.id == &"command_center" and get_building_count(&"command_center") > 0:
		push_warning("Command Center already exists!")
		return null
		
	# Check tile occupancy
	if occupancy and not occupancy.is_area_free(z, pos, data.tile_size):
		return null
		
	# Check resources
	var costs = {
		"ore": data.cost_ore,
		"materials": data.cost_materials
	}
	if data.cost_energy_initial > 0:
		costs["energy"] = data.cost_energy_initial
	if not ResourceManager.can_afford(costs):
		return null
		
	# Deduct resources
	if not ResourceManager.spend(costs):
		return null
		
	# Instantiate building
	var building: Building
	if data.custom_script != null:
		building = data.custom_script.new()
	elif data.id == &"defense_wall" or data.defense_role == "wall":
		building = WallNode.new()
	else:
		building = Building.new()
		
	building.name = "%s_%d_%d_%d" % [data.id, z, pos.x, pos.y]
	building.orientation_step = orientation if data.supports_rotation else 0
	if data.id == &"support_pillar" and GameState and GameState.is_tech_unlocked(&"reinforced_pillars"):
		building.max_hp_override = int(round(float(data.max_hp) * 1.5))
	elif (data.defense_role == "shield" or data.id in [&"shield_generator", &"planetary_shield"]) and GameState and GameState.is_tech_unlocked(&"resonant_shields"):
		building.max_hp_override = int(round(float(data.max_hp) * 1.5))

	var is_megaproject := (data.visual_cluster_group == &"megaproject")
	if is_megaproject and EventBus and EventBus.has_signal("megaproject_started"):
		EventBus.megaproject_started.emit(data.id)
	
	var tml: TileMapLayer = null
	if layer_manager and "layers" in layer_manager and layer_manager.layers.has(z):
		tml = layer_manager.layers[z].tile_map_layer
		
	if tml:
		var buildings_container = tml.get_node_or_null("Buildings")
		if buildings_container == null:
			buildings_container = Node2D.new()
			buildings_container.name = "Buildings"
			buildings_container.y_sort_enabled = true
			buildings_container.z_index = 1
			tml.add_child(buildings_container)
		buildings_container.add_child(building)
		building.init(data, pos, z, tml)
	else:
		add_child(building)
		building.init(data, pos, z)
		
	# Register in buildings list
	if not _buildings.has(z):
		_buildings[z] = []
	_buildings[z].append(building)
	var chunk := _building_chunk(pos, z)
	if not _buildings_by_chunk.has(chunk):
		_buildings_by_chunk[chunk] = {}
	_buildings_by_chunk[chunk][building] = true
	
	# Register in OccupancyGrid
	if occupancy:
		occupancy.occupy(z, pos, data.tile_size, building)
		
	EventBus.building_placed.emit(building)
	if is_megaproject and EventBus and EventBus.has_signal("megaproject_completed"):
		EventBus.megaproject_completed.emit(data.id)
	return building

func remove_building(building: Building) -> void:
	if not is_instance_valid(building):
		return
		
	var z = building.z_level
	var pos = building.grid_position
	var size = building.data.tile_size if building.data else Vector2i(1, 1)
	
	# Refund resources
	var refund = building.get_refund()
	ResourceManager.produce(refund)
	
	# Vacate grid
	if occupancy:
		occupancy.vacate(z, pos, size)
		
	# Remove from registry
	if _buildings.has(z):
		_buildings[z].erase(building)
	var chunk := _building_chunk(pos, z)
	if _buildings_by_chunk.has(chunk):
		_buildings_by_chunk[chunk].erase(building)
		if _buildings_by_chunk[chunk].is_empty():
			_buildings_by_chunk.erase(chunk)
		
	EventBus.building_removed.emit(building)
	building.queue_free()

func _building_chunk(pos: Vector2i, z: int) -> Vector3i:
	return Vector3i(floori(float(pos.x) / OccupancyGrid.CHUNK_SIZE), floori(float(pos.y) / OccupancyGrid.CHUNK_SIZE), z)

func get_chunk_dicts_in_rect(z: int, bounds: Rect2i) -> Array:
	var buckets: Array = []
	var first := _building_chunk(bounds.position, z)
	var last := _building_chunk(bounds.end - Vector2i.ONE, z)
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			var chunk_dict = _buildings_by_chunk.get(Vector3i(x, y, z))
			if chunk_dict != null and not chunk_dict.is_empty():
				buckets.append(chunk_dict)
	return buckets

func get_buildings_in_rect(z: int, bounds: Rect2i) -> Array[Building]:
	var buildings: Array[Building] = []
	var first := _building_chunk(bounds.position, z)
	var last := _building_chunk(bounds.end - Vector2i.ONE, z)
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			var chunk_dict = _buildings_by_chunk.get(Vector3i(x, y, z))
			if chunk_dict == null:
				continue
			for b in chunk_dict:
				if is_instance_valid(b) and bounds.has_point(b.grid_position):
					buildings.append(b)
	return buildings

func get_buildings_on_layer(z: int) -> Array[Building]:
	var result: Array[Building] = []
	if not _buildings.has(z):
		return result
	for b in _buildings[z]:
		if is_instance_valid(b):
			result.append(b)
	return result

func get_building_at(z: int, pos: Vector2i) -> Building:
	if occupancy:
		return occupancy.get_building_at(z, pos) as Building
	return null

func get_all_buildings() -> Array[Building]:
	var result: Array[Building] = []
	for z in _buildings.keys():
		for b in _buildings[z]:
			if is_instance_valid(b):
				result.append(b)
	return result

func get_building_count(id: StringName) -> int:
	var count = 0
	for b in get_all_buildings():
		if b.data and b.data.id == id:
			count += 1
	return count

func get_support_pillars_on_layer(z: int) -> Array[Building]:
	var pillars: Array[Building] = []
	for b in get_buildings_on_layer(z):
		if is_instance_valid(b) and b.data and b.data.unlocks_layer_above and b.current_hp > 0 and b.is_operational:
			pillars.append(b)
	return pillars

func is_position_supported(target_z: int, grid_pos: Vector2i, tile_size: Vector2i = Vector2i(1, 1), visited_layers: Dictionary = {}) -> bool:
	if target_z <= 0:
		return true
	if visited_layers.has(target_z):
		return false
	var next_visited := visited_layers.duplicate()
	next_visited[target_z] = true

	var pillars := get_support_pillars_on_layer(target_z - 1)
	if pillars.is_empty():
		return false

	var eff_radius := get_effective_pillar_support_radius()
	var sx := maxi(1, tile_size.x)
	var sy := maxi(1, tile_size.y)
	for p in pillars:
		if (target_z - 1) > 0:
			var p_size := p.data.tile_size if p.data else Vector2i(1, 1)
			if not is_position_supported(target_z - 1, p.grid_position, p_size, next_visited):
				continue
		var p_center := Vector2(p.grid_position) + Vector2(p.data.tile_size if p.data else Vector2i(1, 1)) * 0.5
		var all_tiles_covered := true
		for dx in range(sx):
			for dy in range(sy):
				var tile_center := Vector2(grid_pos + Vector2i(dx, dy)) + Vector2(0.5, 0.5)
				if p_center.distance_to(tile_center) > eff_radius:
					all_tiles_covered = false
					break
			if not all_tiles_covered:
				break
		if all_tiles_covered:
			return true
	return false

func is_building_supported(building: Building) -> bool:
	if not is_instance_valid(building) or building.z_level <= 0:
		return true
	if GameState and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode():
		return true
	var sz := building.data.tile_size if building.data else Vector2i(1, 1)
	return is_position_supported(building.z_level, building.grid_position, sz)

func has_structural_support(target_z: int) -> bool:
	# Check layer directly below target_z (z - 1) for operational support pillar
	return not get_support_pillars_on_layer(target_z - 1).is_empty()

func has_excavation_rig(target_z: int) -> bool:
	# Check layer directly above target_z (z + 1) for excavation rig
	var drill_layer = target_z + 1
	var list = get_buildings_on_layer(drill_layer)
	for b in list:
		if b.data and b.data.unlocks_layer_below and b.is_operational:
			return true
	return false

func spawn_starting_command_center() -> Building:
	if get_building_count(&"command_center") > 0:
		return null
	var cc_res_path = "res://data/buildings/command_center.tres"
	if not ResourceLoader.exists(cc_res_path):
		return null
	var cc_data = load(cc_res_path) as BuildingData
	if not cc_data:
		return null
	# Place at center of z=0
	return place_building(cc_data, Vector2i(-1, -1), 0)
