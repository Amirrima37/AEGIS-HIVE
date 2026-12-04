class_name TickManager
extends Node

@export var tick_interval: float = 1.0 # Base seconds per tick
@export var building_manager: BuildingManager = null
@export var network_manager: NetworkManager = null
@export var research_manager: ResearchManager = null
@export var layer_manager: LayerManager = null

const WORKFORCE_GREEN_MIN: float = 0.70
const WORKFORCE_GREEN_MAX: float = 1.00

var _accumulated_time: float = 0.0
var _cached_defense_system: Node = null
var _tech_multipliers: Dictionary = {
	"fusion_reactor_energy": 1.0,
	"conveyor_throughput": 1.0,
	"anomalous_ore_bonus": 0
}
var _cached_workforce: Dictionary = {
	"available": 10,
	"required": 0,
	"assigned": 0,
	"ratio": 0.0,
	"zone": "unemployment"
}

func _ready() -> void:
	_find_dependencies()
	if EventBus.has_signal("building_placed"):
		EventBus.building_placed.connect(_on_building_network_changed)
	if EventBus.has_signal("building_removed"):
		EventBus.building_removed.connect(_on_building_network_changed)
	if EventBus.has_signal("network_updated"):
		EventBus.network_updated.connect(_on_building_network_changed)
	if EventBus.has_signal("combat_power_shift_toggled"):
		EventBus.combat_power_shift_toggled.connect(_on_directive_mode_changed)
	if EventBus.has_signal("aegis_protocol_toggled"):
		EventBus.aegis_protocol_toggled.connect(_on_directive_mode_changed)
	if EventBus.has_signal("game_mode_changed"):
		EventBus.game_mode_changed.connect(_on_game_mode_changed)
	if EventBus.has_signal("resource_changed"):
		EventBus.resource_changed.connect(_on_resource_changed_workforce)
	if EventBus.has_signal("enemy_wave_start"):
		EventBus.enemy_wave_start.connect(func(_w): refresh_all_building_badges())
	if EventBus.has_signal("enemy_wave_ended"):
		EventBus.enemy_wave_ended.connect(func(_w): refresh_all_building_badges())
	if EventBus.has_signal("tech_effect_applied"):
		EventBus.tech_effect_applied.connect(_on_tech_effect_applied)
	if EventBus.has_signal("tech_unlocked"):
		EventBus.tech_unlocked.connect(_on_tech_effect_applied)
	_sync_tech_multipliers()
	update_population_capacity()
	update_workforce_allocation()

func _on_tech_effect_applied(_tech_id: StringName) -> void:
	_sync_tech_multipliers()

func _sync_tech_multipliers() -> void:
	var has_powerful := GameState != null and GameState.is_tech_unlocked(&"powerful_reactor")
	var has_logistics := GameState != null and GameState.is_tech_unlocked(&"expanded_logistics")
	var has_anomalous := GameState != null and GameState.is_tech_unlocked(&"anomalous_materials")
	_tech_multipliers["fusion_reactor_energy"] = 1.5 if has_powerful else 1.0
	_tech_multipliers["conveyor_throughput"] = 1.3 if has_logistics else 1.0
	_tech_multipliers["anomalous_ore_bonus"] = 2 if has_anomalous else 0

func get_conveyor_throughput_multiplier() -> float:
	_sync_tech_multipliers()
	return float(_tech_multipliers.get("conveyor_throughput", 1.0))

func _on_building_network_changed(_arg1 = null, _arg2 = null) -> void:
	update_population_capacity()
	update_workforce_allocation()
	refresh_all_building_badges()

func _on_game_mode_changed(_mode: String) -> void:
	update_workforce_allocation()
	refresh_all_building_badges()

func _on_resource_changed_workforce(res_name: String, _val: int) -> void:
	if res_name == "population":
		update_workforce_allocation()
	elif res_name == "ammo" or res_name == "ore" or res_name == "materials":
		refresh_all_building_badges()

func get_total_population_capacity() -> int:
	_find_dependencies()
	if building_manager == null:
		return ResourceManager.get_resource("population_capacity")
	var all_buildings = building_manager.get_all_buildings()
	var cap = 0
	var is_aegis = GameState and GameState.aegis_protocol_active
	var ds = get_tree().root.find_child("DefenseSystem", true, false) if (is_inside_tree() and is_aegis) else null
	for b in all_buildings:
		if is_instance_valid(b) and b.data and b.data.population_capacity > 0:
			if b.current_hp > 0:
				if b.is_operational and b.connected_to_power:
					cap += b.data.population_capacity
				if is_aegis and b.data.id == &"habitation_block":
					var protected := false
					if ds:
						if ds.shield_controller and ds.shield_controller.is_position_shielded(b.z_level, b.grid_position, b.data.tile_size):
							protected = true
						elif ds.has_method("is_area_armor_covered") and ds.is_area_armor_covered(b.z_level, b.grid_position, b.data.tile_size):
							protected = true
						elif ds.has_method("is_position_armor_covered") and ds.is_position_armor_covered(b.z_level, b.grid_position):
							protected = true
					if protected:
						cap += b.data.population_capacity
	if cap == 0 and all_buildings.is_empty():
		cap = max(10, ResourceManager.get_resource("population"))
	return cap

func update_population_capacity() -> int:
	var cap = get_total_population_capacity()
	ResourceManager.set_resource("population_capacity", cap)
	return cap

func _find_dependencies() -> void:
	if (building_manager == null or not is_instance_valid(building_manager)) and is_inside_tree():
		building_manager = get_tree().root.find_child("BuildingManager", true, false)
	if (network_manager == null or not is_instance_valid(network_manager)) and is_inside_tree():
		network_manager = get_tree().root.find_child("NetworkManager", true, false)
	if (research_manager == null or not is_instance_valid(research_manager)) and is_inside_tree():
		research_manager = get_tree().root.find_child("ResearchManager", true, false)
	if (layer_manager == null or not is_instance_valid(layer_manager)) and is_inside_tree():
		layer_manager = get_tree().root.find_child("LayerManager", true, false)
	if (_cached_defense_system == null or not is_instance_valid(_cached_defense_system)) and is_inside_tree():
		_cached_defense_system = get_tree().root.find_child("DefenseSystem", true, false)

func _get_shield_controller() -> Node:
	_find_dependencies()
	if _cached_defense_system and "shield_controller" in _cached_defense_system:
		return _cached_defense_system.shield_controller
	return null

func _on_directive_mode_changed(_active: bool) -> void:
	_find_dependencies()
	if building_manager:
		for b in building_manager.get_all_buildings():
			if is_instance_valid(b):
				b.update_operational_state()
	update_population_capacity()
	update_workforce_allocation()
	refresh_all_building_badges()

func _process(delta: float) -> void:
	if GameState.is_paused or GameState.game_speed <= 0.0:
		return
	
	_accumulated_time += delta * GameState.game_speed
	while _accumulated_time >= tick_interval:
		_accumulated_time -= tick_interval
		run_tick()

func run_tick() -> void:
	_find_dependencies()
	if building_manager == null:
		return
		
	# Phase 0: Recalculate network connectivity if NetworkManager is present
	if network_manager:
		network_manager.recalculate_all()

	# Phase 0.5: Allocate workforce across staffed buildings & sync tech multipliers
	_sync_tech_multipliers()
	update_workforce_allocation()
		
	var all_buildings: Array[Building] = building_manager.get_all_buildings()
	var shield_ctrl = _get_shield_controller()
	var shield_active := false
	if shield_ctrl and "is_active" in shield_ctrl:
		shield_active = bool(shield_ctrl.is_active)
	
	# Phase 1: ENERGY PRODUCTION (Reactors, Command Center, Positron Accelerator, etc.)
	var total_energy_produced = 0
	var reactor_mult := float(_tech_multipliers.get("fusion_reactor_energy", 1.0))
	for b in all_buildings:
		if not is_instance_valid(b) or b.data == null:
			continue
		if b.data.is_connector:
			continue
		if b.data.energy_production > 0 and b.connected_to_power and b.current_hp > 0:
			var eff = b.get_efficiency() if b.has_method("get_efficiency") else 1.0
			var base_e := float(b.data.energy_production)
			if b.data.id == &"fusion_reactor":
				base_e *= reactor_mult
			var prod = int(round(base_e * eff))
			if eff > 0.0 and prod == 0:
				prod = 1
			total_energy_produced += prod
			if b.data.energy_consumption == 0:
				b.is_operational = true
	
	if total_energy_produced > 0:
		ResourceManager.produce({"energy": total_energy_produced})
	
	# Phase 2: ENERGY CONSUMPTION (Sorted by dynamic category priority & Combat/Aegis lockdown)
	var consumers: Array[Building] = []
	for b in all_buildings:
		if not is_instance_valid(b) or b.data == null or b.data.is_connector:
			continue
		if GameState and GameState.has_method("is_blocked_by_combat_mode") and GameState.is_blocked_by_combat_mode(b.data):
			b.is_operational = false
			b.is_brownout_offline = false
			continue
		var is_shield_gen: bool = (b.data.defense_role == "shield" or b.data.id == &"shield_generator")
		if is_shield_gen and not shield_active:
			# Генератор щита в режиме ожидания (вне волны и без директивы «Эгида») не тратит энергию
			b.is_operational = b.connected_to_power and b.current_hp > 0
			b.is_brownout_offline = false
			continue
		if b.data.energy_consumption > 0:
			consumers.append(b)
	consumers.sort_custom(func(a, b):
		var pa = GameState.get_effective_power_priority(a.data) if (GameState and GameState.has_method("get_effective_power_priority")) else a.data.power_priority
		var pb = GameState.get_effective_power_priority(b.data) if (GameState and GameState.has_method("get_effective_power_priority")) else b.data.power_priority
		if pa == pb:
			return a.data.energy_consumption < b.data.energy_consumption
		return pa < pb
	)
	
	var total_energy_spent = 0
	var available_energy = ResourceManager.get_resource("energy")
	for b in consumers:
		if b.connected_to_power and b.current_hp > 0:
			var need = b.data.energy_consumption
			if available_energy >= need:
				available_energy -= need
				total_energy_spent += need
				b.is_operational = true
				b.is_brownout_offline = false
			else:
				# Brownout: низкоприоритетные здания отключаются первыми
				b.is_operational = false
				b.is_brownout_offline = true
		else:
			b.is_operational = false
			b.is_brownout_offline = false
				
	if total_energy_spent > 0:
		ResourceManager.spend({"energy": total_energy_spent})
				
	# Phase 3: ORE PRODUCTION (Quarries, Deep Drill, Anomalous Materials bonus)
	var total_ore_produced = 0
	for b in all_buildings:
		if not is_instance_valid(b) or b.data == null:
			continue
		if b.data.is_connector:
			continue
		if GameState and GameState.has_method("is_blocked_by_combat_mode") and GameState.is_blocked_by_combat_mode(b.data):
			continue
		if b.data.ore_production > 0:
			if b.connected_to_power and b.connected_to_supply and b.is_operational and b.current_hp > 0:
				var eff = b.get_efficiency() if b.has_method("get_efficiency") else 1.0
				var yield_ore = int(floor(float(b.data.ore_production) * eff))
				if eff > 0.0 and yield_ore == 0:
					yield_ore = 1
				total_ore_produced += yield_ore

	var anomalous_bonus := int(_tech_multipliers.get("anomalous_ore_bonus", 0))
	if anomalous_bonus > 0 and ResourceManager.get_resource("entity_cores") > 0:
		total_ore_produced += anomalous_bonus
			
	if total_ore_produced > 0:
		ResourceManager.produce({"ore": total_ore_produced})
		
	# Phase 4 & 5: ORE CONSUMPTION & MATERIALS PRODUCTION (Factories, Deep Drill)
	var total_ore_spent = 0
	var total_materials_produced = 0
	var logistics_mult := float(_tech_multipliers.get("conveyor_throughput", 1.0))
	var is_unl_tick := GameState != null and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
	var available_ore = ResourceManager.get_resource("ore")

	for b in all_buildings:
		if not is_instance_valid(b) or b.data == null:
			continue
		if b.data.is_connector:
			continue
		if GameState and GameState.has_method("is_blocked_by_combat_mode") and GameState.is_blocked_by_combat_mode(b.data):
			b.has_input_shortage = false
			continue
		if b.data.materials_production <= 0 and (b.data.defense_role == "munitions" or b.data.id == &"munitions_factory"):
			continue
		if b.is_operational and b.connected_to_power and b.connected_to_supply and b.current_hp > 0:
			var ore_need = b.data.ore_consumption
			var eff = b.get_efficiency() if b.has_method("get_efficiency") else 1.0
			var mat_base := float(b.data.materials_production)
			if b.data.id == &"factory":
				mat_base *= logistics_mult
			var mat_yield = int(floor(mat_base * eff))
			if eff > 0.0 and b.data.materials_production > 0 and mat_yield == 0:
				mat_yield = 1
			
			if ore_need > 0:
				if is_unl_tick or available_ore >= ore_need:
					if not is_unl_tick:
						available_ore -= ore_need
						total_ore_spent += ore_need
					b.has_input_shortage = false
					if mat_yield > 0:
						total_materials_produced += mat_yield
				else:
					b.has_input_shortage = true
			elif mat_yield > 0:
				b.has_input_shortage = false
				total_materials_produced += mat_yield
		else:
			b.has_input_shortage = false

	if total_ore_spent > 0:
		ResourceManager.spend({"ore": total_ore_spent})
	if total_materials_produced > 0:
		ResourceManager.produce({"materials": total_materials_produced})

	# Phase 5.5: RESEARCH POINTS PRODUCTION (Research Center)
	var total_rp_produced = 0
	for b in all_buildings:
		if not is_instance_valid(b) or b.data == null or b.data.is_connector:
			continue
		if GameState and GameState.has_method("is_blocked_by_combat_mode") and GameState.is_blocked_by_combat_mode(b.data):
			continue
		var rp_base := b.data.research_points_production
		if rp_base <= 0 and b.data.id == &"research_center":
			rp_base = 2
		if rp_base > 0 and b.connected_to_power and b.connected_to_supply and b.is_operational and b.current_hp > 0:
			var eff = b.get_efficiency() if b.has_method("get_efficiency") else 1.0
			var rp_yield := int(round(float(rp_base) * eff))
			if eff > 0.0 and rp_yield == 0:
				rp_yield = 1
			total_rp_produced += rp_yield

	if total_rp_produced > 0:
		ResourceManager.produce({"research_points": total_rp_produced})
				
	# Phase 6: Population capacity recalculation and gradual growth (frozen during combat lockdown)
	var total_pop_cap = update_population_capacity()
	var current_pop = ResourceManager.get_resource("population")
	var lockdown = GameState and GameState.has_method("is_combat_mode_active") and GameState.is_combat_mode_active()
	if not lockdown:
		if current_pop < total_pop_cap:
			var diff = total_pop_cap - current_pop
			var growth = 2 if diff >= 10 else 1
			ResourceManager.modify_resource("population", growth)
		elif current_pop > total_pop_cap:
			ResourceManager.modify_resource("population", -1)
	
	# Phase 7: Research progress & structural integrity tick decay
	if research_manager:
		research_manager.advance_tick()
	if layer_manager and layer_manager.has_method("apply_tick_structural_decay"):
		layer_manager.apply_tick_structural_decay()
		
	# Tick increment & EventBus broadcast
	GameState.tick_count += 1
	EventBus.tick.emit(GameState.tick_count)
	refresh_all_building_badges()

func get_category_power_summary() -> Dictionary:
	_find_dependencies()
	var summary := {
		"defense": 0,
		"life_support": 0,
		"logistics": 0,
		"industry": 0
	}
	if building_manager == null or not GameState or not GameState.has_method("get_building_power_category"):
		return summary
	for b in building_manager.get_all_buildings():
		if not is_instance_valid(b) or b.data == null or b.data.energy_consumption <= 0 or b.current_hp <= 0:
			continue
		var cat = GameState.get_building_power_category(b.data)
		summary[cat] = int(summary.get(cat, 0)) + b.data.energy_consumption
	return summary

func get_sheltered_population_stats() -> Dictionary:
	_find_dependencies()
	var total_pop = ResourceManager.get_resource("population")
	var cc_bunker_cap = 0
	var protected_hab_cap = 0
	var ds = get_tree().root.find_child("DefenseSystem", true, false) if is_inside_tree() else null
	if building_manager:
		for b in building_manager.get_all_buildings():
			if not is_instance_valid(b) or b.data == null or b.current_hp <= 0:
				continue
			if b.data.id == &"command_center":
				cc_bunker_cap += b.data.population_capacity
			elif b.data.id == &"habitation_block":
				var protected := false
				if ds:
					if ds.shield_controller and ds.shield_controller.is_position_shielded(b.z_level, b.grid_position, b.data.tile_size):
						protected = true
					elif ds.has_method("is_area_armor_covered") and ds.is_area_armor_covered(b.z_level, b.grid_position, b.data.tile_size):
						protected = true
					elif ds.has_method("is_position_armor_covered") and ds.is_position_armor_covered(b.z_level, b.grid_position):
						protected = true
				if protected:
					protected_hab_cap += b.data.population_capacity
	var sheltered := 0
	if GameState and GameState.aegis_protocol_active:
		sheltered = min(total_pop, cc_bunker_cap + protected_hab_cap)
	return {
		"total": total_pop,
		"sheltered": sheltered,
		"bunker_capacity": cc_bunker_cap + protected_hab_cap
	}

func update_workforce_allocation() -> Dictionary:
	_find_dependencies()
	var pop := ResourceManager.get_resource("population") if ResourceManager else 10
	var is_unl := GameState != null and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
	var required_total := 0
	var staffed: Array[Building] = []

	if building_manager:
		for b in building_manager.get_all_buildings():
			if not is_instance_valid(b) or b.data == null:
				continue
			var combat_locked := GameState != null and GameState.has_method("is_blocked_by_combat_mode") and GameState.is_blocked_by_combat_mode(b.data)
			if b.current_hp <= 0 or b.data.workers_required <= 0 or combat_locked:
				b.is_understaffed = false
				b.workforce_efficiency = 1.0
				continue
			required_total += b.data.workers_required
			staffed.append(b)

	staffed.sort_custom(func(a: Building, b: Building) -> bool:
		var pa := GameState.get_effective_power_priority(a.data) if (GameState and GameState.has_method("get_effective_power_priority")) else a.data.power_priority
		var pb := GameState.get_effective_power_priority(b.data) if (GameState and GameState.has_method("get_effective_power_priority")) else b.data.power_priority
		if pa == pb:
			return a.data.workers_required < b.data.workers_required
		return pa < pb
	)

	var remaining := pop
	var assigned_total := 0
	for b in staffed:
		var req := b.data.workers_required
		if is_unl:
			b.workforce_efficiency = 1.0
			b.is_understaffed = false
			assigned_total += req
		elif remaining >= req:
			remaining -= req
			assigned_total += req
			b.workforce_efficiency = 1.0
			b.is_understaffed = false
		else:
			var given := maxi(0, remaining)
			remaining = 0
			assigned_total += given
			b.workforce_efficiency = clampf(float(given) / float(maxi(1, req)), 0.25, 0.99)
			b.is_understaffed = true

	var ratio := 0.0
	if pop > 0:
		ratio = float(required_total) / float(pop)
	elif required_total > 0:
		ratio = 2.0

	var zone := "unemployment"
	if required_total == 0:
		zone = "unemployment"
	elif ratio < WORKFORCE_GREEN_MIN:
		zone = "unemployment"
	elif ratio <= WORKFORCE_GREEN_MAX:
		zone = "optimal"
	else:
		zone = "overload"

	_cached_workforce = {
		"available": pop,
		"required": required_total,
		"assigned": assigned_total,
		"ratio": ratio,
		"zone": zone
	}
	return _cached_workforce

func get_workforce_stats() -> Dictionary:
	return _cached_workforce.duplicate()

func refresh_all_building_badges() -> void:
	_find_dependencies()
	if building_manager == null:
		return
	var is_unl := GameState != null and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
	var ammo_amt := ResourceManager.get_resource("ammo") if ResourceManager else 0
	var ore_amt := ResourceManager.get_resource("ore") if ResourceManager else 0
	var mat_amt := ResourceManager.get_resource("materials") if ResourceManager else 0
	for b in building_manager.get_all_buildings():
		if not is_instance_valid(b) or b.data == null:
			continue
		if b.current_hp <= 0:
			b.is_ammo_depleted = false
			b.has_input_shortage = false
			b.refresh_status_badges()
			continue
		var role := b.data.defense_role
		if role in ["turret", "railgun"]:
			var shot_cost := maxi(1, b.data.ammo_consumption_per_shot)
			b.is_ammo_depleted = (not is_unl) and ammo_amt < shot_cost
		else:
			b.is_ammo_depleted = false

		var combat_locked := GameState != null and GameState.has_method("is_blocked_by_combat_mode") and GameState.is_blocked_by_combat_mode(b.data)
		if b.data.id == &"munitions_factory" or role == "munitions":
			if is_unl or combat_locked or not b.is_operational or not b.connected_to_power or not b.connected_to_supply:
				b.has_input_shortage = false
			elif b.has_input_shortage and ore_amt >= b.data.ore_consumption and mat_amt >= b.data.materials_consumption:
				b.has_input_shortage = false
		elif b.data.materials_production > 0 and b.data.ore_consumption > 0:
			if is_unl or combat_locked or not b.is_operational or not b.connected_to_power or not b.connected_to_supply:
				b.has_input_shortage = false
			elif b.has_input_shortage and ore_amt >= b.data.ore_consumption:
				b.has_input_shortage = false

		b.refresh_status_badges()

func get_resource_rates() -> Dictionary:
	_find_dependencies()
	_sync_tech_multipliers()
	var is_unl := GameState != null and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
	var e_prod := 0
	var e_cons := 0
	var o_prod := 0
	var o_cons := 0
	var m_prod := 0
	var m_cons := 0
	var a_prod := 0
	var a_cons := 0
	var rp_prod := 0

	var reactor_mult := float(_tech_multipliers.get("fusion_reactor_energy", 1.0))
	var logistics_mult := float(_tech_multipliers.get("conveyor_throughput", 1.0))

	var shield_ctrl := _get_shield_controller()
	var shield_active := false
	if shield_ctrl and "is_active" in shield_ctrl:
		shield_active = bool(shield_ctrl.is_active)

	if building_manager:
		for b in building_manager.get_all_buildings():
			if not is_instance_valid(b) or b.data == null or b.current_hp <= 0 or b.data.is_connector:
				continue
			var combat_locked := GameState != null and GameState.has_method("is_blocked_by_combat_mode") and GameState.is_blocked_by_combat_mode(b.data)
			var eff := b.get_efficiency() if b.has_method("get_efficiency") else 1.0

			if b.data.energy_production > 0 and b.connected_to_power:
				var base_e := float(b.data.energy_production)
				if b.data.id == &"fusion_reactor":
					base_e *= reactor_mult
				var ep := int(round(base_e * eff))
				if eff > 0.0 and ep == 0:
					ep = 1
				e_prod += ep

			if b.data.energy_consumption > 0 and b.connected_to_power and not combat_locked:
				var is_shield_gen: bool = (b.data.defense_role == "shield" or b.data.id in [&"shield_generator", &"planetary_shield"])
				if not is_shield_gen or shield_active:
					e_cons += b.data.energy_consumption

			if combat_locked or not b.connected_to_power or not b.is_operational:
				continue

			if b.data.ore_production > 0 and b.connected_to_supply:
				var op := int(floor(float(b.data.ore_production) * eff))
				if eff > 0.0 and op == 0:
					op = 1
				o_prod += op

			if b.data.id == &"munitions_factory" or b.data.defense_role == "munitions":
				if b.connected_to_supply and (is_unl or not b.has_input_shortage):
					o_cons += b.data.ore_consumption
					m_cons += b.data.materials_consumption
					var ap := int(floor(float(b.data.ammo_production if b.data.ammo_production > 0 else 30) * eff))
					a_prod += ap
			elif b.data.materials_production > 0 and b.connected_to_supply and (is_unl or not b.has_input_shortage):
				o_cons += b.data.ore_consumption
				var mat_base := float(b.data.materials_production)
				if b.data.id == &"factory":
					mat_base *= logistics_mult
				var mp := int(floor(mat_base * eff))
				if eff > 0.0 and mp == 0:
					mp = 1
				m_prod += mp

			var rp_base := b.data.research_points_production
			if rp_base <= 0 and b.data.id == &"research_center":
				rp_base = 2
			if rp_base > 0 and b.connected_to_supply:
				var rpp := int(round(float(rp_base) * eff))
				if eff > 0.0 and rpp == 0:
					rpp = 1
				rp_prod += rpp

	var anomalous_bonus := int(_tech_multipliers.get("anomalous_ore_bonus", 0))
	if anomalous_bonus > 0 and ResourceManager and ResourceManager.get_resource("entity_cores") > 0:
		o_prod += anomalous_bonus

	var cur_pop := ResourceManager.get_resource("population") if ResourceManager else 10
	var pop_cap := get_total_population_capacity()
	var p_prod := 0
	var p_cons := 0
	var lockdown := GameState != null and GameState.has_method("is_combat_mode_active") and GameState.is_combat_mode_active()
	if not lockdown:
		if cur_pop < pop_cap:
			p_prod = 2 if (pop_cap - cur_pop) >= 10 else 1
		elif cur_pop > pop_cap:
			p_cons = 1

	return {
		"energy": {"prod": e_prod, "cons": e_cons, "net": e_prod - e_cons},
		"ore": {"prod": o_prod, "cons": o_cons, "net": o_prod - o_cons},
		"materials": {"prod": m_prod, "cons": m_cons, "net": m_prod - m_cons},
		"ammo": {"prod": a_prod, "cons": a_cons, "net": a_prod - a_cons},
		"population": {"prod": p_prod, "cons": p_cons, "net": p_prod - p_cons},
		"entity_cores": {"prod": 0, "cons": 0, "net": 0},
		"research_points": {"prod": rp_prod, "cons": 0, "net": rp_prod}
	}
