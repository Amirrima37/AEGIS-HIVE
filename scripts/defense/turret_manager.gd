class_name TurretManager
extends Node2D

signal turret_fired(turret: Node2D, target: Variant)

var building_manager: BuildingManager = null
var ammo_supply: AmmoSupply = null

# Cooldown tracking: Building -> float (seconds remaining until next shot)
var _cooldowns: Dictionary = {}

# Cached turret & sensor registries (updated on building_placed / building_removed)
var _cached_turrets: Array[Building] = []
var _cached_turrets_by_layer: Dictionary = {} # int -> Array[Building]
var _cached_sensors_by_layer: Dictionary = {} # int -> Array[Building]
var _cache_dirty: bool = true
var _signals_connected: bool = false
var _cached_bm: BuildingManager = null

# Tracer pool cap
var _active_tracers: int = 0
const MAX_ACTIVE_TRACERS: int = 48

var _tech_multipliers: Dictionary = {
	"autocannon_damage": 1.0,
	"railgun_damage": 1.0,
	"boss_damage": 1.0
}

func _init(p_building_manager: BuildingManager = null, p_ammo_supply: AmmoSupply = null) -> void:
	building_manager = p_building_manager
	ammo_supply = p_ammo_supply

func _ready() -> void:
	_connect_cache_signals()
	_cache_dirty = true

func _connect_cache_signals() -> void:
	if _signals_connected or EventBus == null:
		return
	if EventBus.has_signal("building_placed"):
		EventBus.building_placed.connect(_on_building_cache_invalidated)
	if EventBus.has_signal("building_removed"):
		EventBus.building_removed.connect(_on_building_cache_invalidated)
	if EventBus.has_signal("layer_removed"):
		EventBus.layer_removed.connect(func(_z): _cache_dirty = true)
	if EventBus.has_signal("tech_effect_applied"):
		EventBus.tech_effect_applied.connect(_on_tech_effect_applied)
	_sync_tech_multipliers()
	_signals_connected = true

func _on_tech_effect_applied(_tech_id: StringName) -> void:
	_sync_tech_multipliers()

func _sync_tech_multipliers() -> void:
	var has_ammo := GameState != null and GameState.is_tech_unlocked(&"improved_ammo")
	var has_heavy := GameState != null and GameState.is_tech_unlocked(&"heavy_caliber")
	var has_xeno := GameState != null and GameState.is_tech_unlocked(&"xeno_integration")
	_tech_multipliers["autocannon_damage"] = 1.25 if has_ammo else 1.0
	_tech_multipliers["railgun_damage"] = 1.30 if has_heavy else 1.0
	_tech_multipliers["boss_damage"] = 1.15 if has_xeno else 1.0

func _is_boss_target(target: Variant) -> bool:
	if target == null:
		return false
	if target is Object:
		if "anomaly_shield_hp" in target:
			return true
		if "data" in target and target.data and "is_boss" in target.data and target.data.is_boss:
			return true
	elif typeof(target) == TYPE_DICTIONARY:
		return bool(target.get("is_boss", false))
	return false

func get_effective_damage(turret: Building, target: Variant = null) -> int:
	if turret == null or turret.data == null:
		return 0
	_sync_tech_multipliers()
	var dmg_f := float(turret.data.attack_damage)
	if turret.data.id == &"autocannon_turret" or turret.data.defense_role == "turret":
		dmg_f *= float(_tech_multipliers.get("autocannon_damage", 1.0))
	elif turret.data.id == &"heavy_railgun" or turret.data.defense_role == "railgun":
		dmg_f *= float(_tech_multipliers.get("railgun_damage", 1.0))
	if _is_boss_target(target):
		dmg_f *= float(_tech_multipliers.get("boss_damage", 1.0))
	return maxi(1, int(round(dmg_f)))

func _on_building_cache_invalidated(b: Node2D = null) -> void:
	if b == null or not is_instance_valid(b) or not ("data" in b) or b.data == null:
		_cache_dirty = true
		return
	var role: String = b.data.defense_role
	var bid: StringName = b.data.id
	if role in ["turret", "railgun", "sensor"] or bid in [&"autocannon_turret", &"heavy_railgun", &"sensor_tower"]:
		_cache_dirty = true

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
	_cached_turrets.clear()
	_cached_turrets_by_layer.clear()
	_cached_sensors_by_layer.clear()
	if bm == null:
		_cache_dirty = false
		return
	for b in bm.get_all_buildings():
		if not is_instance_valid(b) or b.data == null:
			continue
		if b.data.defense_role in ["turret", "railgun"] or b.data.id in [&"autocannon_turret", &"heavy_railgun"]:
			_cached_turrets.append(b)
			if not _cached_turrets_by_layer.has(b.z_level):
				var arr: Array[Building] = []
				_cached_turrets_by_layer[b.z_level] = arr
			_cached_turrets_by_layer[b.z_level].append(b)
		elif b.data.defense_role == "sensor" or b.data.id == &"sensor_tower":
			if not _cached_sensors_by_layer.has(b.z_level):
				var s_arr: Array[Building] = []
				_cached_sensors_by_layer[b.z_level] = s_arr
			_cached_sensors_by_layer[b.z_level].append(b)
	_cache_dirty = false

func _get_building_manager() -> BuildingManager:
	if building_manager and is_instance_valid(building_manager):
		return building_manager
	if is_inside_tree():
		building_manager = get_tree().root.find_child("BuildingManager", true, false)
		return building_manager
	return null

func _get_ammo_supply() -> AmmoSupply:
	if ammo_supply and is_instance_valid(ammo_supply):
		return ammo_supply
	var p = get_parent()
	if p and "ammo_supply" in p and p.ammo_supply != null:
		ammo_supply = p.ammo_supply
		return ammo_supply
	if is_inside_tree():
		var found = get_tree().root.find_child("AmmoSupply", true, false)
		if found is AmmoSupply:
			ammo_supply = found
			return ammo_supply
	return null

func _process(delta: float) -> void:
	if GameState and (GameState.is_paused or GameState.game_speed <= 0.0):
		return
	var scaled = delta * (GameState.game_speed if GameState else 1.0)
	# Tick down weapon cooldowns
	var to_erase: Array = []
	for turret in _cooldowns.keys():
		if not is_instance_valid(turret):
			to_erase.append(turret)
			continue
		_cooldowns[turret] -= scaled
		if _cooldowns[turret] <= 0.0:
			to_erase.append(turret)
			
	for t in to_erase:
		_cooldowns.erase(t)

func get_all_turrets() -> Array[Building]:
	_ensure_cache()
	var result: Array[Building] = []
	for t in _cached_turrets:
		if is_instance_valid(t):
			result.append(t)
	return result

func get_turrets_on_layer(z: int) -> Array[Building]:
	_ensure_cache()
	var result: Array[Building] = []
	if not _cached_turrets_by_layer.has(z):
		return result
	for t in _cached_turrets_by_layer[z]:
		if is_instance_valid(t):
			result.append(t)
	return result

func can_fire(turret: Building) -> bool:
	if not is_instance_valid(turret) or turret.data == null or turret.current_hp <= 0:
		return false
	if not turret.is_operational or not turret.connected_to_power:
		return false
	if _cooldowns.has(turret) and _cooldowns[turret] > 0.0:
		return false
	var ammo_needed = turret.data.ammo_consumption_per_shot
	var asup = _get_ammo_supply()
	if asup and not asup.has_ammo(ammo_needed):
		return false
	return true

## Вычисляет эффективную дальность турели с учетом сенсорных вышек
func get_effective_range(turret: Building) -> float:
	if turret.data == null:
		return 0.0
	var base_range = turret.data.attack_range
	# Бонус сенсорной вышки (+20% к дальности при наличии активной вышки на ярусе)
	_ensure_cache()
	if _cached_sensors_by_layer.has(turret.z_level):
		var t_size = turret.data.tile_size if turret.data else Vector2i(1, 1)
		var turret_center = Vector2(turret.grid_position) + Vector2(t_size) * 0.5
		for b in _cached_sensors_by_layer[turret.z_level]:
			if is_instance_valid(b) and b.is_operational and b.connected_to_power and b.current_hp > 0 and b.data and b.data.defense_role == "sensor":
				var b_size = b.data.tile_size if b.data else Vector2i(1, 1)
				var b_center = Vector2(b.grid_position) + Vector2(b_size) * 0.5
				var dist = turret_center.distance_to(b_center)
				if dist <= b.data.sensor_radius:
					return base_range * 1.2
	return base_range

## Поиск ближайшей цели в радиусе поражения
func find_nearest_target(turret: Building, targets: Array) -> Variant:
	if not is_instance_valid(turret):
		return null
	var max_range = get_effective_range(turret)
	var t_size = turret.data.tile_size if turret.data else Vector2i(1, 1)
	var turret_pos = Vector2(turret.grid_position) + Vector2(t_size) * 0.5
	var best_target = null
	var best_dist = INF
	
	for target in targets:
		if target == null:
			continue
		# Validate HP
		if typeof(target) == TYPE_DICTIONARY:
			if target.has("current_hp") and target["current_hp"] <= 0:
				continue
			if target.has("hp") and target["hp"] <= 0:
				continue
		elif target is Object:
			if "current_hp" in target and target.current_hp <= 0:
				continue
			if "hp" in target and target.hp <= 0:
				continue
			
		var target_pos: Vector2
		var target_z: int = turret.z_level
		if typeof(target) == TYPE_DICTIONARY:
			if target.has("grid_position"):
				var tg_sz = target["tile_size"] if target.has("tile_size") else Vector2i(1, 1)
				target_pos = Vector2(target["grid_position"]) + Vector2(tg_sz) * 0.5
			elif target.has("position"):
				target_pos = target["position"]
			else:
				continue
			if target.has("z_level"):
				target_z = target["z_level"]
		elif target is Object:
			if "grid_position" in target:
				var tg_sz = target.data.tile_size if ("data" in target and target.data and "tile_size" in target.data) else Vector2i(1, 1)
				target_pos = Vector2(target.grid_position) + Vector2(tg_sz) * 0.5
			elif "position" in target:
				target_pos = target.position
			else:
				continue
			if "z_level" in target:
				target_z = target.z_level
		else:
			continue
			
		if target_z != turret.z_level:
			continue # Разные слои
			
		var d = turret_pos.distance_to(target_pos)
		if d <= max_range and d < best_dist:
			best_dist = d
			best_target = target
			
	return best_target

## Совершить выстрел по указанной цели
func fire(turret: Building, target: Variant) -> bool:
	if not can_fire(turret):
		return false
	if target == null:
		return false
		
	var ammo_needed = turret.data.ammo_consumption_per_shot
	var asup = _get_ammo_supply()
	if asup and not asup.consume(ammo_needed):
		return false
		
	# Apply damage (with Stage 5 tech multipliers)
	var dmg = get_effective_damage(turret, target)
	var dmg_role: String = turret.data.defense_role if turret.data else "turret"
	if target is Object and target.has_method("take_typed_damage"):
		target.take_typed_damage(dmg, dmg_role)
	elif target is Object and target.has_method("take_damage"):
		target.take_damage(dmg)
	elif target is Object and "hp" in target:
		target.hp = max(0, target.hp - dmg)
		if "current_hp" in target:
			target.current_hp = max(0, target.current_hp - dmg)
	elif typeof(target) == TYPE_DICTIONARY:
		if target.has("hp"):
			target["hp"] = max(0, target["hp"] - dmg)
		if target.has("current_hp"):
			target["current_hp"] = max(0, target["current_hp"] - dmg)
			
	# Set cooldown (scaled inversely by damaged turret efficiency)
	var eff = turret.get_efficiency() if turret.has_method("get_efficiency") else 1.0
	var rate = turret.data.attack_rate * max(0.4, eff)
	var cooldown = 1.0 / rate if rate > 0.0 else 1.0
	_cooldowns[turret] = cooldown
	
	# Visual tracer line if both in tree
	_draw_tracer(turret, target)
	
	turret_fired.emit(turret, target)
	if EventBus and EventBus.has_signal("turret_fired"):
		EventBus.turret_fired.emit(turret, target)
		
	return true

func _draw_tracer(turret: Building, target: Variant) -> void:
	if not is_inside_tree():
		return
	if _active_tracers >= MAX_ACTIVE_TRACERS:
		return
	var from_pos = turret.global_position
	var to_pos = from_pos
	if target is Node2D:
		to_pos = target.global_position
	elif target is Object and "global_position" in target:
		to_pos = target.global_position
	
	var line = Line2D.new()
	line.width = 2.5 if turret.data.defense_role == "railgun" else 1.5
	line.default_color = Color(0.2, 0.9, 1.0, 0.9) if turret.data.defense_role == "railgun" else Color(1.0, 0.8, 0.2, 0.8)
	
	var container: Node = turret.get_parent() if (turret and is_instance_valid(turret.get_parent())) else (get_tree().root if is_inside_tree() else null)
	if container:
		_active_tracers += 1
		line.tree_exiting.connect(func(): _active_tracers = max(0, _active_tracers - 1))
		var local_from = container.to_local(from_pos) if (container is Node2D and container != get_tree().root) else from_pos
		var local_to = container.to_local(to_pos) if (container is Node2D and container != get_tree().root) else to_pos
		line.add_point(local_from)
		line.add_point(local_to)
		container.add_child(line)
		
		var tween = create_tween()
		tween.tween_property(line, "modulate:a", 0.0, 0.2)
		tween.tween_callback(line.queue_free)

## Сканирование и залп всех готовых турелей по целям (сгруппировано по слоям Z)
func scan_and_fire_all(targets: Array) -> int:
	if targets.is_empty():
		return 0
	var targets_by_layer: Dictionary = {}
	for target in targets:
		if target == null:
			continue
		var tz := 0
		if typeof(target) == TYPE_DICTIONARY:
			tz = int(target.get("z_level", 0))
		elif target is Object and "z_level" in target:
			tz = int(target.z_level)
		if not targets_by_layer.has(tz):
			targets_by_layer[tz] = []
		targets_by_layer[tz].append(target)

	var shots_fired = 0
	for z in targets_by_layer.keys():
		var layer_targets: Array = targets_by_layer[z]
		for turret in get_turrets_on_layer(int(z)):
			if can_fire(turret):
				var target = find_nearest_target(turret, layer_targets)
				if target != null and fire(turret, target):
					shots_fired += 1
	return shots_fired
