extends Node

const STARTING_RESOURCES: Dictionary = {
	"energy": 100,
	"ore": 50,
	"materials": 30,
	"ammo": 0,
	"population": 10,
	"population_capacity": 50,
	"entity_cores": 0,
	"research_points": 0
}

var resources: Dictionary = STARTING_RESOURCES.duplicate()

func reset_for_new_game() -> void:
	resources = STARTING_RESOURCES.duplicate()
	if not GameState.has_colony_config:
		return
	var overrides: Dictionary = GameState.new_game_config["starting_resources"]
	var multiplier: float = GameState.new_game_config["resource_multiplier"]
	for key in ["energy", "ore", "materials", "ammo", "population"]:
		resources[key] = maxi(0, int(overrides.get(key, roundi(STARTING_RESOURCES[key] * multiplier))))

func get_resource(res_name: String) -> int:
	return resources.get(res_name, 0)

func modify_resource(res_name: String, delta: int) -> void:
	if not resources.has(res_name):
		resources[res_name] = 0
	resources[res_name] = max(0, int(resources[res_name] + delta))
	EventBus.resource_changed.emit(res_name, resources[res_name])

func set_resource(res_name: String, amount: int) -> void:
	resources[res_name] = max(0, int(amount))
	EventBus.resource_changed.emit(res_name, resources[res_name])

func can_afford(costs: Dictionary) -> bool:
	if GameState and GameState.is_unlimited_mode():
		return true
	for res in costs.keys():
		var amount = int(costs[res])
		if amount > 0 and resources.get(str(res), 0) < amount:
			return false
	return true

func spend(costs: Dictionary) -> bool:
	if GameState and GameState.is_unlimited_mode():
		return true
	for res in costs.keys():
		var amount = int(costs[res])
		if amount > 0 and resources.get(str(res), 0) < amount:
			EventBus.insufficient_resources.emit(str(res))
			return false
	
	for res in costs.keys():
		var amount = int(costs[res])
		if amount > 0:
			modify_resource(str(res), -amount)
	return true

func produce(yields: Dictionary) -> void:
	for res in yields.keys():
		var amount = int(yields[res])
		if amount > 0:
			modify_resource(str(res), amount)

func get_all() -> Dictionary:
	return resources.duplicate()
