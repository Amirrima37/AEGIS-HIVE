class_name CataclysmController
extends Node

signal acid_contact(building: Building)
signal seismic_contact(building: Building)

@export var layer_manager: LayerManager = null
@export var building_manager: BuildingManager = null
@export var defense_system: DefenseSystem = null
@export var network_manager: NetworkManager = null

var occupancy: OccupancyGrid = null

var active_ion_storm_ticks: int = 0
var active_ion_storm_timer: float = 0.0
var active_acid_rain_ticks: int = 0
var active_seismic_ticks: int = 0

var _acid_damage_per_tick: int = 45
var _active_hazards: Array[CataclysmHazard] = []
var _hazard_positions: Dictionary = {} # String "type:z:x:y" -> CataclysmHazard
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_find_dependencies()
	if EventBus:
		if EventBus.has_signal("tick"):
			EventBus.tick.connect(_on_tick)
		if EventBus.has_signal("layer_removed"):
			EventBus.layer_removed.connect(_on_layer_removed)

func _find_dependencies() -> void:
	if (layer_manager == null or not is_instance_valid(layer_manager)) and is_inside_tree():
		layer_manager = get_tree().root.find_child("LayerManager", true, false)
	if (building_manager == null or not is_instance_valid(building_manager)) and is_inside_tree():
		building_manager = get_tree().root.find_child("BuildingManager", true, false)
	if (defense_system == null or not is_instance_valid(defense_system)) and is_inside_tree():
		defense_system = get_tree().root.find_child("DefenseSystem", true, false)
	if (network_manager == null or not is_instance_valid(network_manager)) and is_inside_tree():
		network_manager = get_tree().root.find_child("NetworkManager", true, false)
	if (occupancy == null or not is_instance_valid(occupancy)) and building_manager:
		occupancy = building_manager.occupancy

func _on_layer_removed(z: int) -> void:
	var to_remove: Array[CataclysmHazard] = []
	for h in _active_hazards:
		if not is_instance_valid(h) or h.z_level == z:
			to_remove.append(h)
	for h in to_remove:
		_remove_hazard(h, false)

func _on_tick(_tick_count: int) -> void:
	process_cataclysm_tick()

func process_cataclysm_tick() -> void:
	_find_dependencies()

	if active_acid_rain_ticks > 0:
		active_acid_rain_ticks -= 1
		if active_acid_rain_ticks > 0:
			_apply_acid_rain_strike(_acid_damage_per_tick)
		if active_acid_rain_ticks <= 0:
			if EventBus and EventBus.has_signal("cataclysm_ended"):
				EventBus.cataclysm_ended.emit("acid_rain")

	if active_ion_storm_ticks > 0:
		active_ion_storm_ticks -= 1
		active_ion_storm_timer = float(active_ion_storm_ticks)
		if active_ion_storm_ticks <= 0:
			if network_manager:
				network_manager.recalculate_all(true)
			if EventBus and EventBus.has_signal("cataclysm_ended"):
				EventBus.cataclysm_ended.emit("ion_storm")

	if active_seismic_ticks > 0:
		active_seismic_ticks -= 1
		if active_seismic_ticks <= 0:
			if EventBus and EventBus.has_signal("cataclysm_ended"):
				EventBus.cataclysm_ended.emit("seismic_quake")

	# Tick hazard decals & temporary seismic blocks
	var expired: Array[CataclysmHazard] = []
	for h in _active_hazards:
		if not is_instance_valid(h):
			expired.append(h)
			continue
		if h.tick_down():
			expired.append(h)
	for h in expired:
		_remove_hazard(h, true)

func start_seismic_quake(target_z: int = 999) -> int:
	_find_dependencies()
	var z := target_z
	if z == 999:
		z = 0
		if layer_manager and layer_manager.has_method("get_existing_z_levels"):
			var underground: Array[int] = []
			for lvl in layer_manager.get_existing_z_levels():
				if int(lvl) < 0:
					underground.append(int(lvl))
			if not underground.is_empty():
				underground.sort()
				z = underground[0]

	active_seismic_ticks = 6

	# 1. Damage structural pillars, excavation rigs, and industry on target layer (and z=0 rigs if underground quake)
	if building_manager:
		var damage_layers: Array[int] = [z]
		if z < 0 and not damage_layers.has(0):
			damage_layers.append(0)
		for dmg_z in damage_layers:
			for b in building_manager.get_buildings_on_layer(dmg_z):
				if not is_instance_valid(b) or b.data == null or b.current_hp <= 0:
					continue
				if b.data.id == &"command_center":
					continue
				var is_target := false
				if dmg_z == z:
					if b.data.is_structural or b.data.id in [&"support_pillar", &"excavation_rig", &"quarry", &"factory", &"munitions_factory", &"warehouse"]:
						is_target = true
				else:
					# Surface excavation rigs feeding underground layer also suffer tremor stress
					if b.data.id == &"excavation_rig" or b.data.is_structural:
						is_target = true
				if is_target:
					var ratio := _rng.randf_range(0.15, 0.25)
					var dmg := maxi(1, int(ceil(float(b.data.max_hp) * ratio)))
					seismic_contact.emit(b)
					b.take_damage(dmg)

	# 2. Spawn 2-4 seismic fissures (2x2) blocking movement temporarily
	if layer_manager and layer_manager.layers.has(z):
		var tml: TileMapLayer = layer_manager.layers[z].tile_map_layer
		if tml:
			var free_spots: Array[Vector2i] = []
			var used := tml.get_used_cells()
			for c in used:
				if occupancy and occupancy.is_area_free(z, c, Vector2i(2, 2)):
					free_spots.append(c)
			var fissure_count := _rng.randi_range(2, 4)
			var spawned := 0
			while spawned < fissure_count and not free_spots.is_empty():
				var idx := _rng.randi_range(0, free_spots.size() - 1)
				var spot: Vector2i = free_spots[idx]
				free_spots.remove_at(idx)
				var haz := _spawn_hazard("seismic_fissure", z, spot, 6)
				if haz and occupancy:
					for dx in range(2):
						for dy in range(2):
							occupancy.set_blocked(z, spot + Vector2i(dx, dy), true)
				spawned += 1

	# 3. Trigger structural integrity validation
	if layer_manager and layer_manager.has_method("validate_structural_integrity"):
		layer_manager.validate_structural_integrity()

	if EventBus and EventBus.has_signal("cataclysm_started"):
		EventBus.cataclysm_started.emit("seismic_quake", z)
	return z

func start_ion_storm(duration_ticks: int = 5) -> void:
	_find_dependencies()
	active_ion_storm_ticks = maxi(1, duration_ticks)
	active_ion_storm_timer = float(active_ion_storm_ticks)
	if EventBus and EventBus.has_signal("cataclysm_started"):
		EventBus.cataclysm_started.emit("ion_storm", 0)
	if network_manager:
		network_manager.recalculate_all(true)

func is_tile_ion_disrupted(z: int, pos: Vector2i) -> bool:
	if active_ion_storm_ticks <= 0:
		return false
	if z < 0:
		return false
	if defense_system:
		if defense_system.shield_controller and defense_system.shield_controller.is_position_shielded(z, pos):
			return false
		if defense_system.has_method("is_position_armor_covered") and defense_system.is_position_armor_covered(z, pos):
			return false
	return true

func start_acid_rain(duration_ticks: int = 5, damage_per_tick: int = 45) -> void:
	_find_dependencies()
	active_acid_rain_ticks = maxi(1, duration_ticks)
	_acid_damage_per_tick = maxi(1, damage_per_tick)
	if EventBus and EventBus.has_signal("cataclysm_started"):
		EventBus.cataclysm_started.emit("acid_rain", 0)
	_apply_acid_rain_strike(_acid_damage_per_tick)

func _apply_acid_rain_strike(dmg: int) -> void:
	_find_dependencies()
	if building_manager == null:
		return
	# Find the topmost non-armor-deck building occupying each XY column with z >= 0
	var top_by_col: Dictionary = {} # Vector2i -> Building
	for b in building_manager.get_all_buildings():
		if not is_instance_valid(b) or b.data == null or b.current_hp <= 0:
			continue
		if b.z_level < 0:
			continue
		if b.data.defense_role == "armor_deck" or b.data.id == &"armor_deck":
			continue
		var sz := b.data.tile_size if b.data else Vector2i(1, 1)
		for dx in range(maxi(1, sz.x)):
			for dy in range(maxi(1, sz.y)):
				var col: Vector2i = b.grid_position + Vector2i(dx, dy)
				if not top_by_col.has(col) or b.z_level > top_by_col[col].z_level:
					top_by_col[col] = b

	var cols_by_building: Dictionary = {} # Building -> Array[Vector2i]
	var targets: Array[Building] = []
	for col in top_by_col.keys():
		var top_b: Building = top_by_col[col]
		if not cols_by_building.has(top_b):
			cols_by_building[top_b] = []
			targets.append(top_b)
		cols_by_building[top_b].append(col)
	if targets.is_empty():
		return

	# Strike up to 10 exposed buildings per pulse (deterministic / capped so big cities degrade fairly)
	if targets.size() > 10:
		targets.shuffle()
		targets.resize(10)

	for b in targets:
		if not is_instance_valid(b) or b.current_hp <= 0:
			continue
		var cols: Array = cols_by_building.get(b, [b.grid_position])
		var hit_col: Vector2i = cols[0]
		if defense_system and defense_system.has_method("is_position_armor_covered"):
			for c in cols:
				if not defense_system.is_position_armor_covered(b.z_level, c):
					hit_col = c
					break
		var rem := dmg
		if defense_system and defense_system.has_method("absorb_overhead_damage"):
			rem = defense_system.absorb_overhead_damage(b.z_level, hit_col, dmg)
		if rem > 0:
			acid_contact.emit(b)
			b.take_damage(rem)
			_spawn_hazard("acid_crater", b.z_level, hit_col, 6)

func _spawn_hazard(hazard_type: String, z: int, pos: Vector2i, duration_ticks: int) -> CataclysmHazard:
	var key := "%s:%d:%d:%d" % [hazard_type, z, pos.x, pos.y]
	if _hazard_positions.has(key) and is_instance_valid(_hazard_positions[key]):
		var existing := _hazard_positions[key] as CataclysmHazard
		existing.remaining_ticks = maxi(existing.remaining_ticks, duration_ticks)
		return existing

	var tml: TileMapLayer = null
	if layer_manager and layer_manager.layers.has(z):
		tml = layer_manager.layers[z].tile_map_layer
	if tml == null:
		return null

	var hazard := CataclysmHazard.new()
	hazard.name = "Hazard_%s_%d_%d_%d" % [hazard_type, z, pos.x, pos.y]
	var container := tml.get_node_or_null("Buildings")
	if container == null:
		container = tml
	container.add_child(hazard)
	hazard.init(hazard_type, pos, z, duration_ticks, tml)

	_active_hazards.append(hazard)
	_hazard_positions[key] = hazard
	return hazard

func _remove_hazard(hazard: CataclysmHazard, unblock: bool) -> void:
	_active_hazards.erase(hazard)
	var key := "%s:%d:%d:%d" % [hazard.hazard_type, hazard.z_level, hazard.grid_position.x, hazard.grid_position.y]
	_hazard_positions.erase(key)
	if unblock and is_instance_valid(hazard) and hazard.blocks_movement and occupancy:
		for dx in range(hazard.tile_size.x):
			for dy in range(hazard.tile_size.y):
				var p := hazard.grid_position + Vector2i(dx, dy)
				var b: Node = occupancy.get_building_at(hazard.z_level, p)
				var solid_b: bool = b != null and is_instance_valid(b) and ((b is WallNode and b.current_hp > 0) or ("data" in b and b.data != null and b.data.is_solid and b.current_hp > 0))
				if not solid_b:
					occupancy.set_blocked(hazard.z_level, p, false)
	if is_instance_valid(hazard):
		hazard.queue_free()

func get_active_hazards(hazard_type: String = "") -> Array[CataclysmHazard]:
	var res: Array[CataclysmHazard] = []
	for h in _active_hazards:
		if not is_instance_valid(h):
			continue
		if hazard_type == "" or h.hazard_type == hazard_type:
			res.append(h)
	return res

func clear_all_cataclysms() -> void:
	var ended: Array[String] = []
	if active_ion_storm_ticks > 0:
		ended.append("ion_storm")
	if active_acid_rain_ticks > 0:
		ended.append("acid_rain")
	if active_seismic_ticks > 0:
		ended.append("seismic_quake")
	active_ion_storm_ticks = 0
	active_ion_storm_timer = 0.0
	active_acid_rain_ticks = 0
	active_seismic_ticks = 0
	var copy := _active_hazards.duplicate()
	for h in copy:
		_remove_hazard(h, true)
	if network_manager:
		network_manager.recalculate_all(true)
	for kind in ended:
		EventBus.cataclysm_ended.emit(kind)
