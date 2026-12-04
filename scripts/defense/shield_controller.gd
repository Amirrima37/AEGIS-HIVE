class_name ShieldController
extends Node2D

signal shield_depleted()

var building_manager: BuildingManager = null
var network_manager: NetworkManager = null

var is_active: bool = false
var energy_per_sec: float = 2.0
var shield_radius: float = 6.0 # В тайлах

# Хранилище визуальных эффектов куполов
var _dome_nodes: Dictionary = {} # Building -> Node2D
static var _shared_dome_shader: Shader = null

func _init(p_building_manager: BuildingManager = null, p_network_manager: NetworkManager = null) -> void:
	building_manager = p_building_manager
	network_manager = p_network_manager

func _get_building_manager() -> BuildingManager:
	if building_manager and is_instance_valid(building_manager):
		return building_manager
	if is_inside_tree():
		building_manager = get_tree().root.find_child("BuildingManager", true, false)
		return building_manager
	return null

func _ready() -> void:
	if EventBus:
		if EventBus.has_signal("enemy_wave_start"):
			EventBus.enemy_wave_start.connect(func(_idx): activate())
		if EventBus.has_signal("enemy_wave_ended"):
			EventBus.enemy_wave_ended.connect(_on_wave_ended)
		if EventBus.has_signal("aegis_protocol_toggled"):
			EventBus.aegis_protocol_toggled.connect(_on_aegis_toggled)
		if EventBus.has_signal("network_updated"):
			EventBus.network_updated.connect(func(_t): _refresh_domes_if_active())
		if EventBus.has_signal("building_placed"):
			EventBus.building_placed.connect(func(_b): _refresh_domes_if_active())
		if EventBus.has_signal("building_damaged"):
			EventBus.building_damaged.connect(_on_building_hp_changed)
		if EventBus.has_signal("building_repaired"):
			EventBus.building_repaired.connect(_on_building_hp_changed)
		EventBus.building_removed.connect(_on_building_removed)
		if EventBus.has_signal("tick"):
			EventBus.tick.connect(_on_tick)
		if EventBus.has_signal("tech_effect_applied"):
			EventBus.tech_effect_applied.connect(_on_tech_effect_applied)

func _on_tech_effect_applied(tech_id: StringName) -> void:
	if tech_id == &"resonant_shields":
		_refresh_domes_if_active()

func has_resonant_shields() -> bool:
	return GameState != null and GameState.is_tech_unlocked(&"resonant_shields")

func get_shield_hp_multiplier() -> float:
	return 1.5 if has_resonant_shields() else 1.0

func _on_tick(_tick_count: int) -> void:
	# Энергопотребление генераторов щита учитывается централизованно в TickManager.run_tick()
	# строго тогда, когда щит активен (волна или Протокол «Эгида»), без двойного списания.
	if not is_active:
		return
	var active_gens = get_active_generators()
	if active_gens.is_empty():
		return

func _on_wave_ended(_idx: int) -> void:
	# Under active Aegis Protocol, shields remain forced in readiness even between waves
	if GameState and GameState.aegis_protocol_active:
		activate()
		return
	deactivate()

func _on_aegis_toggled(active: bool) -> void:
	if active:
		activate()
	else:
		deactivate()

func _refresh_domes_if_active() -> void:
	if is_active:
		_update_domes()

func _on_building_hp_changed(b: Node2D, _arg1: int = 0, _arg2: int = 0) -> void:
	if is_active and _dome_nodes.has(b) and is_instance_valid(_dome_nodes[b]):
		_sync_dome_geometry(b as Building, _dome_nodes[b])
		_dome_nodes[b].queue_redraw()

func activate() -> void:
	is_active = true
	_update_domes()

func deactivate() -> void:
	is_active = false
	_clear_domes()

func _on_building_removed(b: Node2D) -> void:
	if _dome_nodes.has(b):
		if is_instance_valid(_dome_nodes[b]):
			_dome_nodes[b].queue_free()
		_dome_nodes.erase(b)

func get_active_generators(z: int = -999) -> Array[Building]:
	var result: Array[Building] = []
	var bm = _get_building_manager()
	if bm == null:
		return result
	var list = bm.get_all_buildings()
	for b in list:
		if not is_instance_valid(b) or b.data == null or b.current_hp <= 0:
			continue
		if b.data.defense_role == "shield" or b.data.id in [&"shield_generator", &"planetary_shield"]:
			var is_planetary: bool = (b.data.id == &"planetary_shield" or b.data.shield_radius >= 500.0)
			if z != -999 and b.z_level != z and not is_planetary:
				continue
			if b.is_operational and b.connected_to_power:
				result.append(b)
	return result

## Проверка, находится ли позиция/футпринт под защитой силового купола
func is_position_shielded(z: int, grid_pos: Vector2i, tile_size: Vector2i = Vector2i(1, 1)) -> bool:
	if not is_active:
		return false
	var target_center := Vector2(grid_pos) + Vector2(tile_size) * 0.5
	var generators = get_active_generators(z)
	for gen in generators:
		var eff = gen.get_efficiency() if gen.has_method("get_efficiency") else 1.0
		if eff <= 0.0:
			continue
		var base_rad = gen.data.shield_radius if gen.data.shield_radius > 0.0 else shield_radius
		var rad = base_rad * eff
		var center = Vector2(gen.grid_position) + Vector2(gen.data.tile_size) * 0.5
		if center.distance_to(target_center) <= rad:
			return true
	return false

## Поглощение входящего урона щитом. Возвращает остаточный непоглощенный урон.
func absorb_damage(z: int, grid_pos: Vector2i, damage: int, tile_size: Vector2i = Vector2i(1, 1)) -> int:
	if not is_active or damage <= 0:
		return damage
		
	var generators = get_active_generators(z)
	if generators.is_empty():
		shield_depleted.emit()
		if EventBus and EventBus.has_signal("shield_depleted"):
			EventBus.shield_depleted.emit()
		return damage
		
	var target_center := Vector2(grid_pos) + Vector2(tile_size) * 0.5
	var remaining_damage = damage
	for gen in generators:
		var eff = gen.get_efficiency() if gen.has_method("get_efficiency") else 1.0
		if eff <= 0.0:
			continue
		var base_rad = gen.data.shield_radius if gen.data.shield_radius > 0.0 else shield_radius
		var rad = base_rad * eff
		var center = Vector2(gen.grid_position) + Vector2(gen.data.tile_size) * 0.5
		if center.distance_to(target_center) <= rad:
			var absorb_ratio = clampf(eff, 0.0, 1.0)
			var absorbed = int(round(float(remaining_damage) * absorb_ratio))
			if absorbed > 0:
				remaining_damage -= absorbed
				_flash_shield_visual(gen)
			if remaining_damage <= 0:
				return 0
			
	return remaining_damage

func _flash_shield_visual(gen: Building) -> void:
	if _dome_nodes.has(gen) and is_instance_valid(_dome_nodes[gen]):
		var dome: Node2D = _dome_nodes[gen]
		var rect := dome.get_node_or_null("DomeShaderRect") as ColorRect
		var mat := rect.material as ShaderMaterial if rect else null
		var tween = create_tween()
		if mat:
			mat.set_shader_parameter("flash_intensity", 1.0)
			tween.tween_method(func(v: float): mat.set_shader_parameter("flash_intensity", v), 1.0, 0.0, 0.35)
		else:
			tween.tween_property(dome, "modulate:a", 1.0, 0.05)
			tween.tween_property(dome, "modulate:a", 0.75, 0.3)

static func get_dome_shader() -> Shader:
	if _shared_dome_shader == null and ResourceLoader.exists("res://shaders/shield_dome.gdshader"):
		_shared_dome_shader = load("res://shaders/shield_dome.gdshader") as Shader
	return _shared_dome_shader

func _sync_dome_geometry(gen: Building, dome: Node2D) -> void:
	if not is_instance_valid(gen) or gen.data == null or not is_instance_valid(dome):
		return
	var eff = gen.get_efficiency() if gen.has_method("get_efficiency") else 1.0
	var base_rad = gen.data.shield_radius if gen.data.shield_radius > 0.0 else shield_radius
	var visual_rad = minf(base_rad, 32.0) # Cap GPU rect size for Planetary Shield (radius 999)
	var rad_px = visual_rad * maxf(0.0, eff) * 64.0 * sqrt(2.0)
	var rect := dome.get_node_or_null("DomeShaderRect") as ColorRect
	if rect:
		rect.size = Vector2(rad_px * 2.0, rad_px * 2.0)
		rect.position = Vector2(-rad_px, -rad_px)

func _update_domes() -> void:
	if not is_inside_tree() or not is_active:
		return
	var dome_shader := get_dome_shader()
	var active_gens = get_active_generators()
	for old_gen in _dome_nodes.keys():
		if not active_gens.has(old_gen) or not is_instance_valid(old_gen):
			if is_instance_valid(_dome_nodes[old_gen]):
				_dome_nodes[old_gen].queue_free()
			_dome_nodes.erase(old_gen)
	for gen in active_gens:
		if not _dome_nodes.has(gen):
			var dome = Node2D.new()
			dome.name = "ShieldDome"
			dome.z_index = 5
			# Dimetric 2:1 isometric projection ellipse matching world grid Euclidean radius
			dome.scale = Vector2(1.0, 0.5)
			if dome_shader:
				var rect := ColorRect.new()
				rect.name = "DomeShaderRect"
				rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
				rect.color = Color.WHITE
				var mat := ShaderMaterial.new()
				mat.shader = dome_shader
				rect.material = mat
				dome.add_child(rect)
				_sync_dome_geometry(gen, dome)
			else:
				dome.modulate.a = 0.45
				dome.draw.connect(func():
					if not is_instance_valid(gen) or gen.data == null:
						return
					var eff = gen.get_efficiency() if gen.has_method("get_efficiency") else 1.0
					var base_rad = gen.data.shield_radius if gen.data.shield_radius > 0.0 else shield_radius
					var rad_px = base_rad * maxf(0.0, eff) * 64.0 * sqrt(2.0)
					dome.draw_arc(Vector2.ZERO, rad_px, 0, TAU, 48, Color(0.2, 0.78, 1.0, 0.85), 2.5, true)
					dome.draw_circle(Vector2.ZERO, rad_px, Color(0.1, 0.55, 0.95, 0.16))
				)
			gen.add_child(dome)
			_dome_nodes[gen] = dome
		elif is_instance_valid(_dome_nodes[gen]):
			_sync_dome_geometry(gen, _dome_nodes[gen])
			_dome_nodes[gen].queue_redraw()

func _clear_domes() -> void:
	for gen in _dome_nodes.keys():
		if is_instance_valid(_dome_nodes[gen]):
			_dome_nodes[gen].queue_free()
	_dome_nodes.clear()
