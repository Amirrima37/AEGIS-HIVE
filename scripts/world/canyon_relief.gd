extends Node2D

const Terrain := preload("res://scripts/world/terrain_generator.gd")
const Biomes := preload("res://scripts/world/biomes.gd")
const Address := preload("res://scripts/world/sector_addressing_service.gd")
const CliffShader := preload("res://shaders/canyon_cliff.gdshader")
const FRONT_EDGES := [Vector2i.RIGHT, Vector2i.DOWN]
const NEIGHBORS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const TERRAIN_SPRITES := "res://assets/sprites/terrain/"

var _shelves: Dictionary[int, TileMapLayer] = {}
var _cliffs: Dictionary[int, MeshInstance2D] = {}
var _debris: Dictionary[int, Node2D] = {}
var _wet_bed := false

func build(heights: Dictionary, surface: TileMapLayer, floor_materials: Dictionary, seed_value: int, ore_richness: float, biome: StringName = Biomes.CANYON) -> void:
	_wet_bed = Biomes.is_wet(biome)
	var ore_noise: Dictionary[int, FastNoiseLite] = {}
	for elevation in range(Terrain.CANYON_BOTTOM, 0):
		var shelf := TileMapLayer.new()
		shelf.name = "NaturalFloor_%d" % elevation
		shelf.tile_set = surface.tile_set
		shelf.material = floor_materials[elevation]
		shelf.position = Terrain.elevation_offset(elevation)
		shelf.z_index = elevation * 10 - 2
		add_child(shelf)
		_shelves[elevation] = shelf
		ore_noise[elevation] = Terrain.get_ore_noise(elevation, seed_value)

	var cliff_material := ShaderMaterial.new()
	cliff_material.shader = CliffShader
	cliff_material.set_shader_parameter("stratum_offset", float(posmod(seed_value, 769)))
	var profile: Array = Biomes.PROFILES[biome]
	var ground: Color = profile[2]
	var tint := Vector3.ONE if biome == Biomes.CANYON else Vector3(ground.r, ground.g, ground.b) + Vector3(0.52, 0.52, 0.52)
	cliff_material.set_shader_parameter("rock_tint", tint)
	for cell: Vector2i in heights:
		var elevation: int = heights[cell]
		if _shelves.has(elevation):
			var source := Terrain.SOURCE_WATER if Terrain.is_water(elevation, biome) else Terrain.get_terrain_source(cell, Terrain.SOURCE_SURFACE, ore_noise[elevation], ore_richness)
			_shelves[elevation].set_cell(cell, source, Vector2i.ZERO)
	for elevation in range(Terrain.CANYON_BOTTOM, 1):
		_build_cliffs(heights, surface, elevation, cliff_material)
	_build_debris(heights, surface, seed_value, biome)

func _build_debris(heights: Dictionary, surface: TileMapLayer, seed_value: int, biome: StringName) -> void:
	var profile: Array = Biomes.PROFILES[biome]
	var fans := _load_optional_sprite(profile[4])
	var talus := _load_optional_sprite(profile[5])
	if fans == null and talus == null:
		return
	var scatter_noise := Terrain.get_noise_for_layer(57, seed_value)
	for elevation in range(Terrain.CANYON_BOTTOM, 1):
		var group := Node2D.new()
		group.name = "CanyonDecor_%d" % elevation
		group.position = Terrain.elevation_offset(elevation)
		group.z_index = elevation * 10
		add_child(group)
		_debris[elevation] = group
	for cell: Vector2i in heights:
		var elevation: int = heights[cell]
		if abs(cell.x) + abs(cell.y) <= 18:
			continue
		var floor_map: TileMapLayer = surface if elevation == 0 else _shelves[elevation]
		if floor_map.get_cell_source_id(cell) != Terrain.SOURCE_SURFACE:
			continue
		var beside_wall := false
		var above_water := false
		for offset: Vector2i in NEIGHBORS:
			var neighbor_z: int = heights.get(cell + offset, elevation)
			if neighbor_z > elevation:
				beside_wall = true
			if Terrain.is_water(neighbor_z, biome):
				above_water = true
		if biome == &"tidal" and (elevation != -1 or not above_water):
			continue
		if not beside_wall and biome != &"rain" and biome != &"dust" and biome != &"tidal":
			continue
		var detail := Address.hash_cell(elevation, cell.x, cell.y, 0x7DA1, seed_value)
		var patch := scatter_noise.get_noise_2d(float(cell.x), float(cell.y))
		var fan_frequency := 4 if biome == Biomes.CANYON else 7
		var threshold := 0.13 if biome == Biomes.CANYON else -0.11
		var texture := fans if patch > threshold and detail % fan_frequency == 0 else talus if detail % 5 == 0 else null
		if texture == null:
			continue
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.offset = Vector2(0, -32) if biome == Biomes.CANYON else Vector2.ZERO
		sprite.position = surface.map_to_local(cell) + Vector2(float(detail % 13) - 6, float(detail % 9) - 4)
		if biome == &"thermal":
			sprite.position.y -= Terrain.LEVEL_RISE * 0.6
		sprite.scale = Vector2.ONE * (0.73 + float(detail % 24) * 0.01)
		_debris[elevation].add_child(sprite)

func _load_optional_sprite(stem: String) -> Texture2D:
	if stem.is_empty():
		return null
	var path := TERRAIN_SPRITES.path_join(stem + ".png")
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

func _build_cliffs(heights: Dictionary, surface: TileMapLayer, elevation: int, cliff_material: ShaderMaterial) -> void:
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var strata := PackedVector2Array()
	var indices := PackedInt32Array()
	var origin := surface.map_to_local(Vector2i.ZERO)
	var rise := Terrain.elevation_offset(elevation)
	for cell: Vector2i in heights:
		if int(heights[cell]) != elevation:
			continue
		for offset: Vector2i in FRONT_EDGES:
			var neighbor_z := int(heights.get(cell + offset, Terrain.OUTSIDE_CANYON))
			if neighbor_z == Terrain.OUTSIDE_CANYON:
				neighbor_z = elevation - 1
			if neighbor_z >= elevation:
				continue
			var center := (surface.map_to_local(cell) + surface.map_to_local(cell + offset)) * 0.5
			var across_cell := Vector2i.DOWN if offset == Vector2i.RIGHT else Vector2i.RIGHT
			var across := surface.map_to_local(across_cell) - origin
			var a := center - across * 0.5 + rise
			var b := center + across * 0.5 + rise
			var drop := Terrain.elevation_offset(neighbor_z) - rise
			var light := 0.80 if offset == Vector2i.RIGHT else 1.0
			var start := vertices.size()
			vertices.append_array([a, b, b + drop, a + drop])
			colors.append_array([Color(light, light, light), Color(light, light, light),
				Color(light * 0.61, light * 0.65, light * 0.68), Color(light * 0.61, light * 0.65, light * 0.68)])
			strata.append_array([Vector2(a.x, rise.y), Vector2(b.x, rise.y),
				Vector2(b.x, rise.y + drop.y), Vector2(a.x, rise.y + drop.y)])
			indices.append_array([start, start + 1, start + 2, start, start + 2, start + 3])
	if vertices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = strata
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	var cliff := MeshInstance2D.new()
	cliff.name = "Escarpment_%d" % elevation
	cliff.mesh = mesh
	cliff.material = cliff_material
	cliff.z_index = elevation * 10 - 1
	add_child(cliff)
	_cliffs[elevation] = cliff

func set_active_elevation(active_z: int) -> void:
	for elevation: int in _shelves:
		var water := _wet_bed and elevation == Terrain.CANYON_BOTTOM
		_shelves[elevation].visible = (elevation < active_z or (water and elevation == active_z)) and active_z - elevation <= 4
	for elevation: int in _cliffs:
		_cliffs[elevation].visible = elevation <= active_z and active_z - elevation <= 4
	for elevation: int in _debris:
		_debris[elevation].visible = elevation <= active_z and active_z - elevation <= 4
