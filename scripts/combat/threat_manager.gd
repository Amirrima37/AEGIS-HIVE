class_name ThreatManager
extends Node

@export var enemy_manager: EnemyManager = null
@export var cataclysm_controller: CataclysmController = null
@export var building_manager: BuildingManager = null
@export var layer_manager: LayerManager = null

var current_wave: int = 0
var countdown_seconds: float = 90.0
var wave_active: bool = false
var auto_waves_enabled: bool = true
var next_threat_type: String = "РОЙ ФАУНЫ"

var _countdown_emit_acc: float = 0.0
var _wave_interval := 1.0
var _enemy_strength := 1.0
var _cataclysm_every := 3
var _boss_every := 4

func _ready() -> void:
	if GameState.has_colony_config:
		var config := GameState.new_game_config
		auto_waves_enabled = bool(config["auto_waves_enabled"])
		countdown_seconds = float(config["countdown_seconds"])
		_wave_interval = float(config["wave_interval"])
		_enemy_strength = float(config["enemy_strength"])
		_cataclysm_every = [0, 5, 3, 2][int(config["cataclysm_frequency"])]
		_boss_every = [0, 6, 4, 3][int(config["boss_frequency"])]
	_find_dependencies()
	next_threat_type = _compute_next_threat_label(1)
	if EventBus:
		if EventBus.has_signal("enemy_died"):
			EventBus.enemy_died.connect(_on_enemy_died)
	_emit_countdown_status()

func _find_dependencies() -> void:
	if (enemy_manager == null or not is_instance_valid(enemy_manager)) and is_inside_tree():
		enemy_manager = get_tree().root.find_child("EnemyManager", true, false)
	if (cataclysm_controller == null or not is_instance_valid(cataclysm_controller)) and is_inside_tree():
		cataclysm_controller = get_tree().root.find_child("CataclysmController", true, false)
	if (building_manager == null or not is_instance_valid(building_manager)) and is_inside_tree():
		building_manager = get_tree().root.find_child("BuildingManager", true, false)
	if (layer_manager == null or not is_instance_valid(layer_manager)) and is_inside_tree():
		layer_manager = get_tree().root.find_child("LayerManager", true, false)

func _process(delta: float) -> void:
	step_countdown(delta)

func step_countdown(delta: float) -> void:
	_find_dependencies()
	if GameState:
		if GameState.is_paused or GameState.game_speed <= 0.0 or GameState.colony_collapsed:
			return
	var speed := GameState.game_speed if GameState else 1.0
	var scaled_dt := delta * speed

	if wave_active:
		if enemy_manager and enemy_manager.get_alive_count() <= 0:
			_finish_wave()
			return
		_countdown_emit_acc += delta
		if _countdown_emit_acc >= 0.25:
			_countdown_emit_acc = 0.0
			_emit_countdown_status()
		return

	if not auto_waves_enabled:
		return
	if GameState and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode():
		return

	countdown_seconds = maxf(0.0, countdown_seconds - scaled_dt)
	_countdown_emit_acc += delta
	if _countdown_emit_acc >= 0.25 or countdown_seconds <= 0.0:
		_countdown_emit_acc = 0.0
		_emit_countdown_status()

	if countdown_seconds <= 0.0:
		trigger_next_wave()

func _compute_next_threat_label(wave_idx: int) -> String:
	if _boss_every > 0 and wave_idx % _boss_every == 0:
		return "СУЩНОСТЬ"
	if _cataclysm_every > 0 and wave_idx % _cataclysm_every == 0:
		return "КАТАКЛИЗМ + РОЙ"
	if wave_idx >= 2:
		return "ХИЩНИКИ + РОЙ"
	return "РОЙ ФАУНЫ"

func _get_next_wave_interval(completed_wave: int) -> float:
	return clampf(80.0 - float(completed_wave) * 2.0, 65.0, 80.0) * _wave_interval

func _emit_countdown_status() -> void:
	if EventBus == null or not EventBus.has_signal("threat_countdown_updated"):
		return
	var alive := enemy_manager.get_alive_count() if enemy_manager else 0
	var display_wave := current_wave if wave_active else (current_wave + 1)
	EventBus.threat_countdown_updated.emit(display_wave, countdown_seconds, next_threat_type, alive)

func trigger_next_wave() -> void:
	_find_dependencies()
	current_wave += 1
	wave_active = true
	countdown_seconds = 0.0

	var b_count := building_manager.get_all_buildings().size() if building_manager else 1
	var scale_bonus := int(b_count / 10)
	var swarmer_count := mini(24, 3 + current_wave * 2 + scale_bonus)
	var stalker_count := (1 + int(current_wave / 2)) if current_wave >= 2 else 0

	if enemy_manager:
		for _i in range(roundi(swarmer_count * _enemy_strength)):
			enemy_manager.spawn_enemy(&"fauna_swarmer", 0)
		for _j in range(roundi(stalker_count * _enemy_strength)):
			enemy_manager.spawn_enemy(&"fauna_stalker", 0)

		# Underground burrowers if Geofront layers (z < 0) exist
		if layer_manager and layer_manager.has_method("get_existing_z_levels"):
			var underground_z: Array[int] = []
			for lvl in layer_manager.get_existing_z_levels():
				if int(lvl) < 0:
					underground_z.append(int(lvl))
			if not underground_z.is_empty():
				var burrower_count := 1 + int(current_wave / 2)
				for k in range(roundi(burrower_count * _enemy_strength)):
					var tz := underground_z[k % underground_z.size()]
					enemy_manager.spawn_enemy(&"fauna_burrower", tz)

	if _cataclysm_every > 0 and current_wave % _cataclysm_every == 0:
		var cat_idx := (current_wave / _cataclysm_every - 1) % 3
		var cat_types := ["acid_rain", "ion_storm", "seismic_quake"]
		trigger_cataclysm(cat_types[cat_idx])

	if _boss_every > 0 and current_wave % _boss_every == 0:
		spawn_entity_boss(0)

	next_threat_type = _compute_next_threat_label(current_wave + 1)
	if EventBus and EventBus.has_signal("enemy_wave_start"):
		EventBus.enemy_wave_start.emit(current_wave)
	_emit_countdown_status()

func trigger_cataclysm(type_id: String = "") -> void:
	_find_dependencies()
	if cataclysm_controller == null:
		return
	var chosen := type_id
	if chosen == "":
		var opts := ["acid_rain", "ion_storm", "seismic_quake"]
		chosen = opts[current_wave % opts.size()]
	match chosen:
		"acid_rain":
			cataclysm_controller.start_acid_rain(5, 45)
		"ion_storm":
			cataclysm_controller.start_ion_storm(5)
		"seismic_quake":
			cataclysm_controller.start_seismic_quake()

func spawn_entity_boss(z: int = 0) -> EntityBoss:
	_find_dependencies()
	if enemy_manager == null:
		return null
	if not wave_active:
		current_wave = maxi(1, current_wave + 1)
		wave_active = true
		if EventBus and EventBus.has_signal("enemy_wave_start"):
			EventBus.enemy_wave_start.emit(current_wave)
	var boss := enemy_manager.spawn_enemy(&"entity_core_harbinger", z) as EntityBoss
	_emit_countdown_status()
	return boss

func trigger_energy_overload() -> bool:
	_find_dependencies()
	if enemy_manager == null:
		return false
	return enemy_manager.activate_city_energy_overload()

func _on_enemy_died(_enemy: Node2D, _z: int, _core_drop: int) -> void:
	if wave_active and enemy_manager and enemy_manager.get_alive_count() <= 0:
		_finish_wave()
	else:
		_emit_countdown_status()

func _finish_wave() -> void:
	if not wave_active:
		return
	wave_active = false
	countdown_seconds = _get_next_wave_interval(current_wave)
	next_threat_type = _compute_next_threat_label(current_wave + 1)
	if EventBus and EventBus.has_signal("enemy_wave_ended"):
		EventBus.enemy_wave_ended.emit(current_wave)
	_emit_countdown_status()
