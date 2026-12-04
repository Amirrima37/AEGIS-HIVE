extends Node2D

const LIFETIME := 0.46
static var _light_texture: GradientTexture2D

var _paths: Array[PackedVector2Array] = []
var _contact_paths: Array[PackedVector2Array] = []
var _light: PointLight2D
var _remaining := LIFETIME
var _core := 1.0

func start(sky_offset: Vector2, affected_z: int, rng: RandomNumberGenerator) -> void:
	var channel := _jagged_path(sky_offset, Vector2.ZERO, 6, 0.27, rng)
	_paths.append(channel)
	var heading := sky_offset.normalized()
	for i in range(4):
		var origin := channel[(i + 2) * 8]
		var side := -1.0 if i % 2 == 0 else 1.0
		var length := sky_offset.length() * rng.randf_range(0.13, 0.43)
		var fork := origin + heading.rotated(side * rng.randf_range(0.65, 1.7)) * length
		_paths.append(_jagged_path(origin, fork, 4, 0.31, rng))
	for i in range(3):
		var travel := Vector2.from_angle(rng.randf_range(-PI, PI)) * rng.randf_range(23.0, 62.0)
		travel.y *= 0.52
		_contact_paths.append(_jagged_path(Vector2.ZERO, travel, 3, 0.24, rng))

	if _light_texture == null:
		var falloff := Gradient.new()
		falloff.offsets = PackedFloat32Array([0.0, 0.20, 0.53, 1.0])
		falloff.colors = PackedColorArray([Color.WHITE, Color(0.79, 0.79, 0.79), Color(0.30, 0.30, 0.30), Color.BLACK])
		_light_texture = GradientTexture2D.new()
		_light_texture.gradient = falloff
		_light_texture.width = 256
		_light_texture.height = 256
		_light_texture.fill = GradientTexture2D.FILL_RADIAL
		_light_texture.fill_from = Vector2(0.5, 0.5)
		_light_texture.fill_to = Vector2(1.0, 0.5)
	_light = PointLight2D.new()
	_light.texture = _light_texture
	_light.texture_scale = 3.9
	_light.color = Color(0.79, 0.84, 0.97)
	_light.energy = 0.66
	_light.range_z_min = (affected_z - 1) * 10
	_light.range_z_max = affected_z * 10 + 7
	add_child(_light)
	queue_redraw()

func _jagged_path(a: Vector2, b: Vector2, levels: int, roughness: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var points := PackedVector2Array([a, b])
	for level in range(levels):
		var refined := PackedVector2Array([a])
		for index in range(points.size() - 1):
			var first := points[index]
			var last := points[index + 1]
			var perpendicular := (last - first).orthogonal()
			var midpoint := first.lerp(last, rng.randf_range(0.36, 0.64))
			refined.append(midpoint + perpendicular * rng.randf_range(-roughness, roughness))
			refined.append(last)
		points = refined
	return points

func _process(delta: float) -> void:
	_remaining -= delta
	if _remaining <= 0.0:
		queue_free()
		return
	var age := LIFETIME - _remaining
	_core = exp(-age * 13.0) + 0.20 * exp(-pow((age - 0.115) * 36.0, 2.0))
	_light.energy = minf(0.80, 0.68 * _core + 0.18 * exp(-age * 6.0))
	queue_redraw()

func _draw() -> void:
	for index in range(_paths.size()):
		var intensity := _core if index == 0 else _core * 0.48
		var width := 2.55 if index == 0 else 1.15
		draw_polyline(_paths[index], Color(0.35, 0.43, 0.69, intensity * 0.12), width * 8.0, true)
		draw_polyline(_paths[index], Color(0.64, 0.71, 0.93, intensity * 0.35), width * 3.2, true)
		draw_polyline(_paths[index], Color(0.93, 0.96, 1.0, intensity), width, true)
	for path in _contact_paths:
		draw_polyline(path, Color(0.69, 0.76, 0.91, _core * 0.25), 5.2, true)
		draw_polyline(path, Color(0.97, 0.97, 0.91, _core * 0.61), 1.2, true)
