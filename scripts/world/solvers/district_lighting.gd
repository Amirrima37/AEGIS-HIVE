extends RefCounted

static func apply_to(sprite: Sprite2D, sources: Array[Building], profile: int) -> void:
	var lighting := sprite.get_node_or_null("DistrictLighting") as LightBinding
	if lighting == null:
		lighting = LightBinding.new()
		lighting.name = "DistrictLighting"
		lighting.sources = sources
		lighting.window_mask = sources[0].data.population_capacity > 0
		sprite.add_child(lighting)
		for building in sources:
			building.facade_appearance_changed.connect(lighting.refresh)
	lighting.profile = profile
	lighting.refresh()

class LightBinding extends Node:
	const FACADES := preload("res://shaders/district_facade.gdshader")
	const TONES: Array[Vector3] = [
		Vector3(1.0, 1.0, 1.0), Vector3(1.075, 1.015, 0.93), Vector3(0.92, 0.99, 1.065),
		Vector3(0.94, 1.015, 0.98), Vector3(0.91, 0.965, 1.04), Vector3(0.97, 1.025, 1.055),
	]
	const LAMPS: Array[Vector3] = [
		Vector3(1.0, 0.88, 0.69), Vector3(1.0, 0.76, 0.46), Vector3(0.78, 0.89, 1.0),
		Vector3(1.0, 0.81, 0.55), Vector3(0.67, 0.83, 0.94), Vector3(0.84, 0.91, 1.0),
	]
	static var _materials: Dictionary[int, ShaderMaterial] = {}

	var sources: Array[Building]
	var profile: int
	var window_mask := false
	var _applied_key := -1

	func refresh() -> void:
		var active := 0.0
		var repairs := 0
		for building in sources:
			if is_instance_valid(building):
				active += building.get_facade_light()
				repairs = maxi(repairs, building.facade_repairs)
		var level := roundi(4.0 * active / sources.size())
		var key := (profile * 10 + int(window_mask) * 5 + level) * 4 + repairs
		if key != _applied_key:
			_applied_key = key
			var sprite := get_parent() as Sprite2D
			sprite.material = _get_material(key, level, repairs)

	func _get_material(key: int, level: int, repairs: int) -> ShaderMaterial:
		if not _materials.has(key):
			var material := ShaderMaterial.new()
			material.shader = FACADES
			material.set_shader_parameter("concrete_tone", TONES[profile])
			material.set_shader_parameter("lamp_tone", LAMPS[profile])
			material.set_shader_parameter("light_level", level / 4.0)
			material.set_shader_parameter("window_mask_strength", 1.0 if window_mask else 0.36)
			material.set_shader_parameter("repair_passes", float(repairs))
			_materials[key] = material
		return _materials[key]
