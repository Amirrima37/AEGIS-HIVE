class_name RepairDepot
extends Node

signal building_repaired(building: Building, amount: int)

var building_manager: BuildingManager = null
var default_repair_rate: float = 50.0 # HP в секунду

var _scan_timer: float = 0.0
const SCAN_INTERVAL: float = 0.5

var _cached_depots: Array[Building] = []
var _damaged_buildings_by_layer: Dictionary = {} # int -> Array[Building]
var _cache_dirty: bool = true
var _signals_connected: bool = false
var _cached_bm: BuildingManager = null

func _init(p_building_manager: BuildingManager = null) -> void:
	building_manager = p_building_manager

func _ready() -> void:
	_connect_cache_signals()
	_cache_dirty = true

func _connect_cache_signals() -> void:
	if _signals_connected or EventBus == null:
		return
	if EventBus.has_signal("building_placed"):
		EventBus.building_placed.connect(_on_building_placed_or_removed)
	if EventBus.has_signal("building_removed"):
		EventBus.building_removed.connect(_on_building_removed)
	if EventBus.has_signal("building_damaged"):
		EventBus.building_damaged.connect(_on_building_damaged)
	if EventBus.has_signal("building_repaired"):
		EventBus.building_repaired.connect(_on_building_repaired)
	if EventBus.has_signal("layer_removed"):
		EventBus.layer_removed.connect(_on_layer_removed)
	_signals_connected = true

func _on_building_placed_or_removed(b: Node2D) -> void:
	if is_instance_valid(b) and "data" in b and b.data:
		if b.data.defense_role == "repair" or b.data.id == &"repair_depot":
			_cache_dirty = true
			return
		if "current_hp" in b and b.current_hp > 0 and b.current_hp < b.get_max_hp():
			_track_damaged_building(b as Building)

func _on_building_removed(b: Node2D) -> void:
	if is_instance_valid(b) and b is Building:
		_cached_depots.erase(b)
		var z: int = b.z_level
		if _damaged_buildings_by_layer.has(z):
			_damaged_buildings_by_layer[z].erase(b)
	else:
		_cache_dirty = true

func _on_building_damaged(b: Node2D, _amount: int, current_hp: int) -> void:
	if not is_instance_valid(b) or not (b is Building) or b.data == null:
		return
	var bld := b as Building
	if current_hp <= 0 or current_hp >= bld.get_max_hp():
		if _damaged_buildings_by_layer.has(bld.z_level):
			_damaged_buildings_by_layer[bld.z_level].erase(bld)
	else:
		_track_damaged_building(bld)

func _on_building_repaired(b: Node2D, _amount: int) -> void:
	if not is_instance_valid(b) or not (b is Building) or b.data == null:
		return
	var bld := b as Building
	if bld.current_hp <= 0 or bld.current_hp >= bld.get_max_hp():
		if _damaged_buildings_by_layer.has(bld.z_level):
			_damaged_buildings_by_layer[bld.z_level].erase(bld)

func _on_layer_removed(z: int) -> void:
	_damaged_buildings_by_layer.erase(z)
	_cache_dirty = true

func _track_damaged_building(bld: Building) -> void:
	if not is_instance_valid(bld) or bld.data == null:
		return
	var z := bld.z_level
	if not _damaged_buildings_by_layer.has(z):
		var arr: Array[Building] = []
		_damaged_buildings_by_layer[z] = arr
	if not _damaged_buildings_by_layer[z].has(bld):
		_damaged_buildings_by_layer[z].append(bld)

func _ensure_cache() -> void:
	var bm = _get_building_manager()
	if bm != _cached_bm:
		_cached_bm = bm
		_cache_dirty = true
	if not _signals_connected:
		if is_inside_tree():
			_connect_cache_signals()
		else:
			_cache_dirty = true
	if not _cache_dirty:
		return
	_rebuild_cache(bm)

func _rebuild_cache(bm: BuildingManager) -> void:
	_cached_depots.clear()
	_damaged_buildings_by_layer.clear()
	if bm == null:
		_cache_dirty = false
		return
	for b in bm.get_all_buildings():
		if not is_instance_valid(b) or b.data == null:
			continue
		if b.data.defense_role == "repair" or b.data.id == &"repair_depot":
			_cached_depots.append(b)
		if b.current_hp > 0 and b.current_hp < b.get_max_hp():
			_track_damaged_building(b)
	_cache_dirty = false

func _get_building_manager() -> BuildingManager:
	if building_manager and is_instance_valid(building_manager):
		return building_manager
	if is_inside_tree():
		building_manager = get_tree().root.find_child("BuildingManager", true, false)
		return building_manager
	return null

func _process(delta: float) -> void:
	if GameState and (GameState.is_paused or GameState.game_speed <= 0.0):
		return
	var speed = GameState.game_speed if GameState else 1.0
	_scan_timer += delta * speed
	if _scan_timer >= SCAN_INTERVAL:
		run(_scan_timer)
		_scan_timer = 0.0

## Выполнить цикл сканирования и ремонта поврежденных объектов
func run(delta: float = SCAN_INTERVAL) -> int:
	var bm = _get_building_manager()
	if bm == null:
		return 0
		
	var depots = get_all_depots()
	var total_healed = 0
	
	for depot in depots:
		if not is_instance_valid(depot) or depot.data == null or depot.current_hp <= 0:
			continue
		if not depot.is_operational or not depot.connected_to_power:
			continue
			
		var range_tiles = depot.data.repair_range if depot.data.repair_range > 0.0 else 8.0
		var rate = depot.data.repair_rate if depot.data.repair_rate > 0.0 else default_repair_rate
		var eff = depot.get_efficiency() if depot.has_method("get_efficiency") else 1.0
		var max_heal_tick = int(ceil(rate * eff * delta))
		if max_heal_tick <= 0:
			continue
		
		# Найти наиболее поврежденное здание (не руины!) на этом же ярусе в радиусе действия
		var target = _find_most_damaged_in_range(depot, range_tiles)
		if target != null:
			var missing_hp = target.get_max_hp() - target.current_hp
			var heal_amount = min(missing_hp, max_heal_tick)
			
			# Требуются материалы для ремонта (1 единица материалов на каждые 25 HP)
			var mat_needed = max(1, int(ceil(heal_amount / 25.0)))
			if ResourceManager.can_afford({"materials": mat_needed}):
				ResourceManager.spend({"materials": mat_needed})
				target.current_hp += heal_amount
				target.update_operational_state()
				total_healed += heal_amount
				
				building_repaired.emit(target, heal_amount)
				if EventBus and EventBus.has_signal("building_repaired"):
					EventBus.building_repaired.emit(target, heal_amount)
					
	return total_healed

func get_all_depots() -> Array[Building]:
	_ensure_cache()
	var result: Array[Building] = []
	for d in _cached_depots:
		if is_instance_valid(d):
			result.append(d)
	return result

func _find_most_damaged_in_range(depot: Building, range_tiles: float) -> Building:
	_ensure_cache()
	if not _damaged_buildings_by_layer.has(depot.z_level):
		return null
	var layer_damaged: Array = _damaged_buildings_by_layer[depot.z_level]
	if layer_damaged.is_empty():
		return null
		
	var depot_size = depot.data.tile_size if depot.data else Vector2i(1, 1)
	var depot_pos = Vector2(depot.grid_position) + Vector2(depot_size) * 0.5
	var best_building: Building = null
	var lowest_hp_ratio = 1.0
	var stale: Array[Building] = []
	
	for b in layer_damaged:
		if not is_instance_valid(b) or b.data == null or b.current_hp <= 0 or b.current_hp >= b.get_max_hp():
			stale.append(b)
			continue
			
		var b_size = b.data.tile_size if b.data else Vector2i(1, 1)
		var b_pos = Vector2(b.grid_position) + Vector2(b_size) * 0.5
		if depot_pos.distance_to(b_pos) <= range_tiles:
			var ratio = float(b.current_hp) / float(b.get_max_hp())
			if ratio < lowest_hp_ratio:
				lowest_hp_ratio = ratio
				best_building = b
	
	for s in stale:
		layer_damaged.erase(s)
		
	return best_building
