class_name EntityBoss
extends EnemyUnit

var max_anomaly_shield: int = 2000
var anomaly_shield_hp: int = 2000
var vulnerable_timer: float = 0.0

var _barrier_node: Node2D = null
var _barrier_pulse_phase: float = 0.0

func init(p_data: EnemyData, p_pos: Vector2i, p_z: int, p_tml: TileMapLayer = null) -> void:
	super.init(p_data, p_pos, p_z, p_tml)
	max_anomaly_shield = p_data.anomaly_shield_hp if (p_data and p_data.anomaly_shield_hp > 0) else 2000
	anomaly_shield_hp = max_anomaly_shield
	vulnerable_timer = 0.0
	_setup_barrier_visual()

func _setup_barrier_visual() -> void:
	if _barrier_node == null:
		_barrier_node = Node2D.new()
		_barrier_node.name = "AnomalyBarrier"
		_barrier_node.z_index = 3
		_barrier_node.draw.connect(_on_draw_barrier)
		add_child(_barrier_node)
	_barrier_node.visible = has_active_barrier()
	_barrier_node.queue_redraw()

func has_active_barrier() -> bool:
	return anomaly_shield_hp > 0 and vulnerable_timer <= 0.0

func _on_draw_barrier() -> void:
	if _barrier_node == null or is_dead:
		return
	if not has_active_barrier():
		return
	var pulse := 0.5 + 0.5 * sin(_barrier_pulse_phase)
	var ratio := clampf(float(anomaly_shield_hp) / float(maxi(1, max_anomaly_shield)), 0.15, 1.0)
	var rx := 96.0
	var ry := 52.0
	var center := Vector2(0.0, -48.0)
	var pts := PackedVector2Array()
	for i in range(7):
		var ang := float(i % 6) * (TAU / 6.0)
		pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
	_barrier_node.draw_colored_polygon(pts, Color(0.85, 0.92, 1.0, (0.10 + 0.12 * pulse) * ratio))
	_barrier_node.draw_polyline(pts, Color(0.70, 0.90, 1.0, 0.55 + 0.35 * pulse), 2.5, true)

func _on_draw_status_bar() -> void:
	if is_dead or _hp_bar_node == null or data == null:
		return
	var max_hp := maxi(1, data.max_hp)
	var w := 110.0
	var h := 6.0
	var y_hp := -152.0
	var hp_ratio := clampf(float(current_hp) / float(max_hp), 0.0, 1.0)
	_hp_bar_node.draw_rect(Rect2(-w * 0.5, y_hp, w, h), Color(0.08, 0.09, 0.12, 0.88))
	_hp_bar_node.draw_rect(Rect2(-w * 0.5, y_hp, w * hp_ratio, h), Color(0.95, 0.28, 0.22, 0.95))
	if max_anomaly_shield > 0:
		var sh_ratio := clampf(float(anomaly_shield_hp) / float(max_anomaly_shield), 0.0, 1.0)
		var y_sh := y_hp - 8.0
		_hp_bar_node.draw_rect(Rect2(-w * 0.5, y_sh, w, 5.0), Color(0.08, 0.10, 0.16, 0.88))
		_hp_bar_node.draw_rect(Rect2(-w * 0.5, y_sh, w * sh_ratio, 5.0), Color(0.65, 0.88, 1.0, 0.95))

func _process(delta: float) -> void:
	super._process(delta)
	if is_dead:
		return
	var speed := GameState.game_speed if (GameState and not GameState.is_paused) else 0.0
	if has_active_barrier() and is_instance_valid(_barrier_node):
		_barrier_pulse_phase += delta * 4.5
		_barrier_node.visible = true
		_barrier_node.queue_redraw()
	elif is_instance_valid(_barrier_node) and _barrier_node.visible:
		_barrier_node.visible = false
	if vulnerable_timer > 0.0 and speed > 0.0:
		vulnerable_timer = maxf(0.0, vulnerable_timer - delta * speed)
		if vulnerable_timer <= 0.0 and anomaly_shield_hp <= 0 and not is_dead:
			# Regenerate partial phase barrier after stun window expires
			anomaly_shield_hp = int(round(float(max_anomaly_shield) * 0.5))
			if is_instance_valid(_barrier_node):
				_barrier_node.visible = true
			if is_instance_valid(_hp_bar_node):
				_hp_bar_node.queue_redraw()

func apply_energy_overload(power_amount: int) -> void:
	if is_dead or power_amount <= 0:
		return
	var was_up := anomaly_shield_hp > 0
	var shield_dmg := power_amount * 4
	anomaly_shield_hp = maxi(0, anomaly_shield_hp - shield_dmg)
	if anomaly_shield_hp <= 0:
		vulnerable_timer = 20.0
		if is_instance_valid(_barrier_node):
			_barrier_node.visible = false
		if was_up and EventBus and EventBus.has_signal("entity_shield_broken"):
			EventBus.entity_shield_broken.emit(self)
	if is_instance_valid(_hp_bar_node):
		_hp_bar_node.queue_redraw()

func take_damage(amount: int, damage_source: String = "generic") -> void:
	if is_dead or amount <= 0:
		return
	var hp_damage := amount
	if has_active_barrier():
		if damage_source == "railgun":
			var was_up := anomaly_shield_hp > 0
			anomaly_shield_hp = maxi(0, anomaly_shield_hp - amount)
			hp_damage = maxi(1, int(round(float(amount) * 0.2)))
			if anomaly_shield_hp <= 0:
				vulnerable_timer = 20.0
				if is_instance_valid(_barrier_node):
					_barrier_node.visible = false
				if was_up and EventBus and EventBus.has_signal("entity_shield_broken"):
					EventBus.entity_shield_broken.emit(self)
		elif damage_source == "turret":
			hp_damage = maxi(1, int(float(amount) * 0.05))
		else:
			hp_damage = maxi(1, int(float(amount) * 0.1))

	super.take_damage(hp_damage, damage_source)

func _on_death() -> void:
	var drop := data.core_drop if (data and data.core_drop > 0) else 1
	if ResourceManager:
		ResourceManager.modify_resource("entity_cores", drop)
	if EventBus and EventBus.has_signal("entity_defeated"):
		EventBus.entity_defeated.emit(self, drop)
