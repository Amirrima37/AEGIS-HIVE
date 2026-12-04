extends CanvasLayer

const QUAKE_PULSE_SECONDS := 1.65
const IonDischarge := preload("res://scripts/world/ion_discharge.gd")
const ACID_VAPOR := preload("res://scenes/world/acid_vapor.tscn")
const STRUCTURAL_DUST := preload("res://scenes/world/fissure_dust.tscn")

@onready var overlay: ColorRect = $Overlay
@onready var colony_frame: BackBufferCopy = $ColonyFrame
@onready var weather_material: ShaderMaterial = overlay.material.duplicate() as ShaderMaterial
@onready var layers: LayerManager = $"../LayerManager"
@onready var buildings: BuildingManager = $"../BuildingManager"
@onready var cataclysms: CataclysmController = $"../CataclysmController"

var _acid_rain_active := false
var _ion_storm_active := false
var _quake_pulse := 0.0
var _viewed_z := 0
var _strength := Vector3.ZERO
var _effect_time := 0.0
var _quake_origin := Vector2.ZERO
var _next_discharge := 0.0
var _discharge: Node2D
var _rng := RandomNumberGenerator.new()
var _acid_plumes: Array[CPUParticles2D] = []
var _structure_plumes: Array[CPUParticles2D] = []

func _ready() -> void:
	# Read the canvas transform after the Phantom Camera host (priority 300).
	process_priority = 310
	overlay.material = weather_material
	_viewed_z = GameState.current_layer
	_rng.randomize()
	cataclysms.acid_contact.connect(_on_acid_contact)
	cataclysms.seismic_contact.connect(_on_seismic_contact)
	EventBus.cataclysm_started.connect(_on_cataclysm_started)
	EventBus.cataclysm_ended.connect(_on_cataclysm_ended)
	EventBus.active_layer_changed.connect(_on_active_layer_changed)
	set_process(false)

func _on_cataclysm_started(kind: String, target_z: int) -> void:
	match kind:
		"acid_rain":
			_acid_rain_active = true
		"ion_storm":
			_ion_storm_active = true
			_next_discharge = 0.18
		"seismic_quake":
			if _viewed_z == target_z or (_viewed_z == 0 and target_z < 0):
				_quake_origin = _nearest_fissure(target_z)
				_quake_pulse = QUAKE_PULSE_SECONDS
			else:
				return
	set_process(true)

func _on_cataclysm_ended(kind: String) -> void:
	match kind:
		"acid_rain":
			_acid_rain_active = false
		"ion_storm":
			_ion_storm_active = false
		"seismic_quake":
			_quake_pulse = 0.0

func _on_active_layer_changed(z: int) -> void:
	if z == _viewed_z:
		return
	_viewed_z = z
	_quake_pulse = 0.0
	_next_discharge = 0.18
	if is_instance_valid(_discharge):
		_discharge.hide()
		_discharge.queue_free()
	if z < 0:
		_strength = Vector3.ZERO
		overlay.hide()
		colony_frame.hide()
	set_process(_acid_rain_active or _ion_storm_active or _strength != Vector3.ZERO)

func _process(delta: float) -> void:
	var outdoors := _viewed_z >= 0
	_strength.x = move_toward(_strength.x, float(outdoors and _acid_rain_active), delta * 4.0)
	_strength.y = move_toward(_strength.y, float(outdoors and _ion_storm_active), delta * 4.0)
	_strength.z = smoothstep(0.0, QUAKE_PULSE_SECONDS, _quake_pulse)
	_quake_pulse = maxf(0.0, _quake_pulse - delta)
	overlay.visible = _strength != Vector3.ZERO
	colony_frame.visible = overlay.visible
	if not overlay.visible:
		set_process(false)
		return
	_effect_time += delta
	var view := get_viewport().get_visible_rect()
	var from_canvas := get_viewport().get_canvas_transform().affine_inverse()
	weather_material.set_shader_parameter("world_origin", from_canvas * view.position)
	weather_material.set_shader_parameter("world_span_x", from_canvas.basis_xform(Vector2(view.size.x, 0)))
	weather_material.set_shader_parameter("world_span_y", from_canvas.basis_xform(Vector2(0, view.size.y)))
	weather_material.set_shader_parameter("quake_origin", _quake_origin)
	weather_material.set_shader_parameter("quake_progress", 1.0 - _quake_pulse / QUAKE_PULSE_SECONDS)
	weather_material.set_shader_parameter("effect_time", _effect_time)
	weather_material.set_shader_parameter("effect_strength", _strength)
	if outdoors and _ion_storm_active:
		_next_discharge -= delta
		if _next_discharge <= 0.0:
			_spawn_discharge(view, from_canvas)
			_next_discharge = _rng.randf_range(1.05, 2.0)

func _nearest_fissure(z: int) -> Vector2:
	var view_center := get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect().get_center()
	var nearest := view_center
	var nearest_distance := INF
	for fissure in cataclysms.get_active_hazards("seismic_fissure"):
		if fissure.z_level == z:
			var distance := view_center.distance_squared_to(fissure.global_position)
			if distance < nearest_distance:
				nearest = fissure.global_position
				nearest_distance = distance
	return view_center + (nearest - view_center).limit_length(1050.0)

func _roof_contact(building: Building) -> Vector2:
	var sprite := building.sprite_node
	if is_instance_valid(sprite) and sprite.texture:
		var rect := sprite.get_rect()
		var roof := Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.28)
		return sprite.to_global(roof)
	return building.global_position

func _on_acid_contact(building: Building) -> void:
	if building.z_level != _viewed_z:
		return
	var contact := _roof_contact(building)
	if not _contact_on_screen(contact):
		return
	_emit_plume(ACID_VAPOR, building.get_parent() as Node2D, contact, _acid_plumes, 14)

func _on_seismic_contact(building: Building) -> void:
	if building.z_level != _viewed_z or not _contact_on_screen(building.global_position):
		return
	var scene_root := building.get_parent() as Node2D
	var dust := _emit_plume(STRUCTURAL_DUST, scene_root, building.global_position, _structure_plumes, 8)
	if dust:
		dust.name = "StructuralDust"
		dust.amount = 22
		dust.emission_rect_extents = Vector2(32, 13) * minf(float(building.data.tile_size.x), 2.0)
		var debris := dust.get_node("ConcreteChips") as CPUParticles2D
		debris.amount = 10

func _contact_on_screen(contact: Vector2) -> bool:
	var view := get_viewport().get_visible_rect().grow(100.0)
	return view.has_point(get_viewport().get_canvas_transform() * contact)

func _emit_plume(scene: PackedScene, container: Node2D, contact: Vector2,
		active: Array[CPUParticles2D], limit: int) -> CPUParticles2D:
	for index in range(active.size() - 1, -1, -1):
		if not is_instance_valid(active[index]):
			active.remove_at(index)
	if active.size() >= limit or container == null:
		return null
	var particles := scene.instantiate() as CPUParticles2D
	particles.position = container.to_local(contact)
	particles.finished.connect(particles.queue_free, CONNECT_ONE_SHOT)
	container.add_child(particles)
	active.append(particles)
	return particles

func _spawn_discharge(view: Rect2, from_canvas: Transform2D) -> void:
	var layer := layers.get_layer_data(_viewed_z)
	if layer == null:
		return
	var tilemap := layer.tile_map_layer
	var toward_canvas := from_canvas.affine_inverse()
	var allowed := view.grow(-minf(125.0, minf(view.size.x, view.size.y) * 0.16))
	var wanted := allowed.position + allowed.size * Vector2(_rng.randf_range(0.25, 0.75), _rng.randf_range(0.48, 0.85))
	var best := INF
	var contact := Vector2.ZERO
	for building in buildings.get_buildings_on_layer(_viewed_z):
		if not is_instance_valid(building):
			continue
		var roof := _roof_contact(building)
		var screen_pos := toward_canvas * roof
		var score := screen_pos.distance_squared_to(wanted)
		if score < best and allowed.has_point(screen_pos) and cataclysms.is_tile_ion_disrupted(_viewed_z, building.grid_position):
			contact = roof
			best = score
	if best == INF:
		var cell := tilemap.local_to_map(tilemap.to_local(from_canvas * wanted))
		if tilemap.get_cell_source_id(cell) < 0:
			return
		contact = tilemap.to_global(tilemap.map_to_local(cell))

	var screen_pos := toward_canvas * contact
	var side := -1.0 if screen_pos.x > view.get_center().x else 1.0
	var origin := Vector2(screen_pos.x + side * view.size.x * _rng.randf_range(0.16, 0.40), -view.size.y * 0.14)
	var bolt := IonDischarge.new()
	bolt.z_index = 7
	bolt.position = tilemap.to_local(contact)
	tilemap.add_child(bolt)
	bolt.start(from_canvas * origin - contact, _viewed_z, _rng)
	_discharge = bolt
