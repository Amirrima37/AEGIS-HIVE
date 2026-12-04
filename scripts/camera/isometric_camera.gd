extends Camera2D
class_name IsometricCamera

@export var pan_speed: float = 800.0
@export var min_zoom: float = 0.35
@export var max_zoom: float = 3.0
@export var zoom_step: float = 0.15
@export var zoom_smoothness: float = 12.0
@export var layer_manager: LayerManager = null
@export var phantom_cam: PhantomCamera2D = null
@export var shake_emitter: PhantomCameraNoiseEmitter2D = null

var _target_zoom: Vector2 = Vector2.ONE
var _zoom_anchor_screen: Vector2 = Vector2.ZERO
var _is_dragging: bool = false

func _get_layer_manager() -> LayerManager:
	if layer_manager and is_instance_valid(layer_manager):
		return layer_manager
	if is_inside_tree():
		layer_manager = get_tree().root.find_child("LayerManager", true, false)
		return layer_manager
	return null

func bind_phantom_camera(p_cam: PhantomCamera2D, p_emitter: PhantomCameraNoiseEmitter2D = null) -> void:
	phantom_cam = p_cam
	if p_emitter != null:
		shake_emitter = p_emitter
	if is_instance_valid(phantom_cam):
		phantom_cam.position = _clamp_camera_position(phantom_cam.position)
		_target_zoom = phantom_cam.get_zoom()
		zoom = _target_zoom

func _ready() -> void:
	_target_zoom = phantom_cam.get_zoom() if is_instance_valid(phantom_cam) else zoom
	# Allow mouse to be used even without UI focus
	position_smoothing_enabled = false
	if EventBus:
		if EventBus.has_signal("cataclysm_started"):
			EventBus.cataclysm_started.connect(_on_cataclysm_started)
		if EventBus.has_signal("entity_spawned"):
			EventBus.entity_spawned.connect(_on_entity_spawned)

func _get_camera_position() -> Vector2:
	if is_instance_valid(phantom_cam):
		return phantom_cam.position
	return position

func _set_camera_position(pos: Vector2) -> void:
	var clamped := _clamp_camera_position(pos)
	if is_instance_valid(phantom_cam):
		phantom_cam.position = clamped
	else:
		position = clamped

func _clamp_camera_position(pos: Vector2) -> Vector2:
	if is_instance_valid(phantom_cam):
		return Vector2(
			clampf(pos.x, float(phantom_cam.limit_left), float(phantom_cam.limit_right)),
			clampf(pos.y, float(phantom_cam.limit_top), float(phantom_cam.limit_bottom))
		)
	return pos

func _get_camera_zoom() -> Vector2:
	if is_instance_valid(phantom_cam):
		return phantom_cam.get_zoom()
	return zoom

func _set_camera_zoom(val: Vector2) -> void:
	if is_instance_valid(phantom_cam):
		phantom_cam.set_zoom(val)
	else:
		zoom = val

func _on_cataclysm_started(cataclysm_type: String, target_z: int) -> void:
	if cataclysm_type == "seismic_quake" and (GameState.current_layer == target_z or (GameState.current_layer == 0 and target_z < 0)):
		trigger_shake(38.0 / maxf(0.35, _get_camera_zoom().x), 0.95)

func _on_entity_spawned(_entity: Node2D, _z_level: int) -> void:
	trigger_shake(9.0, 0.4)

func trigger_shake(strength: float, duration: float = 0.4) -> void:
	if not SettingsManager.values["camera_shake"]:
		return
	if not is_instance_valid(shake_emitter):
		if is_inside_tree():
			var found = get_tree().root.find_child("CameraShakeEmitter", true, false)
			if found is PhantomCameraNoiseEmitter2D:
				shake_emitter = found
	if is_instance_valid(shake_emitter):
		if shake_emitter.noise == null:
			var n := PhantomCameraNoise2D.new()
			n.frequency = 8.0
			n.positional_noise = true
			n.rotational_noise = false
			shake_emitter.noise = n
		shake_emitter.noise.amplitude = maxf(1.0, strength)
		var total := maxf(0.1, duration)
		shake_emitter.growth_time = 0.02
		shake_emitter.duration = maxf(0.05, total * 0.35)
		shake_emitter.decay_time = maxf(0.05, total * 0.60)
		shake_emitter.emit()
	elif is_instance_valid(phantom_cam):
		phantom_cam.emit_noise(Transform2D(0.0, Vector2(strength * 0.5, strength * 0.5)))

func _process(delta: float) -> void:
	_handle_keyboard_pan(delta)
	_handle_zoom_lerp(delta)

func _handle_keyboard_pan(delta: float) -> void:
	var dir := Input.get_vector("pan_left", "pan_right", "pan_up", "pan_down")
	if dir != Vector2.ZERO:
		var cur_zoom := _get_camera_zoom()
		# Normalize and scale so screen movement speed feels natural regardless of zoom
		var speed := pan_speed * float(SettingsManager.values["pan_multiplier"])
		_set_camera_position(_get_camera_position() + dir.normalized() * (speed / maxf(0.05, cur_zoom.x)) * delta)

func _handle_zoom_lerp(delta: float) -> void:
	var cur_zoom := _get_camera_zoom()
	if cur_zoom == _target_zoom:
		return
	var weight := 1.0 - exp(-maxf(0.0, zoom_smoothness) * delta)
	var next_zoom := cur_zoom.lerp(_target_zoom, weight)
	if next_zoom.distance_to(_target_zoom) < 0.001:
		next_zoom = _target_zoom
	var anchor_offset := _zoom_anchor_screen - get_viewport_rect().get_center()
	_set_camera_position(_get_camera_position() + anchor_offset / cur_zoom - anchor_offset / next_zoom)
	_set_camera_zoom(next_zoom)
	# The Phantom Camera host applies position and zoom later in this frame.
	EventBus.camera_zoom_changed.emit.call_deferred(next_zoom.x)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_PAUSED]:
		_is_dragging = false

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_MIDDLE or event.button_index == MOUSE_BUTTON_RIGHT:
			_is_dragging = false

func _unhandled_input(event: InputEvent) -> void:
	# Mouse drag pan (Middle mouse button or Right mouse button)
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE or event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				_is_dragging = true
				get_viewport().set_input_as_handled()
			else:
				if _is_dragging:
					_is_dragging = false
					get_viewport().set_input_as_handled()
		
		# Mouse wheel zoom
		elif event.is_pressed():
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_zoom_at_mouse(1.0 + zoom_step * float(SettingsManager.values["zoom_multiplier"]), event.position)
				get_viewport().set_input_as_handled()
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_zoom_at_mouse(1.0 / (1.0 + zoom_step * float(SettingsManager.values["zoom_multiplier"])), event.position)
				get_viewport().set_input_as_handled()
	
	elif event is InputEventMouseMotion and _is_dragging:
		_set_camera_position(_get_camera_position() - event.relative / _get_camera_zoom())
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("create_layer_above", false, true):
		_request_create_layer(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("create_layer_below", false, true):
		_request_create_layer(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("layer_up", false, true):
		EventBus.layer_change_requested.emit(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("layer_down", false, true):
		EventBus.layer_change_requested.emit(-1)
		get_viewport().set_input_as_handled()

func _zoom_at_mouse(factor: float, mouse_screen_pos: Vector2) -> void:
	var new_zoom_val := clampf(_target_zoom.x * factor, min_zoom, max_zoom)
	_zoom_anchor_screen = mouse_screen_pos
	_target_zoom = Vector2(new_zoom_val, new_zoom_val)

func _request_create_layer(direction: int) -> void:
	# Direction: +1 for upper floor, -1 for underground
	var lm = _get_layer_manager()
	var prev_count: int = lm.get_existing_z_levels().size() if (lm and lm.has_method("get_existing_z_levels")) else 0
	if direction > 0:
		EventBus.request_create_layer_above.emit()
	else:
		EventBus.request_create_layer_below.emit()
	# When the player explicitly triggers layer creation via Shift+Q / Shift+E,
	# switch directly to the newly unlocked layer for clear visual feedback.
	if lm and lm.has_method("get_existing_z_levels"):
		var keys: Array = lm.get_existing_z_levels()
		if keys.size() > prev_count and not keys.is_empty():
			var target_z = keys.max() if direction > 0 else keys.min()
			EventBus.layer_jump_requested.emit(target_z)
