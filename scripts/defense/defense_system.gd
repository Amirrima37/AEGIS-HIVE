class_name DefenseSystem
extends Node2D

signal turret_fired(turret_id: Variant, target_id: Variant)
signal shield_depleted()
signal wall_destroyed(building_id: Variant)

@export var building_manager: BuildingManager = null
@export var network_manager: NetworkManager = null
@export var enemy_manager: Node = null

var turret_manager: TurretManager = null
var shield_controller: ShieldController = null
var ammo_supply: AmmoSupply = null
var repair_depot: RepairDepot = null

var _combat_scan_timer: float = 0.0
const COMBAT_SCAN_INTERVAL: float = 0.15

func _ready() -> void:
	_find_managers()
	_setup_subsystems()
	_connect_events()

func _process(delta: float) -> void:
	if GameState and (GameState.is_paused or GameState.game_speed <= 0.0):
		return
	if enemy_manager == null or not is_instance_valid(enemy_manager) or turret_manager == null:
		return
	var scaled := delta * (GameState.game_speed if GameState else 1.0)
	_combat_scan_timer += scaled
	if _combat_scan_timer >= COMBAT_SCAN_INTERVAL:
		_combat_scan_timer = 0.0
		if enemy_manager.has_method("get_alive_enemies"):
			var alive: Array = enemy_manager.get_alive_enemies()
			if not alive.is_empty():
				turret_manager.scan_and_fire_all(alive)

func _find_managers() -> void:
	if building_manager == null and is_inside_tree():
		building_manager = get_tree().root.find_child("BuildingManager", true, false)
	if network_manager == null and is_inside_tree():
		network_manager = get_tree().root.find_child("NetworkManager", true, false)
	if enemy_manager == null and is_inside_tree():
		enemy_manager = get_tree().root.find_child("EnemyManager", true, false)

func init(p_building_manager: BuildingManager, p_network_manager: NetworkManager = null, p_enemy_manager: Node = null) -> void:
	building_manager = p_building_manager
	network_manager = p_network_manager
	if p_enemy_manager != null:
		enemy_manager = p_enemy_manager
	_setup_subsystems()

func _setup_subsystems() -> void:
	if ammo_supply == null:
		ammo_supply = AmmoSupply.new(building_manager)
		ammo_supply.name = "AmmoSupply"
		add_child(ammo_supply)
	else:
		ammo_supply.building_manager = building_manager
		
	if turret_manager == null:
		turret_manager = TurretManager.new(building_manager, ammo_supply)
		turret_manager.name = "TurretManager"
		add_child(turret_manager)
	else:
		turret_manager.building_manager = building_manager
		turret_manager.ammo_supply = ammo_supply
		
	if shield_controller == null:
		shield_controller = ShieldController.new(building_manager, network_manager)
		shield_controller.name = "ShieldController"
		add_child(shield_controller)
	else:
		shield_controller.building_manager = building_manager
		shield_controller.network_manager = network_manager
		
	if repair_depot == null:
		repair_depot = RepairDepot.new(building_manager)
		repair_depot.name = "RepairDepot"
		add_child(repair_depot)
	else:
		repair_depot.building_manager = building_manager

func _connect_events() -> void:
	if EventBus:
		if EventBus.has_signal("enemy_wave_start"):
			EventBus.enemy_wave_start.connect(_on_enemy_wave_start)
		if EventBus.has_signal("base_under_attack"):
			EventBus.base_under_attack.connect(_on_base_under_attack)
		if EventBus.has_signal("wall_destroyed"):
			EventBus.wall_destroyed.connect(func(w): wall_destroyed.emit(w))
		if EventBus.has_signal("shield_depleted"):
			EventBus.shield_depleted.connect(func(): shield_depleted.emit())
		if EventBus.has_signal("turret_fired"):
			EventBus.turret_fired.connect(func(t, target): turret_fired.emit(t, target))
		if EventBus.has_signal("tick"):
			EventBus.tick.connect(_on_tick)

func _on_enemy_wave_start(_wave_index: int) -> void:
	if shield_controller:
		shield_controller.activate()

func _on_base_under_attack(pos: Vector2, z: int) -> void:
	# Оповещение тактической системы обороны о секторе атаки
	pass

func _on_tick(_tick_count: int) -> void:
	# RepairDepot._process handles frame-rate-scaled repair ticks; avoid double-healing on discrete ticks
	if ammo_supply:
		ammo_supply.process_factories()

## Периодический цикл логистики обороны (для детерминированных тестов и пакетных тиков)
func tick(delta: float) -> void:
	if ammo_supply:
		ammo_supply.process_factories()
	if repair_depot:
		repair_depot.run(delta)

## Возвращает все живые Бронепалубы с ярусов выше target_z, перекрывающие клетку grid_pos,
## отсортированные по убыванию Z-яруса (сверху вниз).
func get_armor_decks_above(target_z: int, grid_pos: Vector2i) -> Array[Building]:
	_find_managers()
	var decks: Array[Building] = []
	if building_manager == null:
		return decks
	for b in building_manager.get_all_buildings():
		if not is_instance_valid(b) or b.data == null or b.current_hp <= 0:
			continue
		if b.z_level <= target_z:
			continue
		if b.data.defense_role != "armor_deck" and b.data.id != &"armor_deck":
			continue
		var origin = b.grid_position
		var sz = b.data.tile_size
		if grid_pos.x >= origin.x and grid_pos.x < origin.x + sz.x and grid_pos.y >= origin.y and grid_pos.y < origin.y + sz.y:
			decks.append(b)
	decks.sort_custom(func(a: Building, b: Building) -> bool:
		return a.z_level > b.z_level
	)
	return decks

## Возвращает живую Бронепалубу с максимального яруса выше target_z, перекрывающую клетку grid_pos
func get_armor_deck_at(target_z: int, grid_pos: Vector2i) -> Building:
	var decks = get_armor_decks_above(target_z, grid_pos)
	return decks[0] if not decks.is_empty() else null

func is_position_armor_covered(target_z: int, grid_pos: Vector2i) -> bool:
	return get_armor_deck_at(target_z, grid_pos) != null

## Возвращает true, только если ВСЯ площадь tile_size перекрыта бронепалубой сверху
func is_area_armor_covered(target_z: int, grid_pos: Vector2i, tile_size: Vector2i = Vector2i(1, 1)) -> bool:
	for dx in range(maxi(1, tile_size.x)):
		for dy in range(maxi(1, tile_size.y)):
			if not is_position_armor_covered(target_z, grid_pos + Vector2i(dx, dy)):
				return false
	return true

## Перехватывает урон от атак сверху (кислотный дождь / воздушный обстрел) бронепалубами
## Последовательно гасит урон через все защитные палубы в порядке убывания Z-яруса
func absorb_overhead_damage(target_z: int, grid_pos: Vector2i, damage: int) -> int:
	if damage <= 0:
		return 0
	var decks = get_armor_decks_above(target_z, grid_pos)
	if decks.is_empty():
		return damage
	var remaining_damage = damage
	for deck in decks:
		if remaining_damage <= 0:
			break
		if not is_instance_valid(deck) or deck.current_hp <= 0:
			continue
		var absorbed = min(deck.current_hp, remaining_damage)
		deck.take_damage(absorbed)
		remaining_damage -= absorbed
	return max(0, remaining_damage)

## Единая маршрутизация урона по зданиям: сначала поглощение куполом щита, остаток идёт в take_damage()
func route_building_damage(building: Building, amount: int) -> int:
	if not is_instance_valid(building) or amount <= 0 or building.current_hp <= 0:
		return 0
	var remaining := amount
	if shield_controller != null:
		var t_size := building.data.tile_size if building.data else Vector2i(1, 1)
		remaining = shield_controller.absorb_damage(building.z_level, building.grid_position, remaining, t_size)
	if remaining > 0:
		building.take_damage(remaining)
	if EventBus and EventBus.has_signal("base_under_attack"):
		EventBus.base_under_attack.emit(building.global_position, building.z_level)
	return remaining

func get_layer_armor_decks_protecting(target_z: int) -> Array[Building]:
	var result: Array[Building] = []
	_find_managers()
	if building_manager == null:
		return result
	for b in building_manager.get_all_buildings():
		if not is_instance_valid(b) or b.data == null or b.current_hp <= 0:
			continue
		if b.z_level > target_z and (b.data.defense_role == "armor_deck" or b.data.id == &"armor_deck"):
			result.append(b)
	return result
