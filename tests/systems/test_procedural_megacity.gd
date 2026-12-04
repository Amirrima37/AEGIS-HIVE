extends "res://tests/colony_fixture.gd"

const ProceduralVisualDirector = preload("res://scripts/world/procedural_visual_director.gd")

var pvd: ProceduralVisualDirector

func _ensure_pvd() -> void:
	pvd = main_node.find_child("ProceduralVisualDirector", true, false) as ProceduralVisualDirector
	if pvd == null:
		pvd = ProceduralVisualDirector.new()
		main_node.add_child(pvd)
	pvd.layer_manager = layer_mgr
	pvd.building_manager = building_mgr
	pvd.occupancy_grid = building_mgr.occupancy

func before_each() -> void:
	await super.before_each()
	ResourceManager.set_resource("energy", 10000)
	ResourceManager.set_resource("ore", 10000)
	ResourceManager.set_resource("materials", 10000)
	_ensure_pvd()

func test_district_lights_follow_power_and_damage_without_rebuilding() -> void:
	var data := load("res://data/buildings/habitation_block.tres") as BuildingData
	var hab := building_mgr.place_building(data, Vector2i(6, 6), 0)
	assert_not_null(hab)
	pvd.recalculate_layer(0)
	hab.connected_to_power = true
	var material := hab.sprite_node.material as ShaderMaterial
	assert_not_null(material)
	assert_almost_eq(float(material.get_shader_parameter("light_level")), 1.0, 0.001)
	hab.connected_to_power = false
	assert_almost_eq(float(hab.sprite_node.material.get_shader_parameter("light_level")), 0.0, 0.001)
	hab.connected_to_power = true
	hab.is_brownout_offline = true
	assert_almost_eq(float(hab.sprite_node.material.get_shader_parameter("light_level")), 0.0, 0.001)
	hab.is_brownout_offline = false
	hab.take_damage(75)
	assert_almost_eq(float(hab.sprite_node.material.get_shader_parameter("light_level")), 0.5, 0.001)
	hab.current_hp = hab.get_max_hp()
	hab.update_operational_state()
	assert_same(hab.sprite_node.material, material)
	EventBus.building_repaired.emit(hab, 75)
	assert_almost_eq(float(hab.sprite_node.material.get_shader_parameter("repair_passes")), 1.0, 0.001)
	EventBus.building_repaired.emit(hab, 5)
	assert_eq(hab.facade_repairs, 1, "Routine maintenance should not add another repair plate")

func test_macro_hab_tracks_partial_outage() -> void:
	var data := load("res://data/buildings/habitation_block.tres") as BuildingData
	var origin := Vector2i(6, 6)
	var members: Array[Building] = []
	for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
		members.append(building_mgr.place_building(data, origin + offset, 0))
	pvd.recalculate_layer(0)
	var tml := layer_mgr.get_layer_data(0).tile_map_layer
	var proxy := tml.get_node("Buildings/MacroHab2x2_6_6") as Sprite2D
	for hab in members:
		hab.connected_to_power = false
	assert_almost_eq(float(proxy.material.get_shader_parameter("light_level")), 0.0, 0.001)
	members[0].connected_to_power = true
	members[3].connected_to_power = true
	assert_almost_eq(float(proxy.material.get_shader_parameter("light_level")), 0.5, 0.001)

func test_platform_cutaway_reveals_cells_on_the_layer_below() -> void:
	GameState.set_game_mode(GameState.GameMode.UNLIMITED)
	var lower := layer_mgr.get_layer_data(0)
	var upper := layer_mgr.create_layer(1)
	var reveal := upper.tile_map_layer.get_node("LayerCutaway")
	assert_gt(reveal.get_face_count(), 0)
	for face in reveal._faces:
		var cell := upper.tile_map_layer.local_to_map(face["opening"])
		assert_eq(upper.tile_map_layer.get_cell_source_id(cell), -1)
		assert_gte(lower.tile_map_layer.get_cell_source_id(cell), 0)

func test_canyon_shelf_matches_discrete_building_level_after_unlock() -> void:
	var surface := layer_mgr.get_layer_data(0).tile_map_layer
	var shelf := layer_mgr.get_node("CanyonRelief/NaturalFloor_-1") as TileMapLayer
	var bed := layer_mgr.get_node("CanyonRelief/NaturalFloor_-2") as TileMapLayer
	assert_true(shelf.visible and bed.visible, "Natural relief is visible before unlocking the lower levels")
	assert_false(layer_mgr.layers.has(-1))
	assert_gt(shelf.get_used_cells().size(), 0)
	assert_gt(bed.get_used_cells().size(), 0)
	var cell := shelf.get_used_cells()[0]
	assert_eq(surface.get_cell_source_id(cell), -1)
	assert_gt(shelf.to_global(shelf.map_to_local(cell)).y, surface.to_global(surface.map_to_local(cell)).y)
	var opened := layer_mgr.create_layer(-1).tile_map_layer
	assert_eq(opened.to_global(opened.map_to_local(cell)), shelf.to_global(shelf.map_to_local(cell)))
	assert_gte(opened.get_cell_source_id(cell), 0)
	assert_eq(opened.get_cell_source_id(bed.get_used_cells()[0]), -1)
	layer_mgr.set_active_layer(-1)
	assert_false(shelf.visible)
	assert_true(bed.visible)
	layer_mgr.remove_layer(-1)
	assert_true(shelf.visible)
	assert_false(layer_mgr.layers.has(-1))

func test_district_markings_are_stable_across_chunk_boundary_and_clear_on_teardown() -> void:
	var data := load("res://data/buildings/habitation_block.tres") as BuildingData
	var tml := layer_mgr.get_layer_data(0).tile_map_layer
	var origin := Vector2i(-1, -6)
	for y in range(-10, -5):
		var left := Vector2i(-1, y)
		if tml.get_cell_source_id(left + Vector2i.LEFT) == 0 and tml.get_cell_source_id(left + Vector2i.RIGHT) == 0:
			origin = left
			break
	var hab := building_mgr.place_building(data, origin, 0)
	assert_not_null(hab)
	pvd.recalculate_layer(0)
	var decor := tml.get_node("FloorDecor")
	assert_not_null(decor.get_node_or_null("District_-1_-1"))
	assert_not_null(decor.get_node_or_null("District_0_-1"))
	var until := Time.get_ticks_msec() + 3000
	while pvd.has_pending_work() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	assert_false(pvd.has_pending_work())
	assert_not_null(decor.get_node_or_null("District_0_-1"))
	building_mgr.remove_building(hab)
	until = Time.get_ticks_msec() + 3000
	while pvd.has_pending_work() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	assert_null(decor.get_node_or_null("District_-1_-1"))
	assert_null(decor.get_node_or_null("District_0_-1"))

func test_district_landmark_is_stable_and_needs_a_group() -> void:
	var data := load("res://data/buildings/habitation_block.tres") as BuildingData
	var residents: Array[Building] = []
	for x in range(5, 8):
		residents.append(building_mgr.place_building(data, Vector2i(x, -6), 0))
	pvd.recalculate_layer(0)
	var landmarks := residents.filter(func(b: Building) -> bool: return b.get_meta("district_roof_landmark", false))
	assert_eq(landmarks.size(), 1)
	pvd.recalculate_layer(0)
	assert_eq(residents.filter(func(b: Building) -> bool: return b.get_meta("district_roof_landmark", false)), landmarks)
	building_mgr.remove_building(residents.pop_back())
	pvd.recalculate_layer(0)
	for b in residents:
		assert_false(b.get_meta("district_roof_landmark", false))

func test_t6_5_network_autotiling() -> void:
	var center := Vector2i(6, 0)
	var variants := {
		"": [Vector2i.LEFT, Vector2i.RIGHT],
		"_rot": [Vector2i.UP, Vector2i.DOWN],
		"_corner": [Vector2i.DOWN, Vector2i.LEFT],
		"_corner_rot": [Vector2i.RIGHT, Vector2i.DOWN],
		"_corner_rot2": [Vector2i.UP, Vector2i.RIGHT],
		"_corner_rot3": [Vector2i.LEFT, Vector2i.UP],
	}
	for id in ["power_cable", "conveyor", "defense_wall"]:
		var data := load("res://data/buildings/%s.tres" % id) as BuildingData
		var segment := building_mgr.place_building(data, center, 0, 1)
		assert_not_null(segment)
		for suffix: String in variants:
			var neighbors: Array[Building] = []
			for offset: Vector2i in variants[suffix]:
				var neighbor := building_mgr.place_building(data, center + offset, 0)
				assert_not_null(neighbor)
				neighbors.append(neighbor)
			pvd.recalculate_layer(0)
			assert_eq(segment.sprite_node.texture.resource_path.get_file(), id + suffix + ".png")
			assert_eq(segment.sprite_node.scale, Vector2(0.5, 0.5), "Load the HD art at the logical tile size")
			assert_eq(segment.sprite_node.get_rect().size.x * segment.sprite_node.scale.x, 128.0)
			segment._update_operational_visuals()
			assert_eq(segment.sprite_node.texture.resource_path.get_file(), id + suffix + ".png")
			for neighbor in neighbors:
				building_mgr.remove_building(neighbor)
		pvd.recalculate_layer(0)
		assert_eq(segment.sprite_node.texture.resource_path.get_file(), id + "_rot.png",
			"Removing the last connection restores the orientation selected before placement")
		building_mgr.remove_building(segment)

func test_t6_6_and_t6_7_habitation_clusters_and_2x2_proxy() -> void:
	var hab_data := load("res://data/buildings/habitation_block.tres") as BuildingData
	var initial_pop_cap := tick_mgr.get_total_population_capacity()

	var h00 := building_mgr.place_building(hab_data, Vector2i(6, 6), 0)
	var h10 := building_mgr.place_building(hab_data, Vector2i(7, 6), 0)
	var h01 := building_mgr.place_building(hab_data, Vector2i(6, 7), 0)
	var h11 := building_mgr.place_building(hab_data, Vector2i(7, 7), 0)
	assert_true(h00 != null and h10 != null and h01 != null and h11 != null)

	pvd.recalculate_layer(0)
	assert_true(h00.hide_base_sprite and h10.hide_base_sprite and h01.hide_base_sprite and h11.hide_base_sprite)

	var tml := layer_mgr.get_layer_data(0).tile_map_layer
	var b_container := tml.get_node_or_null("Buildings")
	var target_parent := b_container if b_container else tml
	var proxy_found := false
	for child in target_parent.get_children():
		if child.name.begins_with("MacroHab2x2"):
			proxy_found = true
			break
	assert_true(proxy_found, "T6.7: 2x2 Macro-Habitation proxy node must be instantiated")

	var dual_grid = pvd.cluster_courtyard_solver.get_hab_dual_grid(0)
	assert_not_null(dual_grid, "T6.6: HabDualGrid_0 TileMapDual must be created")
	assert_gt(dual_grid._display.get_child_count(), 0, "T6.6: TileMapDual DisplayLayer must be initialized")
	var dl: TileMapLayer = dual_grid._display.get_child(0)
	assert_gt(dl.get_used_cells().size(), 0, "T6.6: Dual-Grid display must emit habitation seam tiles")

	for h in [h00, h10, h01, h11]:
		assert_eq(h.data.population_capacity, 20)
		h.connected_to_power = true
	assert_gte(tick_mgr.get_total_population_capacity(), initial_pop_cap + 80)

	building_mgr.remove_building(h00)
	pvd.recalculate_layer(0)
	assert_false(h10.hide_base_sprite or h01.hide_base_sprite or h11.hide_base_sprite)

func test_t6_8_substations_and_overpasses() -> void:
	var cable_data := load("res://data/buildings/power_cable.tres") as BuildingData
	var conv_data := load("res://data/buildings/conveyor.tres") as BuildingData

	var c00 := building_mgr.place_building(cable_data, Vector2i(4, 4), 0)
	var c10 := building_mgr.place_building(cable_data, Vector2i(5, 4), 0)
	var c01 := building_mgr.place_building(cable_data, Vector2i(4, 5), 0)
	var c11 := building_mgr.place_building(cable_data, Vector2i(5, 5), 0)
	assert_true(c00 != null and c10 != null and c01 != null and c11 != null)

	pvd.recalculate_layer(0)
	assert_true(c00.hide_base_sprite)

	var conv := building_mgr.place_building(conv_data, Vector2i(6, 4), 0)
	assert_not_null(conv)
	pvd.recalculate_layer(0)
	assert_gt(pvd.network_morph_solver._active_overpasses.size(), 0)
	for ov in pvd.network_morph_solver._active_overpasses.values():
		assert_true(ov is Dictionary and is_instance_valid(ov.get("back")) and is_instance_valid(ov.get("front")),
			"T6.8: Overpass must split into back and front patches")
		assert_eq((ov["front"] as Node2D).z_index, 2, "T6.8: Overpass front patch renders at Stratum 2 (z_index=2)")

	# 2x2 Conveyor Sorting/Boiler Hub + Parallel Twin Conveyor Staff Walkways
	var hub_cells := [Vector2i(2, -2), Vector2i(3, -2), Vector2i(2, -1), Vector2i(3, -1)]
	var hub_convs: Array[Building] = []
	for p in hub_cells:
		var hc := building_mgr.place_building(conv_data, p, 0)
		assert_not_null(hc, "Should place hub conveyor at %s" % str(p))
		hub_convs.append(hc)
	var walk_cells := [Vector2i(5, -2), Vector2i(6, -2), Vector2i(6, -1), Vector2i(7, -1)]
	var walk_convs: Array[Building] = []
	for p in walk_cells:
		var wc := building_mgr.place_building(conv_data, p, 0)
		assert_not_null(wc, "Should place parallel lane conveyor at %s" % str(p))
		walk_convs.append(wc)
	pvd.recalculate_layer(0)
	assert_gt(pvd.network_morph_solver._active_boiler_hubs.size(), 0, "T6.8: 2x2 conveyors must promote to SortingBoilerHub2x2")
	for hc in hub_convs:
		assert_true(hc.hide_base_sprite, "T6.8: Underlying conveyor sprites must hide under SortingBoilerHub2x2")
	assert_gt(pvd.network_morph_solver._active_walkways.size(), 0, "T6.8: Twin parallel conveyors must spawn StaffWalkway")
	for b in hub_convs + walk_convs:
		building_mgr.remove_building(b)
	pvd.recalculate_layer(0)
	assert_eq(pvd.network_morph_solver._active_boiler_hubs.size(), 0, "Boiler hub must clean up on removal")
	assert_eq(pvd.network_morph_solver._active_walkways.size(), 0, "Walkway must clean up on removal")

	building_mgr.remove_building(c00)
	pvd.recalculate_layer(0)
	assert_false(c10.hide_base_sprite or c01.hide_base_sprite or c11.hide_base_sprite)
	assert_true(pvd.network_morph_solver._active_substations.is_empty())

func test_t6_9_and_t6_10_bounded_bfs_courtyards_and_alcoves() -> void:
	var wall_data := load("res://data/buildings/defense_wall.tres") as BuildingData
	var w_n := building_mgr.place_building(wall_data, Vector2i(2, 1), 0)
	var w_e := building_mgr.place_building(wall_data, Vector2i(3, 2), 0)
	var w_s := building_mgr.place_building(wall_data, Vector2i(2, 3), 0)
	var w_w := building_mgr.place_building(wall_data, Vector2i(1, 2), 0)
	assert_true(w_n != null and w_e != null and w_s != null and w_w != null)

	pvd.recalculate_layer(0)
	var solver = pvd.cluster_courtyard_solver
	assert_gt(solver.last_detected_courtyards.size(), 0)
	var found_1x1 := false
	for c in solver.last_detected_courtyards:
		if c.area == 1 and Vector2i(2, 2) in c.cells:
			found_1x1 = true
			break
	assert_true(found_1x1)

	building_mgr.remove_building(w_w)
	pvd.recalculate_layer(0)
	assert_true(Vector2i(2, 2) in solver.last_detected_alcoves)

	building_mgr.remove_building(w_n)
	building_mgr.remove_building(w_e)
	building_mgr.remove_building(w_s)
	pvd.recalculate_layer(0)
	assert_true(solver._active_courtyard_decor.is_empty())

func test_t6_9b_floor_decor_batching_and_alcove_turbine() -> void:
	var wall_data := load("res://data/buildings/habitation_block.tres") as BuildingData
	# Open "U"-pocket around (6, -3): enclosed on N=(6,-4), E=(7,-3), W=(5,-3), open on S=(6,-2)
	var b_n := building_mgr.place_building(wall_data, Vector2i(6, -4), 0)
	var b_e := building_mgr.place_building(wall_data, Vector2i(7, -3), 0)
	var b_w := building_mgr.place_building(wall_data, Vector2i(5, -3), 0)
	assert_true(b_n != null and b_e != null and b_w != null, "Should place U-pocket buildings")
	pvd.recalculate_layer(0)

	assert_true(pvd.cluster_courtyard_solver.last_detected_alcoves.has(Vector2i(6, -3)),
		"T6.10: Open U-pocket must detect alcove at (6, -3)")
	var floor_decor := layer_mgr.get_layer_data(0).tile_map_layer.get_node_or_null("FloorDecor")
	assert_not_null(floor_decor)
	var turbine_mmi := floor_decor.get_node_or_null("FloorDecorTurbineMultiMesh") as MultiMeshInstance2D
	assert_not_null(turbine_mmi, "Phase D: Stratum 0 turbines must batch into FloorDecorTurbineMultiMesh")
	assert_gt(turbine_mmi.multimesh.instance_count, 0, "Alcove turbine must emit GPU MultiMesh instance")
	assert_true(turbine_mmi.material is ShaderMaterial, "Turbine MultiMesh must use floor_decor_turbine ShaderMaterial")

	var tilemap := layer_mgr.get_layer_data(0).tile_map_layer
	var opening := Vector2i(6, -2)
	var opening_source := tilemap.get_cell_source_id(opening)
	var opening_atlas_coords := tilemap.get_cell_atlas_coords(opening)
	tilemap.erase_cell(opening)
	pvd.recalculate_layer(0)
	assert_false(pvd.cluster_courtyard_solver.last_detected_alcoves.has(Vector2i(6, -3)),
		"A pocket opening onto the void cannot host an alcove turbine")
	assert_false(pvd.floor_decor_batcher.has_turbine_item(0, "alcove_0_6_-3"))
	tilemap.set_cell(opening, opening_source, opening_atlas_coords)

	building_mgr.remove_building(b_n)
	building_mgr.remove_building(b_e)
	building_mgr.remove_building(b_w)
	pvd.recalculate_layer(0)
	assert_false(pvd.cluster_courtyard_solver.last_detected_alcoves.has(Vector2i(6, -3)), "Alcove cleared when pocket dismantled")

func test_t6_11_slab_edge_decor() -> void:
	pvd.recalculate_layer(0)
	var edge_solver = pvd.vertical_megastructure_solver
	assert_gt(edge_solver.last_detected_edges.size(), 0)
	assert_gt(edge_solver._active_edge_decor.size(), 0)

	var floor_decor := layer_mgr.get_layer_data(0).tile_map_layer.get_node_or_null("FloorDecor")
	var static_mmi := floor_decor.get_node_or_null("FloorDecorStaticMultiMesh") as MultiMeshInstance2D
	assert_not_null(static_mmi, "Phase D: Stratum 0 slab edge decor must batch into FloorDecorStaticMultiMesh")
	assert_gte(static_mmi.multimesh.instance_count, edge_solver._active_edge_decor.size())

	# Through-slab vertical risers on shaft_elevator & support_pillar
	var elev_data := load("res://data/buildings/shaft_elevator.tres") as BuildingData
	var pillar_data := load("res://data/buildings/support_pillar.tres") as BuildingData
	var elev := building_mgr.place_building(elev_data, Vector2i(2, -4), 0)
	var pillar := building_mgr.place_building(pillar_data, Vector2i(5, -3), 0)
	assert_true(elev != null and pillar != null, "Should place shaft_elevator and support_pillar")
	pvd.recalculate_layer(0)
	assert_eq(edge_solver._active_risers.size(), 2, "Phase C: Must attach VerticalRiser nodes to elevator & pillar")
	building_mgr.remove_building(elev)
	building_mgr.remove_building(pillar)
	pvd.recalculate_layer(0)
	assert_eq(edge_solver._active_risers.size(), 0, "VerticalRisers must clean up on building removal")

	# Elevated platform z=1 cutout ventilation turbines (Read-Only check on OccupancyGrid)
	layer_mgr.create_layer(1)
	var occ_before: int = building_mgr.occupancy.grid_revision
	pvd.recalculate_layer(1)
	assert_gt(edge_solver._active_cutout_turbines.size(), 0, "Phase C: Upper z=1 deck must generate cutout ventilation turbines")
	assert_eq(building_mgr.occupancy.grid_revision, occ_before, "Presentation invariant: cutout turbines must not mutate OccupancyGrid")

func test_t6_12_gabriel_graph_aerial_spans() -> void:
	var reactor_data := load("res://data/buildings/fusion_reactor.tres") as BuildingData
	var factory_data := load("res://data/buildings/factory.tres") as BuildingData

	var r_1 := building_mgr.place_building(reactor_data, Vector2i(3, 3), 0)
	var f_1 := building_mgr.place_building(factory_data, Vector2i(7, 3), 0)
	var f_2 := building_mgr.place_building(factory_data, Vector2i(3, 7), 0)
	assert_true(r_1 != null and f_1 != null and f_2 != null)

	pvd.recalculate_layer(0)
	assert_gte(pvd.aerial_span_generator.get_socket_registry_count(), 25,
		"Phase D: building_sockets.json must supply roof attachment sockets")
	var spans := pvd.aerial_span_generator.last_generated_edges
	assert_gte(spans.size(), 2)
	for edge in spans:
		assert_true(edge.dist >= 3.0 and edge.dist <= 14.0)
	var aerial_decor := layer_mgr.get_layer_data(0).tile_map_layer.get_node_or_null("AerialDecor")
	assert_not_null(aerial_decor)
	var span_mmi := aerial_decor.get_node_or_null("AerialSpanMesh") as MultiMeshInstance2D
	assert_not_null(span_mmi, "Phase D: Stratum 3 catenary spans must batch into AerialSpanMesh MultiMeshInstance2D")
	assert_true(span_mmi.material is ShaderMaterial, "AerialSpanMesh must use aerial_catenary ShaderMaterial")
	assert_eq(span_mmi.multimesh.instance_count, spans.size(), "MultiMesh instance count must match generated Gabriel spans")

	building_mgr.remove_building(r_1)
	building_mgr.remove_building(f_1)
	building_mgr.remove_building(f_2)
	pvd.recalculate_layer(0)
	assert_true(pvd.aerial_span_generator._active_spans.is_empty())

func test_t6_13_read_only_invariant_proof() -> void:
	var og := building_mgr.occupancy
	var sample_points := [Vector2i(0, 0), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(5, 5), Vector2i(12, 12)]
	var blocked_before := {}
	for p in sample_points:
		blocked_before[p] = og.is_blocked(0, p)

	var path_before := og.find_path(0, Vector2i(1, 1), Vector2i(5, 5))
	var power_edges_before := network_mgr.power_grid.get_all_edges().size()

	pvd.recalculate_all()

	for p in sample_points:
		assert_eq(og.is_blocked(0, p), blocked_before[p])
	assert_eq(og.find_path(0, Vector2i(1, 1), Vector2i(5, 5)).size(), path_before.size())
	assert_eq(network_mgr.power_grid.get_all_edges().size(), power_edges_before)

func test_t6_15_facade_and_roof_greebles() -> void:
	var hab_data := load("res://data/buildings/habitation_block.tres") as BuildingData
	var factory_data := load("res://data/buildings/factory.tres") as BuildingData

	pvd.facade_greeble_solver.facade_spawn_rate = 100
	pvd.facade_greeble_solver.roof_spawn_rate = 100

	var b_center := building_mgr.place_building(hab_data, Vector2i(6, 6), 0)
	assert_not_null(b_center)
	pvd.recalculate_layer(0)

	var container: Node2D = b_center.visual_root.get_node_or_null("GreeblesContainer")
	assert_not_null(container)
	assert_gt(container.get_child_count(), 0)

	var spawned_slots: Array[int] = []
	for child in container.get_children():
		if child is Sprite2D and child.has_meta("slot_id"):
			spawned_slots.append(child.get_meta("slot_id"))
			assert_true(child.scale.x <= 0.35 and child.scale.y <= 0.35)
	assert_lte(spawned_slots.size(), 2)
	assert_true(spawned_slots.has(3) or spawned_slots.has(4))

	var b_sw_neighbor := building_mgr.place_building(factory_data, Vector2i(6, 7), 0)
	assert_not_null(b_sw_neighbor)
	pvd.recalculate_layer(0)
	assert_true(pvd.facade_greeble_solver.is_sw_wall_occluded(Vector2i(6, 6), 0, building_mgr))

	var slots_after_sw_block: Array[int] = []
	for child in container.get_children():
		if child is Sprite2D and not child.is_queued_for_deletion() and child.has_meta("slot_id"):
			slots_after_sw_block.append(child.get_meta("slot_id"))
	assert_false(slots_after_sw_block.has(0) or slots_after_sw_block.has(1))

	building_mgr.remove_building(b_sw_neighbor)
	pvd.recalculate_layer(0)
	assert_false(pvd.facade_greeble_solver.is_sw_wall_occluded(Vector2i(6, 6), 0, building_mgr))
	var slots_after_unblock: Array[int] = []
	for child in container.get_children():
		if child is Sprite2D and child.has_meta("slot_id"):
			slots_after_unblock.append(child.get_meta("slot_id"))
	assert_true(slots_after_unblock.has(0) or slots_after_unblock.has(1) or slots_after_unblock.has(2))

	pvd.facade_greeble_solver.facade_spawn_rate = 85
	pvd.facade_greeble_solver.roof_spawn_rate = 80
