extends "res://tests/colony_fixture.gd"

const reactor_data = preload("res://data/buildings/fusion_reactor.tres")
const cable_data = preload("res://data/buildings/power_cable.tres")
const conveyor_data = preload("res://data/buildings/conveyor.tres")
const elevator_data = preload("res://data/buildings/shaft_elevator.tres")
const warehouse_data = preload("res://data/buildings/warehouse.tres")
const factory_data = preload("res://data/buildings/factory.tres")
const quarry_data = preload("res://data/buildings/quarry.tres")
const hab_data = preload("res://data/buildings/habitation_block.tres")

func before_each() -> void:
	await super.before_each()
	ResourceManager.set_resource("ore", 10000)
	ResourceManager.set_resource("materials", 10000)
	ResourceManager.set_resource("energy", 1000)

func test_t2_1_to_t2_3_power_grid_and_cable_removal() -> void:
	var r := building_mgr.place_building(reactor_data, Vector2i(3, 0), 0)
	var c1 := building_mgr.place_building(cable_data, Vector2i(5, 0), 0)
	var c2 := building_mgr.place_building(cable_data, Vector2i(6, 0), 0)
	var q := building_mgr.place_building(quarry_data, Vector2i(7, 0), 0)
	var q_iso := building_mgr.place_building(quarry_data, Vector2i(-5, 4), 0)
	assert_true(r != null and c1 != null and c2 != null and q != null and q_iso != null)

	network_mgr.recalculate_all()
	assert_true(q.connected_to_power, "T2.1: quarry must be powered via cables")
	assert_true(q.is_operational, "T2.1: powered quarry must be operational")
	assert_false(q_iso.connected_to_power, "T2.2: isolated quarry must stay unpowered")
	assert_false(q_iso.is_operational, "T2.2: isolated quarry must not operate")

	building_mgr.remove_building(c2)
	assert_false(q.connected_to_power, "T2.3: quarry must lose power after middle cable removed")
	assert_false(q.is_operational)

func test_t2_4_and_t2_5_supply_chain() -> void:
	var q := building_mgr.place_building(quarry_data, Vector2i(3, 0), 0)
	var conv := building_mgr.place_building(conveyor_data, Vector2i(5, 0), 0)
	var f := building_mgr.place_building(factory_data, Vector2i(6, 0), 0)
	var f_iso := building_mgr.place_building(factory_data, Vector2i(0, 4), 0)
	assert_true(q != null and conv != null and f != null and f_iso != null)

	network_mgr.recalculate_all()
	assert_true(f.connected_to_supply, "T2.4: factory must connect to supply via conveyor")
	assert_false(f_iso.connected_to_supply, "T2.5: isolated factory must lack supply")
	assert_false(f_iso.is_operational)

func test_t2_6_and_t2_7_shaft_elevator_and_isolated_layer() -> void:
	layer_mgr.create_layer(-1)
	layer_mgr.create_layer(1)

	var r := building_mgr.place_building(reactor_data, Vector2i(0, 2), 0)
	var e_top := building_mgr.place_building(elevator_data, Vector2i(2, 2), 0)
	var e_bot := building_mgr.place_building(elevator_data, Vector2i(2, 2), -1)
	var c_under := building_mgr.place_building(cable_data, Vector2i(4, 2), -1)
	var q_under := building_mgr.place_building(quarry_data, Vector2i(5, 2), -1)
	var hab_iso := building_mgr.place_building(hab_data, Vector2i(2, 2), 1)
	assert_true(r != null and e_top != null and e_bot != null and c_under != null and q_under != null and hab_iso != null)

	network_mgr.recalculate_all()
	assert_true(q_under.connected_to_power, "T2.6: power must flow through shaft elevator to z=-1")
	assert_false(network_mgr.is_layer_connected(1), "T2.7: layer 1 without elevator must be isolated")
	assert_false(hab_iso.connected_to_power, "T2.7: building on isolated layer must not have power")

func test_t2_8_to_t2_10_tick_respects_networks_and_demolish() -> void:
	var q_iso := building_mgr.place_building(quarry_data, Vector2i(-4, 4), 0)
	assert_not_null(q_iso)
	network_mgr.recalculate_all()
	assert_false(q_iso.connected_to_power)
	var ore_before := ResourceManager.get_resource("ore")
	tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("ore"), ore_before, "T2.8: unpowered quarry must not produce ore")
	building_mgr.remove_building(q_iso)

	var r := building_mgr.place_building(reactor_data, Vector2i(2, 0), 0)
	var c1 := building_mgr.place_building(cable_data, Vector2i(2, -1), 0)
	var c2 := building_mgr.place_building(cable_data, Vector2i(3, -1), 0)
	var c3 := building_mgr.place_building(cable_data, Vector2i(4, -1), 0)
	var c4 := building_mgr.place_building(cable_data, Vector2i(5, -1), 0)
	var c5 := building_mgr.place_building(cable_data, Vector2i(6, -1), 0)
	var c6 := building_mgr.place_building(cable_data, Vector2i(7, -1), 0)
	var q := building_mgr.place_building(quarry_data, Vector2i(4, 0), 0)
	var conv := building_mgr.place_building(conveyor_data, Vector2i(6, 0), 0)
	var f := building_mgr.place_building(factory_data, Vector2i(7, 0), 0)
	assert_true(r != null and c1 != null and c2 != null and c3 != null and c4 != null and c5 != null and c6 != null and q != null and conv != null and f != null)

	network_mgr.recalculate_all()
	assert_true(q.connected_to_power and f.connected_to_power and f.connected_to_supply and f.is_operational)

	ResourceManager.set_resource("ore", 100)
	ResourceManager.set_resource("energy", 500)
	var mat_before := ResourceManager.get_resource("materials")
	tick_mgr.run_tick()
	assert_gt(ResourceManager.get_resource("materials"), mat_before, "T2.9: full chain must produce materials")

	building_mgr.remove_building(c5)
	assert_false(f.connected_to_power, "T2.10: factory must lose power after cable demolished")
	assert_false(f.is_operational)

func test_t2_13_warehouse_requires_quarry() -> void:
	var wh := building_mgr.place_building(warehouse_data, Vector2i(0, 6), 0)
	var f := building_mgr.place_building(factory_data, Vector2i(2, 6), 0)
	assert_true(wh != null and f != null)
	network_mgr.recalculate_all()
	assert_false(f.connected_to_supply, "T2.13: isolated warehouse must not supply factory")

	var q := building_mgr.place_building(quarry_data, Vector2i(-2, 6), 0)
	assert_not_null(q)
	network_mgr.recalculate_all()
	assert_true(f.connected_to_supply, "T2.13: warehouse + quarry must supply factory")

func test_t2_14_and_t2_15_dirty_flag_and_damage_invalidation() -> void:
	network_mgr.recalculate_all()
	assert_false(network_mgr._is_dirty, "T2.14: dirty flag must clear after recalc")
	network_mgr.mark_dirty()
	assert_true(network_mgr._is_dirty)
	network_mgr.recalculate_all()
	assert_false(network_mgr._is_dirty)

	var r := building_mgr.place_building(reactor_data, Vector2i(4, 4), 0)
	var c := building_mgr.place_building(cable_data, Vector2i(6, 4), 0)
	var q := building_mgr.place_building(quarry_data, Vector2i(7, 4), 0)
	network_mgr.recalculate_all()
	assert_true(q.connected_to_power)
	c.take_damage(c.current_hp)
	assert_eq(c.current_hp, 0)
	assert_false(q.connected_to_power, "T2.15: quarry must lose power immediately when cable hits 0 HP")

func test_t2_16_power_priority_brownout() -> void:
	var hab := building_mgr.place_building(hab_data, Vector2i(2, 0), 0)
	var f1 := building_mgr.place_building(factory_data, Vector2i(2, 1), 0)
	var f2 := building_mgr.place_building(factory_data, Vector2i(2, -2), 0)
	assert_true(hab != null and f1 != null and f2 != null)
	assert_eq(hab.data.power_priority, 0)
	assert_eq(f1.data.power_priority, 2)
	network_mgr.recalculate_all()
	assert_true(hab.connected_to_power and f1.connected_to_power and f2.connected_to_power)

	ResourceManager.set_resource("energy", 0)
	tick_mgr.run_tick()
	assert_true(hab.is_operational, "T2.16: Priority 0 must remain operational during brownout")
	assert_false(f2.is_operational, "T2.16: Lowest priority must brown out")

func test_t2_17_and_t2_18_elevator_throughput_and_integrity() -> void:
	layer_mgr.create_layer(-1)
	layer_mgr.create_layer(1)
	var e_top := building_mgr.place_building(elevator_data, Vector2i(2, 2), 0)
	var e_bot := building_mgr.place_building(elevator_data, Vector2i(2, 2), -1)
	assert_true(e_top != null and e_bot != null)
	assert_eq(network_mgr.get_interlayer_throughput(0, -1), 100, "T2.17: throughput must be 100")

	assert_true(layer_mgr.is_layer_structurally_sound(0), "T2.18: surface must be sound")
	var comp := layer_mgr.validate_structural_integrity()
	assert_true(comp.has(1), "T2.18: upper layer without pillar must be compromised")

func test_t2_19_population_growth_and_capacity() -> void:
	ResourceManager.set_resource("population", 10)
	var hab := building_mgr.place_building(hab_data, Vector2i(2, 0), 0)
	assert_not_null(hab)
	network_mgr.recalculate_all()
	tick_mgr.run_tick()
	var cap_after := ResourceManager.get_resource("population_capacity")
	assert_gte(cap_after, 70, "T2.19: capacity must be >= 70")
	assert_gt(ResourceManager.get_resource("population"), 10, "T2.19: population must grow")
	for _i in range(35):
		tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("population"), cap_after, "T2.19: population must reach capacity")
	building_mgr.remove_building(hab)
	tick_mgr.run_tick()
	assert_eq(ResourceManager.get_resource("population_capacity"), 50, "T2.19: capacity must return to 50")

func test_t2_20_layer_creation_preserves_active_layer_and_transparency() -> void:
	layer_mgr.create_layer(1)
	layer_mgr.set_active_layer(0)
	assert_eq(layer_mgr.active_layer_z, 0)
	var l0_tml: TileMapLayer = layer_mgr.layers[0].tile_map_layer
	assert_true(l0_tml.visible and l0_tml.modulate.a == 1.0)

	GameState.set_game_mode(GameState.GameMode.UNLIMITED)
	EventBus.request_create_layer_below.emit()
	assert_eq(layer_mgr.active_layer_z, 0, "T2.20: creating layer below keeps active layer 0")
	var l1_tml: TileMapLayer = layer_mgr.layers[1].tile_map_layer
	var lm1_tml: TileMapLayer = layer_mgr.layers[-1].tile_map_layer
	assert_false(l1_tml.visible, "T2.20: layer above must hide")
	assert_true(lm1_tml.visible)
	assert_lte(lm1_tml.modulate.a, 0.15)

	layer_mgr.set_active_layer(1)
	assert_true(l1_tml.visible and l1_tml.modulate.a == 1.0)
	assert_true(l0_tml.visible and l0_tml.modulate.a <= 0.15)

func test_t2_21_unoperational_building_rim_and_opacity() -> void:
	var hab := building_mgr.place_building(hab_data, Vector2i(6, 6), 0)
	assert_not_null(hab)
	network_mgr.recalculate_all()
	assert_false(hab.connected_to_power)
	assert_false(hab.is_operational)
	assert_eq(hab.sprite_node.modulate, Color(1.0, 1.0, 1.0, 1.0))
	assert_true(hab.status_rim_node != null and hab.status_rim_node.visible)

	hab.connected_to_power = true
	assert_true(hab.is_operational)
	assert_false(hab.status_rim_node.visible)
