extends Node

enum GameMode { STANDARD, UNLIMITED }

const DEFAULT_WORLD_SEED := 1337
const DEFAULT_NEW_GAME_CONFIG := {
	"initial_grid_size": 64,
	"canyon_density": 1.0,
	"biome": &"canyon",
	"ore_richness": 1.0,
	"resource_multiplier": 1.0,
	"starting_resources": {},
	"auto_waves_enabled": true,
	"countdown_seconds": 90.0,
	"wave_interval": 1.0,
	"enemy_strength": 1.0,
	"cataclysm_frequency": 2,
	"boss_frequency": 2,
	"available_tech_stage": 5,
	"unlock_all_tech": false,
	"show_tutorial": null,
}

var current_layer: int = 0
var game_speed: float = 1.0
var is_paused: bool = false
var tick_count: int = 0
var current_game_mode: GameMode = GameMode.STANDARD
var world_seed: int = DEFAULT_WORLD_SEED
var new_game_config: Dictionary[String, Variant] = {}
var has_colony_config := false

# Colonial Directives & Defense Modes (Stage 3 completion)
var combat_power_shift_active: bool = false
var aegis_protocol_unlocked: bool = false
var aegis_protocol_active: bool = false
var colony_collapsed: bool = false

# Dynamic power priority ranking per category (1 = highest, 4 = lowest)
var power_category_priorities: Dictionary = {
	"defense": 1,
	"life_support": 2,
	"logistics": 3,
	"industry": 4
}

# Research progression state
var available_tech_stage: int = 5
var unlocked_techs: Dictionary = {} # StringName -> bool
var active_research_id: StringName = &""
var active_research_progress: int = 0

func _ready() -> void:
	reset_new_game_config_to_defaults()
	if EventBus:
		EventBus.active_layer_changed.connect(_on_active_layer_changed)
		EventBus.game_speed_changed.connect(_on_game_speed_changed)
		EventBus.game_paused.connect(_on_game_paused)
		if EventBus.has_signal("command_center_destroyed"):
			EventBus.command_center_destroyed.connect(func(): colony_collapsed = true)

func _on_active_layer_changed(z: int) -> void:
	current_layer = z

func _on_game_speed_changed(speed: float) -> void:
	game_speed = speed

func _on_game_paused(paused: bool) -> void:
	is_paused = paused

func is_unlimited_mode() -> bool:
	return current_game_mode == GameMode.UNLIMITED

func set_game_mode(mode: GameMode) -> void:
	current_game_mode = mode
	var mode_name = "unlimited" if mode == GameMode.UNLIMITED else "standard"
	if EventBus and EventBus.has_signal("game_mode_changed"):
		EventBus.game_mode_changed.emit(mode_name)

func toggle_unlimited_mode() -> void:
	if current_game_mode == GameMode.STANDARD:
		set_game_mode(GameMode.UNLIMITED)
	else:
		set_game_mode(GameMode.STANDARD)

func is_combat_mode_active() -> bool:
	return combat_power_shift_active or aegis_protocol_active

func set_combat_power_shift(active: bool) -> void:
	if not active and aegis_protocol_active:
		return
	if combat_power_shift_active == active:
		return
	combat_power_shift_active = active
	if EventBus and EventBus.has_signal("combat_power_shift_toggled"):
		EventBus.combat_power_shift_toggled.emit(combat_power_shift_active)

func toggle_combat_power_shift() -> void:
	set_combat_power_shift(not combat_power_shift_active)

func is_tech_unlocked(tech_id: StringName) -> bool:
	return unlocked_techs.get(tech_id, false)

func unlock_tech(tech_id: StringName) -> void:
	unlocked_techs[tech_id] = true
	if tech_id == &"aegis_protocol":
		aegis_protocol_unlocked = true
	if active_research_id == tech_id:
		active_research_id = &""
		active_research_progress = 0
	if EventBus and EventBus.has_signal("research_completed"):
		EventBus.research_completed.emit(tech_id)

func set_aegis_protocol(active: bool) -> bool:
	if active and not aegis_protocol_unlocked:
		return false
	if aegis_protocol_active == active:
		return true
	aegis_protocol_active = active
	if active and not combat_power_shift_active:
		# Aegis includes emergency power rerouting to defense systems
		set_combat_power_shift(true)
	if EventBus and EventBus.has_signal("aegis_protocol_toggled"):
		EventBus.aegis_protocol_toggled.emit(aegis_protocol_active)
	return true

func toggle_aegis_protocol() -> bool:
	if not aegis_protocol_unlocked:
		return false
	return set_aegis_protocol(not aegis_protocol_active)

func get_building_power_category(data: Resource) -> String:
	if data == null:
		return "industry"
	if "is_defense" in data and data.is_defense:
		var role = data.defense_role if "defense_role" in data else ""
		if role == "munitions":
			return "logistics"
		if role == "repair":
			return "life_support"
		return "defense"
	var b_id: StringName = data.id if "id" in data else &""
	if b_id in [&"habitation_block", &"repair_depot", &"command_center"]:
		return "life_support"
	if b_id in [&"munitions_factory", &"warehouse", &"shaft_elevator"]:
		return "logistics"
	return "industry"

func is_blocked_by_combat_mode(data: Resource) -> bool:
	if not is_combat_mode_active() or data == null:
		return false
	var cat = get_building_power_category(data)
	if cat == "industry":
		return true
	var b_id: StringName = data.id if "id" in data else &""
	if b_id == &"habitation_block":
		return true
	return false

func get_effective_power_priority(data: Resource) -> int:
	if data == null:
		return 4
	var cat = get_building_power_category(data)
	if is_combat_mode_active() and cat == "defense":
		return 0
	return int(power_category_priorities.get(cat, 4))

func get_power_category_order() -> Array[String]:
	var cats: Array[String] = ["defense", "life_support", "logistics", "industry"]
	cats.sort_custom(func(a, b):
		return int(power_category_priorities.get(a, 4)) < int(power_category_priorities.get(b, 4))
	)
	return cats

func set_power_category_order(ordered_categories: Array) -> void:
	var rank := 1
	for c in ordered_categories:
		var key = str(c)
		if power_category_priorities.has(key):
			power_category_priorities[key] = rank
			rank += 1
	if EventBus and EventBus.has_signal("power_priorities_changed"):
		EventBus.power_priorities_changed.emit(power_category_priorities.duplicate())

func reset_directives_and_research() -> void:
	combat_power_shift_active = false
	aegis_protocol_unlocked = false
	aegis_protocol_active = false
	colony_collapsed = false
	unlocked_techs.clear()
	active_research_id = &""
	active_research_progress = 0
	power_category_priorities = {
		"defense": 1,
		"life_support": 2,
		"logistics": 3,
		"industry": 4
	}

func get_colony_preset(index: int) -> Dictionary:
	var rules := DEFAULT_NEW_GAME_CONFIG.duplicate(true)
	match index:
		1:
			rules.merge({
				"initial_grid_size": 48, "canyon_density": 1.3, "ore_richness": 0.7,
				"resource_multiplier": 0.5, "countdown_seconds": 60.0, "wave_interval": 0.75,
				"enemy_strength": 1.6, "cataclysm_frequency": 3, "boss_frequency": 3,
			}, true)
		2:
			rules.merge({
				"initial_grid_size": 96, "canyon_density": 0.7, "ore_richness": 1.5,
				"resource_multiplier": 3.0, "auto_waves_enabled": false,
				"cataclysm_frequency": 0, "boss_frequency": 0, "unlock_all_tech": true,
			}, true)
	return rules

func reset_new_game_config_to_defaults() -> void:
	new_game_config.assign(get_colony_preset(0))
	has_colony_config = false

func apply_new_game_config(config: Dictionary, seed_value: int = DEFAULT_WORLD_SEED, mode: GameMode = GameMode.STANDARD) -> void:
	var rules := get_colony_preset(0)
	for key in rules:
		if config.has(key):
			rules[key] = config[key]
	rules["biome"] = preload("res://scripts/world/biomes.gd").resolve(rules["biome"])
	new_game_config.assign(rules.duplicate(true))
	has_colony_config = true
	world_seed = seed_value
	reset_for_new_game(true)
	current_game_mode = mode

func reset_for_new_game(keep_config := false) -> void:
	if not keep_config:
		reset_new_game_config_to_defaults()
		current_game_mode = GameMode.STANDARD
	current_layer = 0
	game_speed = 1.0
	is_paused = false
	tick_count = 0
	available_tech_stage = int(new_game_config["available_tech_stage"])
	reset_directives_and_research()
	ResourceManager.reset_for_new_game()
	TerrainGenerator.clear_cache()
