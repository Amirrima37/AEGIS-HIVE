class_name FloorDecorBatcher
extends RefCounted

## FloorDecorBatcher
## Shared MultiMeshInstance2D batch renderer for Stratum 0 (FloorDecor).
## Consolidates courtyards, alcoves, deck cutout turbines, and slab edge brackets
## into at most 2 GPU draw calls per Z-layer with deterministic dirty flushing.

const STATIC_ATLAS_PATH := "res://assets/sprites/decor/megastructure_decor_atlas.png"
const TURBINE_STRIP_PATH := "res://assets/sprites/decor/turbine_pit_anim_strip.png"
const STATIC_SHADER_PATH := "res://shaders/floor_decor_multimesh.gdshader"
const TURBINE_SHADER_PATH := "res://shaders/floor_decor_turbine.gdshader"

var _static_entries: Dictionary = {} # int (z) -> Dictionary[String, Dictionary]
var _turbine_entries: Dictionary = {} # int (z) -> Dictionary[String, Dictionary]
var _static_nodes: Dictionary = {} # int (z) -> MultiMeshInstance2D
var _turbine_nodes: Dictionary = {} # int (z) -> MultiMeshInstance2D
var _dirty_static: Dictionary = {} # int (z) -> bool
var _dirty_turbine: Dictionary = {} # int (z) -> bool

var _quad_mesh: ArrayMesh = null
var _static_tex: Texture2D = null
var _turbine_tex: Texture2D = null
var _static_mat: ShaderMaterial = null
var _turbine_mat: ShaderMaterial = null

func _init() -> void:
	_quad_mesh = _build_unit_quad_mesh(Vector2(128.0, 128.0))
	if ResourceLoader.exists(STATIC_ATLAS_PATH):
		_static_tex = load(STATIC_ATLAS_PATH) as Texture2D
	if ResourceLoader.exists(TURBINE_STRIP_PATH):
		_turbine_tex = load(TURBINE_STRIP_PATH) as Texture2D
	if ResourceLoader.exists(STATIC_SHADER_PATH):
		var sh := load(STATIC_SHADER_PATH) as Shader
		if sh:
			_static_mat = ShaderMaterial.new()
			_static_mat.shader = sh
	if ResourceLoader.exists(TURBINE_SHADER_PATH):
		var sh := load(TURBINE_SHADER_PATH) as Shader
		if sh:
			_turbine_mat = ShaderMaterial.new()
			_turbine_mat.shader = sh

static func _build_unit_quad_mesh(size: Vector2) -> ArrayMesh:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var verts := PackedVector2Array([
		Vector2(-hx, -hy),
		Vector2(hx, -hy),
		Vector2(hx, hy),
		Vector2(-hx, hy),
	])
	var uvs := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(1.0, 0.0),
		Vector2(1.0, 1.0),
		Vector2(0.0, 1.0),
	])
	var indices := PackedInt32Array([0, 1, 2, 0, 2, 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func set_static_item(z: int, key: String, pos: Vector2, qx: float, qy: float, wear: float = 1.0) -> void:
	if not _static_entries.has(z):
		_static_entries[z] = {}
	var map: Dictionary = _static_entries[z]
	var custom := Color(qx, qy, 0.5, wear)
	var prev = map.get(key, null)
	if prev != null and prev["pos"] == pos and prev["custom"] == custom:
		return
	map[key] = {"pos": pos, "custom": custom}
	_dirty_static[z] = true

func remove_static_item(z: int, key: String) -> void:
	if _static_entries.has(z) and _static_entries[z].has(key):
		_static_entries[z].erase(key)
		_dirty_static[z] = true

func has_static_item(z: int, key: String) -> bool:
	return _static_entries.has(z) and _static_entries[z].has(key)

func get_static_keys(z: int) -> Array:
	if not _static_entries.has(z):
		return []
	return _static_entries[z].keys()

func set_turbine_item(z: int, key: String, pos: Vector2, speed: float, phase: float, wear: float = 1.0) -> void:
	if not _turbine_entries.has(z):
		_turbine_entries[z] = {}
	var map: Dictionary = _turbine_entries[z]
	var custom := Color(speed, phase, wear, 1.0)
	var prev = map.get(key, null)
	if prev != null and prev["pos"] == pos and prev["custom"] == custom:
		return
	map[key] = {"pos": pos, "custom": custom}
	_dirty_turbine[z] = true

func remove_turbine_item(z: int, key: String) -> void:
	if _turbine_entries.has(z) and _turbine_entries[z].has(key):
		_turbine_entries[z].erase(key)
		_dirty_turbine[z] = true

func has_turbine_item(z: int, key: String) -> bool:
	return _turbine_entries.has(z) and _turbine_entries[z].has(key)

func get_turbine_keys(z: int) -> Array:
	if not _turbine_entries.has(z):
		return []
	return _turbine_entries[z].keys()

func flush_layer(z: int, lm: LayerManager) -> void:
	if not lm:
		return
	var layer = lm.get_layer_data(z) if lm.has_method("get_layer_data") else null
	if not layer or not is_instance_valid(layer.tile_map_layer):
		return
	var floor_decor: Node2D = layer.tile_map_layer.get_node_or_null("FloorDecor")
	if not floor_decor:
		return

	if _dirty_static.get(z, false):
		_dirty_static[z] = false
		_rebuild_multimesh(
			z, floor_decor, _static_nodes, "FloorDecorStaticMultiMesh",
			_static_entries.get(z, {}), _static_tex, _static_mat
		)
	if _dirty_turbine.get(z, false):
		_dirty_turbine[z] = false
		_rebuild_multimesh(
			z, floor_decor, _turbine_nodes, "FloorDecorTurbineMultiMesh",
			_turbine_entries.get(z, {}), _turbine_tex, _turbine_mat
		)

func _rebuild_multimesh(
	z: int,
	parent_node: Node2D,
	node_registry: Dictionary,
	node_name: String,
	entries: Dictionary,
	tex: Texture2D,
	mat: ShaderMaterial
) -> void:
	var mmi: MultiMeshInstance2D = node_registry.get(z, null)
	if entries.is_empty():
		if is_instance_valid(mmi):
			if mmi.get_parent():
				mmi.get_parent().remove_child(mmi)
			mmi.free()
		node_registry.erase(z)
		return

	if not is_instance_valid(mmi):
		mmi = MultiMeshInstance2D.new()
		mmi.name = node_name
		mmi.texture = tex
		if mat:
			mmi.material = mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_2D
		mm.use_custom_data = true
		mm.mesh = _quad_mesh
		mmi.multimesh = mm
		parent_node.add_child(mmi)
		node_registry[z] = mmi

	var multimesh := mmi.multimesh
	var count := entries.size()
	multimesh.instance_count = count
	var idx := 0
	for item in entries.values():
		multimesh.set_instance_transform_2d(idx, Transform2D(0.0, item["pos"]))
		multimesh.set_instance_custom_data(idx, item["custom"])
		idx += 1

func forget_layer(z: int) -> void:
	_static_entries.erase(z)
	_turbine_entries.erase(z)
	_static_nodes.erase(z)
	_turbine_nodes.erase(z)
	_dirty_static.erase(z)
	_dirty_turbine.erase(z)

func clear_all() -> void:
	for registry in [_static_nodes, _turbine_nodes]:
		for node in registry.values():
			if is_instance_valid(node):
				if node.get_parent():
					node.get_parent().remove_child(node)
				node.free()
		registry.clear()
	_static_entries.clear()
	_turbine_entries.clear()
	_dirty_static.clear()
	_dirty_turbine.clear()
