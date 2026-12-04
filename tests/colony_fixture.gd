class_name ColonyFixture
extends GutTest

var main_node: Node
var world: World
var building_mgr: BuildingManager
var network_mgr: NetworkManager
var defense_sys: DefenseSystem
var layer_mgr: LayerManager
var tick_mgr: TickManager
var enemy_mgr: EnemyManager
var cataclysm_ctrl: CataclysmController
var threat_mgr: ThreatManager
var research_mgr: ResearchManager
var placer: BuildingPlacer
var hud: GameHUD
var cmd_panel: CommandPanel
var toolbar: BuildToolbar

func _use_shared_scene() -> bool:
	return true

func before_all() -> void:
	if _use_shared_scene():
		await _boot_main_scene()

func after_all() -> void:
	if _use_shared_scene():
		await _teardown_main_scene()

func before_each() -> void:
	if _use_shared_scene():
		if not is_instance_valid(main_node):
			await _boot_main_scene()
		await reset_colony_state()
	else:
		await _boot_main_scene()

func after_each() -> void:
	if not _use_shared_scene():
		await _teardown_main_scene()

func _boot_main_scene() -> void:
	GameState.reset_for_new_game()
	main_node = preload("res://scenes/main.tscn").instantiate()
	add_child(main_node)
	await get_tree().process_frame
	await get_tree().process_frame
	_bind_refs()

func _teardown_main_scene() -> void:
	if is_instance_valid(main_node):
		main_node.queue_free()
	main_node = null
	await get_tree().process_frame
	GameState.reset_for_new_game()

func _bind_refs() -> void:
	if not is_instance_valid(main_node):
		return
	world = main_node.find_child("World", true, false) as World
	building_mgr = main_node.find_child("BuildingManager", true, false) as BuildingManager
	network_mgr = main_node.find_child("NetworkManager", true, false) as NetworkManager
	defense_sys = main_node.find_child("DefenseSystem", true, false) as DefenseSystem
	layer_mgr = main_node.find_child("LayerManager", true, false) as LayerManager
	tick_mgr = main_node.find_child("TickManager", true, false) as TickManager
	enemy_mgr = main_node.find_child("EnemyManager", true, false) as EnemyManager
	cataclysm_ctrl = main_node.find_child("CataclysmController", true, false) as CataclysmController
	threat_mgr = main_node.find_child("ThreatManager", true, false) as ThreatManager
	research_mgr = main_node.find_child("ResearchManager", true, false) as ResearchManager
	placer = main_node.find_child("BuildingPlacer", true, false) as BuildingPlacer
	hud = main_node.find_child("HUD", true, false) as GameHUD
	cmd_panel = main_node.find_child("CommandPanel", true, false) as CommandPanel
	toolbar = main_node.find_child("BuildToolbar", true, false) as BuildToolbar

func reset_colony_state() -> void:
	GameState.current_layer = 0
	GameState.game_speed = 1.0
	GameState.is_paused = false
	GameState.tick_count = 0
	GameState.available_tech_stage = 5
	GameState.set_game_mode(GameState.GameMode.STANDARD)
	GameState.reset_directives_and_research()
	ResourceManager.reset_for_new_game()

	if enemy_mgr:
		enemy_mgr.clear_all_enemies()
		if is_instance_valid(enemy_mgr.last_shockwave_vfx):
			enemy_mgr.last_shockwave_vfx.queue_free()
			enemy_mgr.last_shockwave_vfx = null
	if cataclysm_ctrl:
		cataclysm_ctrl.clear_all_cataclysms()
	if threat_mgr:
		threat_mgr.wave_active = false
		threat_mgr.current_wave = 0
		threat_mgr.auto_waves_enabled = true
		threat_mgr.countdown_seconds = 90.0
		threat_mgr.next_threat_type = threat_mgr._compute_next_threat_label(1)
		threat_mgr._emit_countdown_status()
	if defense_sys:
		defense_sys.ammo_supply.reset()
		defense_sys.shield_controller.deactivate()
		defense_sys.turret_manager._cooldowns.clear()
	if placer:
		placer._cancel_current_mode()

	if building_mgr:
		for b in building_mgr.get_all_buildings():
			if is_instance_valid(b) and (b.data == null or b.data.id != &"command_center" or b.z_level != 0):
				building_mgr.remove_building(b)
		if building_mgr.get_building_count(&"command_center") == 0:
			building_mgr.spawn_starting_command_center()
		for b in building_mgr.get_buildings_on_layer(0):
			if is_instance_valid(b) and b.data and b.data.id == &"command_center":
				b.current_hp = b.data.max_hp
				b.hide_base_sprite = false
				b.set_occlusion_fade(false)
				b.update_operational_state()

	if layer_mgr:
		var removed_extra := false
		for z in layer_mgr.get_existing_z_levels():
			if z != 0:
				layer_mgr.remove_layer(z)
				removed_extra = true
		layer_mgr._compromised_layers.clear()
		layer_mgr.set_active_layer(0)
		layer_mgr.validate_structural_integrity()
		if removed_extra and building_mgr and building_mgr.occupancy:
			building_mgr.occupancy.init_grid(layer_mgr)

	var pvd := main_node.find_child("ProceduralVisualDirector", true, false) as ProceduralVisualDirector
	if pvd:
		pvd.clear_all()

	if tick_mgr:
		tick_mgr._sync_tech_multipliers()
		tick_mgr.update_population_capacity()
		tick_mgr.update_workforce_allocation()
	if network_mgr:
		network_mgr.recalculate_all(true)

	var net_overlay := main_node.find_child("NetworkOverlay", true, false) as NetworkOverlay
	if net_overlay:
		net_overlay.show_power_overlay = false
		net_overlay.show_supply_overlay = false
		net_overlay.show_integrity_overlay = false

	if hud:
		hud.hide_collapse_overlay()
		if hud.tutorial_panel:
			hud.tutorial_panel.set_open(false)
		hud._sync_initial_threat_state()
		hud._update_wave_label()
		hud._update_threat_badge()
		hud._update_directive_badge()
		hud._update_all_resources()
	if toolbar:
		toolbar._close_shelf()
	if cmd_panel:
		cmd_panel.set_expanded(false)

	await get_tree().process_frame

func find_free_spot(z: int, sz: Vector2i, preferred_center: Vector2i = Vector2i(10, 10)) -> Vector2i:
	for r in range(0, 24):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var p := preferred_center + Vector2i(dx, dy)
				if building_mgr.occupancy.is_area_free(z, p, sz):
					return p
	return Vector2i(9999, 9999)

func cleanup_buildings(list: Array[Building]) -> void:
	for b in list:
		if is_instance_valid(b):
			building_mgr.remove_building(b)
