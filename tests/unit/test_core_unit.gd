extends GutTest

func before_each() -> void:
	GameState.reset_for_new_game()

func after_each() -> void:
	GameState.reset_for_new_game()

func test_t1_1_and_t1_2_resource_manager_afford_and_spend() -> void:
	ResourceManager.set_resource("ore", 50)
	assert_true(ResourceManager.can_afford({"ore": 10}), "T1.1: can_afford failed for valid amount")
	assert_true(ResourceManager.spend({"ore": 10}), "T1.1: spend failed")
	assert_eq(ResourceManager.get_resource("ore"), 40, "T1.1: balance did not deduct properly")

	assert_false(ResourceManager.spend({"ore": 999}), "T1.2: spend should fail when insufficient")
	assert_eq(ResourceManager.get_resource("ore"), 40, "T1.2: balance changed on failed spend")

func test_t2_12_unlimited_resource_bypass() -> void:
	assert_false(GameState.is_unlimited_mode(), "T2.12: default mode must be STANDARD")
	ResourceManager.set_resource("ore", 0)
	ResourceManager.set_resource("materials", 0)
	assert_false(ResourceManager.can_afford({"ore": 10, "materials": 5}), "T2.12: cannot afford at 0 in STANDARD")

	GameState.set_game_mode(GameState.GameMode.UNLIMITED)
	assert_true(GameState.is_unlimited_mode(), "T2.12: must enter UNLIMITED")
	assert_true(ResourceManager.can_afford({"ore": 1000, "materials": 500}))
	assert_true(ResourceManager.spend({"ore": 1000, "materials": 500}))

	GameState.set_game_mode(GameState.GameMode.STANDARD)
	assert_false(GameState.is_unlimited_mode(), "T2.12: must return to STANDARD")

func test_t1_3_and_t4_12_occupancy_grid_and_dirty_chunks() -> void:
	var occ := OccupancyGrid.new()
	occ.pop_dirty_chunks()
	var rev0 := occ.grid_revision
	var dummy := Building.new()

	occ.occupy(0, Vector2i(3, 3), Vector2i(2, 2), dummy)
	assert_false(occ.is_area_free(0, Vector2i(3, 3), Vector2i(2, 2)), "T1.3: area should be occupied")
	assert_true(occ.is_area_free(0, Vector2i(6, 6), Vector2i(1, 1)), "T1.3: free area reported occupied")
	occ.vacate(0, Vector2i(3, 3), Vector2i(2, 2))
	assert_true(occ.is_area_free(0, Vector2i(3, 3), Vector2i(2, 2)), "T1.3: area should be free after vacate")

	occ.pop_dirty_chunks()
	rev0 = occ.grid_revision
	occ.occupy(0, Vector2i(1, 1), Vector2i(1, 1), dummy)
	occ.occupy(0, Vector2i(2, 2), Vector2i(1, 1), dummy) # same chunk (0,0,0)
	occ.occupy(0, Vector2i(17, 1), Vector2i(1, 1), dummy) # chunk (1,0,0)
	assert_eq(occ.grid_revision, rev0 + 3, "T4.12b: grid_revision must increment on occupancy writes")
	var chunks := occ.pop_dirty_chunks()
	assert_eq(chunks.size(), 2, "T4.12c: Expected 2 deduplicated dirty chunks")
	assert_true(chunks.has(Vector3i(0, 0, 0)) and chunks.has(Vector3i(1, 0, 0)), "T4.12d: Chunk coordinates mismatch")
	assert_true(occ.pop_dirty_chunks().is_empty(), "T4.12e: pop_dirty_chunks must clear buffer after read")

	dummy.free()
	occ.free()

func test_t4_12a_rectangular_building_iso_offset_formula() -> void:
	var synth_data := BuildingData.new()
	synth_data.id = &"test_rect_2x1"
	synth_data.tile_size = Vector2i(2, 1)
	synth_data.base_offset_y = 0.0
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	synth_data.sprite = ImageTexture.create_from_image(img)

	var tml := TileMapLayer.new()
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(128, 64)
	tml.tile_set = ts

	var b := Building.new()
	tml.add_child(b)
	b.init(synth_data, Vector2i(0, 0), 0, tml)
	var expected_offset_y := ((2.0 + 1.0) * 16.0 + 3.0) - 64.0
	assert_almost_eq(b.sprite_node.offset.y, expected_offset_y, 0.01, "T4.12a: Rectangular 2x1 Y offset mismatch")
	tml.free()

func test_t2_11_and_t5_12_all_23_buildings_metadata_and_grid_alignment() -> void:
	var valid_groups: Array[StringName] = [&"", &"hab", &"ind", &"conduit", &"wall", &"megaproject"]
	var tml := TileMapLayer.new()
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(128, 64)
	tml.tile_set = ts

	var count := 0
	for file in ResourceLoader.list_directory("res://data/buildings/"):
		if not file.ends_with(".tres"):
			continue
		count += 1
		var b_data := load("res://data/buildings/" + file) as BuildingData
		assert_not_null(b_data, "Failed to load %s" % file)
		assert_true(valid_groups.has(b_data.visual_cluster_group), "Invalid visual_cluster_group on %s" % file)
		assert_not_null(b_data.sprite, "Sprite missing for %s" % file)
		var tex := b_data.sprite
		assert_eq(tex.get_width(), b_data.tile_size.x * 128, "Sprite width mismatch for %s" % file)

		var dummy := Building.new()
		dummy.init(b_data, Vector2i.ZERO, 0, tml)
		var sprite := dummy.sprite_node
		var bounds := sprite.get_rect()
		var rendered_base := sprite.transform * Vector2(bounds.get_center().x, bounds.end.y)
		var expected_base_y := (b_data.tile_size.x + b_data.tile_size.y) * 16.0 + 3.0 + b_data.base_offset_y
		assert_almost_eq(rendered_base.y - sprite.position.y, expected_base_y, 0.01, "Sprite base mismatch for %s" % file)
		assert_almost_eq(bounds.size.x * sprite.scale.x, float(tex.get_width()), 0.01, "Rendered sprite width mismatch for %s" % file)
		dummy.free()

		if b_data.id in [&"planetary_shield", &"deep_drill", &"positron_accelerator"]:
			assert_eq(b_data.visual_cluster_group, &"megaproject", "Megaproject cluster group mismatch on %s" % file)
			assert_ne(b_data.anchor_sockets_id, &"", "Megaproject anchor_sockets_id missing on %s" % file)

	tml.free()
	assert_eq(count, 23, "Expected exactly 23 BuildingData .tres files")
