class_name ResearchManager
extends Node

const RESEARCH_DIR: String = "res://data/research/"

var _tech_registry: Dictionary = {}   # StringName -> TechData
var _tech_by_branch: Dictionary = {}  # String -> Array[TechData]
var _loaded: bool = false

func _ready() -> void:
	_load_all_tech_data()

func _ensure_loaded() -> void:
	if not _loaded:
		_load_all_tech_data()

func _load_all_tech_data() -> void:
	_tech_registry.clear()
	_tech_by_branch.clear()

	var files := ResourceLoader.list_directory(RESEARCH_DIR)
	files.sort()

	for f_name in files:
		if not f_name.ends_with(".tres"):
			continue
		var path := RESEARCH_DIR + f_name
		var tech := load(path) as TechData
		if tech and tech.id != &"":
			_tech_registry[tech.id] = tech
			var branch_key: String = tech.branch if tech.branch != "" else "general"
			if not _tech_by_branch.has(branch_key):
				_tech_by_branch[branch_key] = []
			_tech_by_branch[branch_key].append(tech)

	_loaded = true
	if EventBus and EventBus.has_signal("tech_tree_loaded"):
		EventBus.tech_tree_loaded.emit()

func reload_tech_data() -> void:
	_loaded = false
	_load_all_tech_data()

# --- Запросы реестра ---
func get_tech(tech_id: StringName) -> TechData:
	_ensure_loaded()
	return _tech_registry.get(tech_id, null)

func get_all_techs() -> Array:
	_ensure_loaded()
	return _tech_registry.values()

func get_branch_techs(branch: String) -> Array:
	_ensure_loaded()
	return _tech_by_branch.get(branch, [])

func get_tech_unlocking_building(building_id: StringName) -> TechData:
	_ensure_loaded()
	for tech in _tech_registry.values():
		if tech is TechData and tech.unlocks_building == building_id:
			return tech
	return null

# Совместимость со списком карточек CommandPanel (динамически из .tres)
func get_tech_list() -> Array[Dictionary]:
	_ensure_loaded()
	var out: Array[Dictionary] = []
	var ordered: Array[TechData] = []
	for t in _tech_registry.values():
		if t is TechData:
			ordered.append(t)
	ordered.sort_custom(func(a: TechData, b: TechData) -> bool:
		if a.min_stage != b.min_stage:
			return a.min_stage < b.min_stage
		if a.branch != b.branch:
			return a.branch < b.branch
		if a.prerequisites.size() != b.prerequisites.size():
			return a.prerequisites.size() < b.prerequisites.size()
		return str(a.id) < str(b.id)
	)
	for tech in ordered:
		out.append(_tech_to_dict(tech))
	return out

func get_tech_def(tech_id: StringName) -> Dictionary:
	var tech := get_tech(tech_id)
	if tech == null:
		return {}
	return _tech_to_dict(tech)

func _tech_to_dict(tech: TechData) -> Dictionary:
	return {
		"id": tech.id,
		"title": tech.title,
		"description": tech.description,
		"branch": tech.branch,
		"cost": {"ore": tech.cost_ore, "materials": tech.cost_materials},
		"cost_entity_cores": tech.cost_entity_cores,
		"ticks_required": tech.ticks_required,
		"prerequisites": tech.prerequisites.duplicate(),
		"available_stage": tech.min_stage,
		"unlocks_building": tech.unlocks_building,
		"effect_description": tech.effect_description
	}

# --- Проверки и статусы ---
func are_prerequisites_met(tech_id: StringName) -> bool:
	var tech := get_tech(tech_id)
	if tech == null:
		return false
	for prereq in tech.prerequisites:
		if not GameState.is_tech_unlocked(prereq):
			return false
	return true

func get_tech_status(tech_id: StringName) -> String:
	if GameState.is_tech_unlocked(tech_id):
		return "unlocked"
	if GameState.active_research_id == tech_id:
		return "researching"
	if are_prerequisites_met(tech_id):
		return "available"
	return "locked"

func can_start_research(tech_id: StringName) -> bool:
	var tech := get_tech(tech_id)
	if tech == null:
		return false
	var stage_limit: int = GameState.available_tech_stage if ("available_tech_stage" in GameState) else 5
	if tech.min_stage > stage_limit:
		return false
	if GameState.is_tech_unlocked(tech_id):
		return false
	if GameState.active_research_id != &"":
		return false
	# Проверка пререквизитов
	for prereq in tech.prerequisites:
		if not GameState.is_tech_unlocked(prereq):
			return false
	# Проверка стоимости
	if not GameState.is_unlimited_mode():
		if not ResourceManager.can_afford({"ore": tech.cost_ore, "materials": tech.cost_materials}):
			return false
		if tech.cost_entity_cores > 0:
			if ResourceManager.get_resource("entity_cores") < tech.cost_entity_cores:
				return false
	return true

func start_research(tech_id: StringName) -> bool:
	if not can_start_research(tech_id):
		return false
	var tech := get_tech(tech_id)
	# Списание ресурсов
	if not GameState.is_unlimited_mode():
		if not ResourceManager.spend({"ore": tech.cost_ore, "materials": tech.cost_materials}):
			return false
		if tech.cost_entity_cores > 0:
			ResourceManager.modify_resource("entity_cores", -tech.cost_entity_cores)
	# Мгновенная разблокировка в Unlimited
	if GameState.is_unlimited_mode():
		_complete_tech(tech_id)
		return true
	GameState.active_research_id = tech_id
	GameState.active_research_progress = 0
	if EventBus and EventBus.has_signal("research_started"):
		EventBus.research_started.emit(tech_id)
	if EventBus and EventBus.has_signal("research_progress_updated"):
		EventBus.research_progress_updated.emit(tech_id, 0, maxi(1, tech.ticks_required))
	return true

# --- Тиковый прогресс (вызывается централизованно из TickManager.run_tick() в Phase 7) ---
func advance_tick() -> void:
	var tech_id := GameState.active_research_id
	if tech_id == &"":
		return
	var tech := get_tech(tech_id)
	if tech == null:
		GameState.active_research_id = &""
		GameState.active_research_progress = 0
		return

	var total := maxi(1, tech.ticks_required)
	var delta_progress := 0

	if tech.min_stage <= 4:
		# Базовые колониальные директивы (например, aegis_protocol Этапа 3) идут через Штаб
		delta_progress = 1
	else:
		# Технологии Этапа 5+ требуют накопленных очков исследований (research_points)
		var rp := ResourceManager.get_resource("research_points")
		if rp <= 0:
			return # Нет ОИ — исследование стоит
		var remaining := maxi(0, total - GameState.active_research_progress)
		delta_progress = mini(rp, remaining)
		if delta_progress <= 0:
			return
		ResourceManager.modify_resource("research_points", -delta_progress)

	GameState.active_research_progress += delta_progress
	if EventBus and EventBus.has_signal("research_progress_updated"):
		EventBus.research_progress_updated.emit(tech_id, GameState.active_research_progress, total)
	if GameState.active_research_progress >= total:
		_complete_tech(tech_id)

func _complete_tech(tech_id: StringName) -> void:
	GameState.unlock_tech(tech_id)
	GameState.active_research_id = &""
	GameState.active_research_progress = 0
	if EventBus and EventBus.has_signal("tech_unlocked"):
		EventBus.tech_unlocked.emit(tech_id)
	_apply_tech_effect(tech_id)

func _apply_tech_effect(tech_id: StringName) -> void:
	if EventBus and EventBus.has_signal("tech_effect_applied"):
		EventBus.tech_effect_applied.emit(tech_id)
