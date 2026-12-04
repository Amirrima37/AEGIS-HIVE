extends "res://tests/colony_fixture.gd"

const wall_data = preload("res://data/buildings/defense_wall.tres")
const turret_data = preload("res://data/buildings/autocannon_turret.tres")
const railgun_data = preload("res://data/buildings/heavy_railgun.tres")
const shield_data = preload("res://data/buildings/shield_generator.tres")
const munitions_data = preload("res://data/buildings/munitions_factory.tres")
const sensor_data = preload("res://data/buildings/sensor_tower.tres")
const repair_data = preload("res://data/buildings/repair_depot.tres")
const armor_deck_data = preload("res://data/buildings/armor_deck.tres")
const hab_data = preload("res://data/buildings/habitation_block.tres")
const quarry_data = preload("res://data/buildings/quarry.tres")
const factory_data = preload("res://data/buildings/factory.tres")
const pillar_data = preload("res://data/buildings/support_pillar.tres")
const exc_data = preload("res://data/buildings/excavation_rig.tres")

func before_each() -> void:
	await super.before_each()
	ResourceManager.set_resource("ore", 5000)
	ResourceManager.set_resource("materials", 5000)

func test_t3_1_wall_blocks_pathfinding() -> void:
	var wall_pos := Vector2i(5, 5)
	var wall_b := building_mgr.place_building(wall_data, wall_pos, 0)
	assert_not_null(wall_b, "T3.1: Wall placement failed")
	assert_true(wall_b is WallNode, "T3.1: Wall building must be instance of WallNode")
	assert_true(building_mgr.occupancy.is_blocked(0, wall_pos))

	var path_around := building_mgr.occupancy.find_path(0, Vector2i(4, 5), Vector2i(6, 5))
	assert_gt(path_around.size(), 0, "T3.1: Path around single wall should exist")
	assert_false(path_around.has(wall_pos), "T3.1: Path must not traverse blocked wall tile")

	var wall_destroyed_emitted := [false]
	var on_wall_destroyed := func(w):
		if w == wall_b:
			wall_destroyed_emitted[0] = true
	EventBus.wall_destroyed.connect(on_wall_destroyed)

	wall_b.take_damage(5000)
	assert_eq(wall_b.current_hp, 0)
	assert_true(wall_destroyed_emitted[0])
	assert_false(building_mgr.occupancy.is_blocked(0, wall_pos))
	EventBus.wall_destroyed.disconnect(on_wall_destroyed)

func test_t3_2_turret_fires_at_nearest_enemy() -> void:
	var turret_b := building_mgr.place_building(turret_data, Vector2i(8, 8), 0)
	assert_not_null(turret_b)
	turret_b.connected_to_power = true

	defense_sys.ammo_supply.reset()
	defense_sys.ammo_supply.produce(10)

	var enemy1 := {"grid_position": Vector2i(10, 8), "z_level": 0, "hp": 200, "current_hp": 200}
	var enemy2 := {"grid_position": Vector2i(14, 8), "z_level": 0, "hp": 200, "current_hp": 200}
	assert_eq(defense_sys.turret_manager.find_nearest_target(turret_b, [enemy2, enemy1]), enemy1)

	var fired_signal_emitted := [false]
	var on_turret_fired := func(t, target):
		if t == turret_b and target == enemy1:
			fired_signal_emitted[0] = true
	EventBus.turret_fired.connect(on_turret_fired)

	assert_true(defense_sys.turret_manager.fire(turret_b, enemy1))
	assert_true(fired_signal_emitted[0])
	assert_eq(defense_sys.ammo_supply.ammo_stock, 9)
	assert_eq(enemy1.hp, 80)
	EventBus.turret_fired.disconnect(on_turret_fired)

	defense_sys.ammo_supply.reset()
	defense_sys.turret_manager._cooldowns.erase(turret_b)
	assert_false(defense_sys.turret_manager.can_fire(turret_b))
	assert_false(defense_sys.turret_manager.fire(turret_b, enemy1))

func test_t3_3_shield_energy_drain() -> void:
	var shield_b := building_mgr.place_building(shield_data, Vector2i(10, 10), 0)
	assert_not_null(shield_b)
	shield_b.connected_to_power = true

	defense_sys.shield_controller.activate()
	assert_true(defense_sys.shield_controller.is_active)
	assert_true(defense_sys.shield_controller.is_position_shielded(0, Vector2i(11, 11)))
	assert_false(defense_sys.shield_controller.is_position_shielded(0, Vector2i(25, 25)))
	assert_eq(defense_sys.shield_controller.absorb_damage(0, Vector2i(11, 11), 100), 0)

	shield_b.connected_to_power = false
	var depleted_emitted := [false]
	var on_depleted := func(): depleted_emitted[0] = true
	EventBus.shield_depleted.connect(on_depleted)

	assert_eq(defense_sys.shield_controller.absorb_damage(0, Vector2i(11, 11), 100), 100)
	assert_true(depleted_emitted[0])
	EventBus.shield_depleted.disconnect(on_depleted)

func test_t3_4_ammo_production_and_consumption() -> void:
	var mun_b := building_mgr.place_building(munitions_data, find_free_spot(0, munitions_data.tile_size), 0)
	assert_not_null(mun_b, "T3.4: Munitions factory placement failed")
	mun_b.connected_to_power = true
	mun_b.connected_to_supply = false

	ResourceManager.set_resource("ore", 100)
	ResourceManager.set_resource("materials", 100)
	defense_sys.ammo_supply.reset()
	assert_eq(defense_sys.ammo_supply.ammo_stock, 0)
	assert_eq(defense_sys.ammo_supply.process_factories(), 0)

	mun_b.connected_to_supply = true
	assert_eq(defense_sys.ammo_supply.process_factories(), 30)
	assert_eq(defense_sys.ammo_supply.ammo_stock, 30)
	assert_eq(ResourceManager.get_resource("ore"), 98)
	assert_eq(ResourceManager.get_resource("materials"), 99)

	assert_true(defense_sys.ammo_supply.consume(15))
	assert_eq(defense_sys.ammo_supply.ammo_stock, 15)

func test_t3_5_repair_depot_heals_buildings() -> void:
	var repair_b := building_mgr.place_building(repair_data, Vector2i(4, 4), 0)
	var damaged_hab := building_mgr.place_building(hab_data, Vector2i(6, 4), 0)
	assert_true(repair_b != null and damaged_hab != null)
	repair_b.connected_to_power = true
	damaged_hab.take_damage(50)
	assert_eq(damaged_hab.current_hp, damaged_hab.data.max_hp - 50)

	ResourceManager.set_resource("materials", 50)
	var repaired_signal_emitted := [false]
	var on_repaired := func(b, _amt):
		if b == damaged_hab:
			repaired_signal_emitted[0] = true
	EventBus.building_repaired.connect(on_repaired)

	assert_eq(defense_sys.repair_depot.run(1.0), 50)
	assert_eq(damaged_hab.current_hp, damaged_hab.data.max_hp)
	assert_true(repaired_signal_emitted[0])
	assert_lt(ResourceManager.get_resource("materials"), 50)
	EventBus.building_repaired.disconnect(on_repaired)

func test_t3_6_defense_toolbar_buttons() -> void:
	assert_not_null(toolbar)
	for path in [
		"res://data/buildings/defense_wall.tres",
		"res://data/buildings/armor_deck.tres",
		"res://data/buildings/autocannon_turret.tres",
		"res://data/buildings/heavy_railgun.tres",
		"res://data/buildings/shield_generator.tres",
		"res://data/buildings/munitions_factory.tres",
		"res://data/buildings/sensor_tower.tres",
		"res://data/buildings/repair_depot.tres"
	]:
		var res := load(path) as BuildingData
		assert_true(toolbar._building_buttons.has(res), "T3.6: BuildToolbar must have button for %s" % res.id)

func test_t3_7_ammo_sync_with_resource_manager_and_unlimited_mode() -> void:
	defense_sys.ammo_supply.reset()
	assert_eq(ResourceManager.get_resource("ammo"), 0)
	defense_sys.ammo_supply.produce(42)
	assert_eq(ResourceManager.get_resource("ammo"), 42)
	defense_sys.ammo_supply.reset()
	GameState.set_game_mode(GameState.GameMode.UNLIMITED)
	assert_true(defense_sys.ammo_supply.has_ammo(999))
	assert_true(defense_sys.ammo_supply.consume(10))

func test_t3_8_pause_speed_and_ruins_in_defense_subsystems() -> void:
	var t38_turret := building_mgr.place_building(turret_data, Vector2i(8, 8), 0)
	var t38_repair := building_mgr.place_building(repair_data, Vector2i(10, 8), 0)
	var t38_ruin_wall := building_mgr.place_building(wall_data, Vector2i(12, 8), 0)
	assert_true(t38_turret != null and t38_repair != null and t38_ruin_wall != null)
	t38_turret.connected_to_power = true
	t38_repair.connected_to_power = true

	t38_ruin_wall.take_damage(t38_ruin_wall.data.max_hp)
	assert_eq(t38_ruin_wall.current_hp, 0)
	ResourceManager.set_resource("materials", 200)
	assert_eq(defense_sys.repair_depot.run(1.0), 0, "T3.8: RepairDepot must ignore 0 HP ruins")

	t38_turret.connected_to_power = false
	defense_sys.ammo_supply.produce(5)
	var dummy_enemy := {"grid_position": Vector2i(9, 8), "z_level": 0, "hp": 500, "current_hp": 500}
	assert_false(defense_sys.turret_manager.can_fire(t38_turret))
	t38_turret.connected_to_power = true
	assert_true(defense_sys.turret_manager.fire(t38_turret, dummy_enemy))

	var cd_before: float = defense_sys.turret_manager._cooldowns.get(t38_turret, 0.0)
	assert_gt(cd_before, 0.0)
	GameState.is_paused = true
	defense_sys.turret_manager._process(0.5)
	assert_almost_eq(defense_sys.turret_manager._cooldowns.get(t38_turret, 0.0), cd_before, 0.001)
	GameState.is_paused = false
	GameState.game_speed = 2.0
	defense_sys.turret_manager._process(0.1)
	assert_lt(defense_sys.turret_manager._cooldowns.get(t38_turret, 0.0), cd_before - 0.15)
	GameState.game_speed = 1.0

	t38_repair.connected_to_power = false
	var t38_damaged_hab := building_mgr.place_building(hab_data, Vector2i(10, 10), 0)
	t38_damaged_hab.take_damage(40)
	assert_eq(defense_sys.repair_depot.run(1.0), 0)

func test_t3_9_inductive_structural_integrity_and_cascade_damage() -> void:
	ResourceManager.set_resource("energy", 5000)
	var p0 := building_mgr.place_building(pillar_data, Vector2i(0, 2), 0)
	layer_mgr.create_layer(1)
	var p1 := building_mgr.place_building(pillar_data, Vector2i(0, 2), 1)
	layer_mgr.create_layer(2)
	var hab_z1 := building_mgr.place_building(hab_data, Vector2i(1, 2), 1)
	var hab_z2 := building_mgr.place_building(hab_data, Vector2i(1, 2), 2)
	assert_true(p0 != null and p1 != null and hab_z1 != null and hab_z2 != null)
	assert_true(layer_mgr.is_layer_structurally_sound(1) and layer_mgr.is_layer_structurally_sound(2))

	var comp_list := []
	var cascade_layers := []
	var on_comp := func(z_lvl, _r): comp_list.append(z_lvl)
	var on_casc := func(z_lvl, _d, _c): cascade_layers.append(z_lvl)
	EventBus.layer_integrity_compromised.connect(on_comp)
	EventBus.layer_cascade_damage.connect(on_casc)

	var hp1_before := hab_z1.current_hp
	var hp2_before := hab_z2.current_hp
	p0.take_damage(p0.data.max_hp)
	assert_true(comp_list.has(1) and comp_list.has(2))
	assert_true(cascade_layers.has(1) and cascade_layers.has(2))
	assert_true(hab_z1.current_hp < hp1_before and hab_z2.current_hp < hp2_before)

	EventBus.layer_integrity_compromised.disconnect(on_comp)
	EventBus.layer_cascade_damage.disconnect(on_casc)

func test_t3_10_combat_power_shift_and_research_gated_aegis_protocol() -> void:
	var q := building_mgr.place_building(quarry_data, Vector2i(-3, 0), 0)
	var hab := building_mgr.place_building(hab_data, Vector2i(2, 0), 0)
	var shield := building_mgr.place_building(shield_data, Vector2i(0, 2), 0)
	assert_true(q != null and hab != null and shield != null)
	network_mgr.recalculate_all()
	assert_true(q.is_operational and hab.is_operational)

	GameState.set_combat_power_shift(true)
	assert_false(q.is_operational)
	assert_false(hab.is_operational)
	assert_false(defense_sys.shield_controller.is_active)

	assert_false(GameState.set_aegis_protocol(true))
	assert_false(GameState.aegis_protocol_active)

	assert_true(research_mgr.start_research(&"aegis_protocol"))
	for _i in range(8):
		tick_mgr.run_tick()
	assert_true(GameState.is_tech_unlocked(&"aegis_protocol"))
	assert_true(GameState.aegis_protocol_unlocked)

	assert_true(GameState.set_aegis_protocol(true))
	assert_true(defense_sys.shield_controller.is_active)
	EventBus.enemy_wave_ended.emit(1)
	assert_true(defense_sys.shield_controller.is_active)
	var shelter_stats := tick_mgr.get_sheltered_population_stats()
	assert_gte(int(shelter_stats["bunker_capacity"]), 70)

func test_t3_11_dynamic_power_priorities() -> void:
	GameState.set_power_category_order(["industry", "life_support", "defense", "logistics"])
	var q := building_mgr.place_building(quarry_data, Vector2i(-3, 0), 0)
	var hab := building_mgr.place_building(hab_data, Vector2i(2, 0), 0)
	var shield := building_mgr.place_building(shield_data, Vector2i(0, 2), 0)
	assert_true(q != null and hab != null and shield != null)
	ResourceManager.set_resource("energy", 0)
	defense_sys.shield_controller.activate()
	network_mgr.recalculate_all()
	tick_mgr.run_tick()
	assert_true(q.is_operational)
	assert_true(hab.is_operational)
	assert_false(shield.is_operational)

func test_t3_12_armor_deck_above_only_and_overhead_protection() -> void:
	assert_null(building_mgr.place_building(armor_deck_data, Vector2i(6, 6), 0))
	assert_null(building_mgr.place_building(armor_deck_data, Vector2i(6, 6), -1))

	layer_mgr.create_layer(1)
	var pillar := building_mgr.place_building(pillar_data, Vector2i(0, 2), 0)
	var deck := building_mgr.place_building(armor_deck_data, Vector2i(2, 2), 1)
	assert_true(pillar != null and deck != null)
	assert_true(defense_sys.is_position_armor_covered(0, Vector2i(2, 2)))
	assert_false(defense_sys.is_position_armor_covered(0, Vector2i(9, 9)))

	var deck_hp_before := deck.current_hp
	assert_eq(defense_sys.absorb_overhead_damage(0, Vector2i(2, 2), 500), 0)
	assert_eq(deck.current_hp, deck_hp_before - 500)

func test_t3_13_damage_efficiency_degradation_ruins_and_refund() -> void:
	ResourceManager.set_resource("energy", 500)
	var q := building_mgr.place_building(quarry_data, Vector2i(-3, 0), 0)
	assert_not_null(q)
	network_mgr.recalculate_all()
	assert_almost_eq(q.get_efficiency(), 1.0, 0.001)
	assert_false(q.damage_overlay_node.visible)
	assert_eq(q.sprite_node.modulate, Color(1.0, 1.0, 1.0, 1.0))
	assert_eq(int(q.get_refund()["ore"]), int(quarry_data.cost_ore * 0.5))

	q.take_damage(int(quarry_data.max_hp * 0.75))
	assert_true(q.get_efficiency() < 0.75 and q.get_efficiency() >= 0.4)
	assert_true(q.damage_overlay_node.visible)
	ResourceManager.set_resource("ore", 100)
	tick_mgr.run_tick()
	var gained := ResourceManager.get_resource("ore") - 100
	assert_true(gained < quarry_data.ore_production and gained > 0)

	q.take_damage(q.current_hp)
	assert_true(q.current_hp == 0 and q.get_efficiency() == 0.0)
	assert_eq(int(q.get_refund()["ore"]), int(quarry_data.cost_ore * 0.25))

func test_t3_14_munitions_factory_single_spend_through_tick() -> void:
	ResourceManager.set_resource("energy", 1000)
	var mun := building_mgr.place_building(munitions_data, Vector2i(6, 6), 0)
	assert_not_null(mun)
	mun.connected_to_power = true
	mun.connected_to_supply = true
	mun.is_operational = true

	ResourceManager.set_resource("energy", 500)
	ResourceManager.set_resource("ore", 100)
	ResourceManager.set_resource("materials", 100)
	ResourceManager.set_resource("ammo", 0)
	tick_mgr.run_tick()

	assert_eq(ResourceManager.get_resource("ore"), 98)
	assert_eq(ResourceManager.get_resource("materials"), 99)
	assert_eq(ResourceManager.get_resource("ammo"), 30)
	assert_eq(defense_sys.ammo_supply.ammo_stock, 30)

func test_t3_15_multi_layer_stacked_armor_decks() -> void:
	ResourceManager.set_resource("energy", 1000)
	layer_mgr.create_layer(1)
	layer_mgr.create_layer(2)

	building_mgr.place_building(pillar_data, Vector2i(0, 4), 0)
	building_mgr.place_building(pillar_data, Vector2i(0, 4), 1)
	var deck_pos := Vector2i(4, 4)
	var deck_z1 := building_mgr.place_building(armor_deck_data, deck_pos, 1)
	var deck_z2 := building_mgr.place_building(armor_deck_data, deck_pos, 2)
	assert_true(deck_z1 != null and deck_z2 != null)
	assert_true(defense_sys.is_position_armor_covered(0, deck_pos))

	assert_eq(defense_sys.absorb_overhead_damage(0, deck_pos, 10000), 0)
	assert_eq(deck_z2.current_hp, 0)
	assert_eq(deck_z1.current_hp, 6000)

func test_t3_16_reverse_ammo_synchronization() -> void:
	defense_sys.ammo_supply.reset()
	ResourceManager.set_resource("ammo", 120)
	assert_eq(defense_sys.ammo_supply.ammo_stock, 120)
	assert_true(defense_sys.ammo_supply.has_ammo(120))
	assert_false(defense_sys.ammo_supply.has_ammo(121))

	ResourceManager.modify_resource("ammo", -50)
	assert_eq(defense_sys.ammo_supply.ammo_stock, 70)
	assert_true(defense_sys.ammo_supply.has_ammo(70))
	assert_false(defense_sys.ammo_supply.has_ammo(71))

	defense_sys.ammo_supply.consume(20)
	assert_eq(ResourceManager.get_resource("ammo"), 50)
	defense_sys.ammo_supply.reset()
	assert_eq(ResourceManager.get_resource("ammo"), 0)

func test_t3_17_excavation_rig_structural_demolition() -> void:
	ResourceManager.set_resource("energy", 1000)
	assert_true(exc_data.is_structural)
	layer_mgr.create_layer(-1)

	assert_true(layer_mgr.validate_structural_integrity().has(-1))
	var rig := building_mgr.place_building(exc_data, Vector2i(8, 8), 0)
	assert_not_null(rig)
	rig.connected_to_power = true
	rig.is_operational = true

	assert_false(layer_mgr.validate_structural_integrity().has(-1))
	building_mgr.remove_building(rig)
	assert_true(layer_mgr.get_compromised_layers().has(-1))

func test_depot_repairs_upgraded_buildings() -> void:
	GameState.unlock_tech(&"reinforced_pillars")
	GameState.unlock_tech(&"resonant_shields")
	GameState.set_game_mode(GameState.GameMode.UNLIMITED)
	var depot := building_mgr.place_building(repair_data, Vector2i(2, 0), 0)
	for data: BuildingData in [pillar_data, shield_data]:
		var target := building_mgr.place_building(data, Vector2i(4, 0), 0)
		depot.connected_to_power = true
		target.take_damage(10)
		assert_gt(target.current_hp, target.data.max_hp)
		assert_eq(defense_sys.repair_depot.run(1.0), 10)
		assert_eq(target.current_hp, target.get_max_hp())
		building_mgr.remove_building(target)
