class_name TerrainGenerator
extends RefCounted

const Biomes := preload("res://scripts/world/biomes.gd")
const SOURCE_WATER := 5

## TerrainGenerator
## Deterministic procedural terrain and resource vein generation using FastNoiseLite and world_seed.
## Discrete natural canyon elevations and construction floors share one (x, y, z) grid.

const SOURCE_SURFACE: int = 0
const SOURCE_STRUCTURE: int = 1
const SOURCE_UNDERGROUND: int = 2
const SOURCE_ORE_IRON: int = 3
const SOURCE_ORE_CRYSTAL: int = 4
const CANYON_BOTTOM := -2
const LEVEL_RISE := 88.0
const OUTSIDE_CANYON := 1

# Last complete deposit map for each generated layer.
static var _ore_map: Dictionary = {}

static func get_noise_for_layer(z: int, world_seed: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = (world_seed ^ (z * 0x85EBCA6B)) & 0x7FFFFFFF
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.05
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	return noise

static func get_ore_noise(z: int, world_seed: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = (world_seed ^ (z * 0x165667B1 + 9999)) & 0x7FFFFFFF
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.12
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 2
	return noise

static func generate_layer_cells(
	z: int, initial_grid_size: int, world_seed: int, canyon_density := 1.0, ore_richness := 1.0,
	canyon_heights: Dictionary = {}, biome: StringName = Biomes.CANYON
) -> Dictionary:
	var cells: Dictionary = {}
	var deposits: Dictionary = {}
	var half := initial_grid_size / 2
	var base_source := SOURCE_SURFACE
	if z > 0:
		base_source = SOURCE_STRUCTURE
		half = maxi(4, initial_grid_size / 3)
	elif z < 0:
		base_source = SOURCE_UNDERGROUND
		half = maxi(5, initial_grid_size / 3)
		
	var noise := get_noise_for_layer(z, world_seed)
	var canyon_noise := get_noise_for_layer(41, world_seed) if z == 0 else null
	var ore_noise := get_ore_noise(z, world_seed)
	var canyon_offset := (canyon_density - 1.0) * 0.45
	
	for x in range(-half, half):
		for y in range(-half, half):
			var pos := Vector2i(x, y)
			var max_dist := float(half) * 1.4
			var m_dist := float(abs(x) + abs(y))
			if m_dist > max_dist:
				continue
				
			var has_cell := false
			if z == 0:
				# Surface: Central starting plateau for colonial foundation (-12..12, m_dist <= 18)
				if abs(x) <= 12 and abs(y) <= 12 and m_dist <= 18.0:
					has_cell = true
				else:
					var nv := noise.get_noise_2d(float(x), float(y))
					var bend := canyon_noise.get_noise_2d(float(y) * 0.67, 25.0)
					has_cell = Biomes.has_plateau(biome, pos, nv, bend, canyon_density)
			elif z > 0:
				# Platforms: Central hub supported by pillars (-6..6)
				if abs(x) <= 6 and abs(y) <= 6:
					has_cell = true
				else:
					var nv := noise.get_noise_2d(float(x) * 1.6, float(y) * 1.6)
					has_cell = nv > 0.08 + canyon_offset and m_dist <= float(half) * 1.15
			else:
				# Underground: Central excavated hall (-8..8)
				if abs(x) <= 8 and abs(y) <= 8:
					has_cell = true
				else:
					var nv := noise.get_noise_2d(float(x) * 1.2, float(y) * 1.2)
					has_cell = (nv > -0.25 + canyon_offset and nv < 0.40 - canyon_offset * 0.4) or (abs(x) <= 10 and abs(y) <= 10)
				has_cell = has_cell and z <= int(canyon_heights.get(pos, 0))
					
			if not has_cell:
				continue
				
			cells[pos] = base_source
	if z < 0:
		for pos: Vector2i in canyon_heights:
			if int(canyon_heights[pos]) == z:
				if is_water(z, biome):
					cells.erase(pos)
				else:
					cells[pos] = SOURCE_SURFACE
	for pos: Vector2i in cells:
		var source := get_terrain_source(pos, cells[pos], ore_noise, ore_richness)
		cells[pos] = source
		match source:
			SOURCE_ORE_IRON: deposits[pos] = &"iron_ore"
			SOURCE_ORE_CRYSTAL: deposits[pos] = &"energy_crystal"
	_ore_map[z] = deposits
	return cells

static func is_water(z: int, biome: StringName) -> bool:
	return z == CANYON_BOTTOM and Biomes.is_wet(biome)

static func get_terrain_source(cell: Vector2i, ground: int, ore_noise: FastNoiseLite, ore_richness: float) -> int:
	if abs(cell.x) <= 3 and abs(cell.y) <= 3:
		return ground
	var ore_threshold := 0.35 / ore_richness
	var amount := ore_noise.get_noise_2d(float(cell.x), float(cell.y))
	if amount > ore_threshold:
		return SOURCE_ORE_CRYSTAL
	if amount < -ore_threshold:
		return SOURCE_ORE_IRON
	return ground

static func build_canyon_heights(surface_cells: Dictionary, initial_grid_size: int) -> Dictionary:
	var heights := {}
	var half := initial_grid_size / 2
	for x in range(-half, half):
		for y in range(-half, half):
			var cell := Vector2i(x, y)
			if abs(x) + abs(y) > float(half) * 1.4:
				continue
			if surface_cells.has(cell):
				heights[cell] = 0
				continue
			var is_shelf := false
			for offset in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
				if surface_cells.has(cell + offset):
					is_shelf = true
					break
			heights[cell] = -1 if is_shelf else CANYON_BOTTOM
	return heights

static func elevation_offset(z: int) -> Vector2:
	return Vector2(0, -float(z) * LEVEL_RISE)

static func apply_to_tilemap(
	tml: TileMapLayer, z: int, initial_grid_size: int, world_seed: int,
	canyon_density := 1.0, ore_richness := 1.0, canyon_heights: Dictionary = {}, biome: StringName = Biomes.CANYON
) -> void:
	tml.clear()
	var cells := generate_layer_cells(z, initial_grid_size, world_seed, canyon_density, ore_richness, canyon_heights, biome)
	for pos in cells.keys():
		var sid: int = cells[pos]
		tml.set_cell(pos, sid, Vector2i(0, 0))

static func get_ore_at(z: int, pos: Vector2i) -> StringName:
	return _ore_map.get(z, {}).get(pos, &"")

static func has_ore_at(z: int, pos: Vector2i) -> bool:
	return _ore_map.get(z, {}).has(pos)

static func get_ore_tiles_on_layer(z: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	result.assign(_ore_map.get(z, {}).keys())
	return result

static func clear_cache() -> void:
	_ore_map.clear()
