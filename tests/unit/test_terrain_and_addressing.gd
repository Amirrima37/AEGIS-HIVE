extends GutTest

const TerrainGenerator = preload("res://scripts/world/terrain_generator.gd")
const SectorAddressingService = preload("res://scripts/world/sector_addressing_service.gd")

func after_each() -> void:
	TerrainGenerator.clear_cache()

func test_t6_1_world_seed_determinism() -> void:
	var cells_1 := TerrainGenerator.generate_layer_cells(0, 64, 1337)
	var cells_2 := TerrainGenerator.generate_layer_cells(0, 64, 1337)

	assert_eq(cells_1.size(), cells_2.size(), "T6.1: Repeated generation must have identical cell count")
	for k in cells_1.keys():
		assert_true(cells_2.has(k), "T6.1: Second generation missing cell %s" % str(k))
		assert_eq(cells_1[k], cells_2[k], "T6.1: Cell source mismatch at %s" % str(k))

	var cells_diff := TerrainGenerator.generate_layer_cells(0, 64, 98765)
	var matches := 0
	for k in cells_1.keys():
		if cells_diff.has(k) and cells_1[k] == cells_diff[k]:
			matches += 1
	assert_lt(float(matches) / float(cells_1.size()), 0.98, "T6.1: Different seed must generate distinct morphology")

func test_t6_2_z_layers_generation() -> void:
	var surface_cells := TerrainGenerator.generate_layer_cells(0, 64, 1337)
	var platform_cells := TerrainGenerator.generate_layer_cells(1, 64, 1337)
	var underground_cells := TerrainGenerator.generate_layer_cells(-1, 64, 1337)

	assert_gt(surface_cells.size(), 0)
	assert_gt(platform_cells.size(), 0)
	assert_gt(underground_cells.size(), 0)
	assert_true(surface_cells.values().has(TerrainGenerator.SOURCE_SURFACE), "T6.2: Surface must use SOURCE_SURFACE")
	assert_true(platform_cells.values().has(TerrainGenerator.SOURCE_STRUCTURE), "T6.2: Upper platforms must use SOURCE_STRUCTURE")
	assert_true(underground_cells.values().has(TerrainGenerator.SOURCE_UNDERGROUND), "T6.2: Geofront must use SOURCE_UNDERGROUND")

func test_t6_3_ore_veins_spawn() -> void:
	TerrainGenerator.generate_layer_cells(0, 64, 1337)
	var ore_tiles := TerrainGenerator.get_ore_tiles_on_layer(0)
	assert_gt(ore_tiles.size(), 0, "T6.3: Ore deposits must be generated on layer 0")

	var has_iron := false
	var has_crystal := false
	for pos in ore_tiles:
		var ore_type := TerrainGenerator.get_ore_at(0, pos)
		if ore_type == &"iron_ore":
			has_iron = true
		elif ore_type == &"energy_crystal":
			has_crystal = true
		assert_true(TerrainGenerator.has_ore_at(0, pos), "T6.3: has_ore_at must return true for ore tile")

	assert_true(has_iron, "T6.3: iron_ore veins must be present")
	assert_true(has_crystal, "T6.3: energy_crystal veins must be present")

func test_ore_cache_after_regeneration() -> void:
	TerrainGenerator.generate_layer_cells(0, 64, 1337)
	var cells := TerrainGenerator.generate_layer_cells(0, 64, 98765)
	var expected := {}
	for pos in cells:
		match cells[pos]:
			TerrainGenerator.SOURCE_ORE_IRON: expected[pos] = &"iron_ore"
			TerrainGenerator.SOURCE_ORE_CRYSTAL: expected[pos] = &"energy_crystal"
	assert_eq(TerrainGenerator.get_ore_tiles_on_layer(0).size(), expected.size())
	for pos in expected:
		assert_eq(TerrainGenerator.get_ore_at(0, pos), expected[pos])

func test_t6_4_sector_addressing_service() -> void:
	var p1 := Vector3i(10, 10, 0)
	var name_1 := SectorAddressingService.get_sector_name(p1, 1337)
	var name_2 := SectorAddressingService.get_sector_name(p1, 1337)
	assert_eq(name_1, name_2, "T6.4: Sector name must be deterministic")
	assert_gt(name_1.length(), 3, "T6.4: Sector name must not be empty")

	var h_ab := SectorAddressingService.hash_edge(0, Vector2i(4, 5), Vector2i(8, 9), 1337)
	var h_ba := SectorAddressingService.hash_edge(0, Vector2i(8, 9), Vector2i(4, 5), 1337)
	assert_eq(h_ab, h_ba, "T6.4: hash_edge must be symmetric")
