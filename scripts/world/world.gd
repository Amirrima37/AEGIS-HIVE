class_name World
extends Node2D

@onready var layer_manager: LayerManager = $LayerManager
@onready var building_manager: BuildingManager = $BuildingManager
@onready var network_manager: NetworkManager = $NetworkManager
@onready var network_overlay: NetworkOverlay = $NetworkOverlay
@onready var building_placer: BuildingPlacer = $BuildingPlacer
@onready var tick_manager: TickManager = $TickManager
@onready var research_manager: ResearchManager = $ResearchManager
@onready var defense_system: DefenseSystem = $DefenseSystem
@onready var enemy_manager: EnemyManager = $EnemyManager
@onready var cataclysm_controller: CataclysmController = $CataclysmController
@onready var threat_manager: ThreatManager = $ThreatManager
@onready var phantom_camera: PhantomCamera2D = $PhantomCamera2D
const ProceduralVisualDirector = preload("res://scripts/world/procedural_visual_director.gd")

@onready var camera_shake_emitter: PhantomCameraNoiseEmitter2D = $CameraShakeEmitter
@onready var procedural_visual_director: Node2D = get_node_or_null("ProceduralVisualDirector")

var _hovered_faded_buildings: Array[Building] = []

func _ready() -> void:
	if GameState.new_game_config["unlock_all_tech"] and research_manager:
		for tech: TechData in research_manager.get_all_techs():
			GameState.unlock_tech(tech.id)

	if building_manager:
		building_manager.layer_manager = layer_manager
		if building_manager.occupancy:
			building_manager.occupancy.init_grid(layer_manager)
			
	if network_manager:
		network_manager.building_manager = building_manager
		network_manager.layer_manager = layer_manager
		if network_manager.power_grid:
			network_manager.power_grid.cataclysm_controller = cataclysm_controller
		
	if network_overlay:
		network_overlay.network_manager = network_manager
		network_overlay.building_manager = building_manager
		
	if building_placer:
		building_placer.building_manager = building_manager
		building_placer.layer_manager = layer_manager
		
	if tick_manager:
		tick_manager.building_manager = building_manager
		tick_manager.network_manager = network_manager
		tick_manager.research_manager = research_manager
		tick_manager.layer_manager = layer_manager
		
	if defense_system:
		defense_system.init(building_manager, network_manager, enemy_manager)

	if enemy_manager:
		enemy_manager.layer_manager = layer_manager
		enemy_manager.building_manager = building_manager
		enemy_manager.defense_system = defense_system
		if building_manager:
			enemy_manager.occupancy = building_manager.occupancy

	if cataclysm_controller:
		cataclysm_controller.layer_manager = layer_manager
		cataclysm_controller.building_manager = building_manager
		cataclysm_controller.defense_system = defense_system
		cataclysm_controller.network_manager = network_manager
		if building_manager:
			cataclysm_controller.occupancy = building_manager.occupancy

	if threat_manager:
		threat_manager.enemy_manager = enemy_manager
		threat_manager.cataclysm_controller = cataclysm_controller
		threat_manager.building_manager = building_manager
		threat_manager.layer_manager = layer_manager

	if procedural_visual_director:
		procedural_visual_director.layer_manager = layer_manager
		procedural_visual_director.building_manager = building_manager
		if building_manager:
			procedural_visual_director.occupancy_grid = building_manager.occupancy

	if get_parent():
		var iso_cam := get_parent().get_node_or_null("Camera2D") as IsometricCamera
		if iso_cam and iso_cam.has_method("bind_phantom_camera"):
			iso_cam.layer_manager = layer_manager
			iso_cam.bind_phantom_camera(phantom_camera, camera_shake_emitter)

	if EventBus:
		if EventBus.has_signal("active_layer_changed"):
			EventBus.active_layer_changed.connect(func(_z): clear_occlusion_fade())
		if EventBus.has_signal("camera_zoom_changed"):
			EventBus.camera_zoom_changed.connect(_on_camera_zoom_changed)
		if EventBus.has_signal("building_removed"):
			EventBus.building_removed.connect(_on_world_building_removed)

	_spawn_initial_command_center.call_deferred()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		update_occlusion_at_world_pos(get_global_mouse_position())

func _on_camera_zoom_changed(_zoom: float) -> void:
	if is_inside_tree():
		update_occlusion_at_world_pos(get_global_mouse_position())

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		clear_occlusion_fade()

func _on_world_building_removed(b: Node2D) -> void:
	if b is Building and _hovered_faded_buildings.has(b):
		_hovered_faded_buildings.erase(b)

func clear_occlusion_fade() -> void:
	for b in _hovered_faded_buildings:
		if is_instance_valid(b) and b.has_method("set_occlusion_fade"):
			b.set_occlusion_fade(false)
	_hovered_faded_buildings.clear()

func update_occlusion_at_world_pos(world_pos: Vector2) -> void:
	if building_manager == null or layer_manager == null or GameState == null:
		clear_occlusion_fade()
		return
	if is_inside_tree() and get_viewport() and get_viewport().gui_get_hovered_control() != null:
		clear_occlusion_fade()
		return
	var cur_z := GameState.current_layer
	if not layer_manager.layers.has(cur_z):
		clear_occlusion_fade()
		return
	var tml: TileMapLayer = layer_manager.layers[cur_z].tile_map_layer
	if tml == null:
		clear_occlusion_fade()
		return

	var hover_grid := tml.local_to_map(tml.to_local(world_pos))
	var layer_buildings := building_manager.get_buildings_on_layer(cur_z)
	var next_faded: Array[Building] = []

	for front_b in layer_buildings:
		if not is_instance_valid(front_b) or front_b.data == null:
			continue
		if front_b.data.is_connector or front_b.sprite_node == null or front_b.sprite_node.texture == null:
			continue
		var raw_rect := front_b.sprite_node.get_rect()
		var sprite_scale := front_b.sprite_node.scale
		var hit_rect := raw_rect.grow_individual(-8.0 / sprite_scale.x, -4.0 / sprite_scale.y,
			-8.0 / sprite_scale.x, -4.0 / sprite_scale.y)
		if hit_rect.size.x <= 4.0 or hit_rect.size.y <= 4.0:
			hit_rect = raw_rect
		var local_mouse := front_b.sprite_node.to_local(world_pos)
		if not hit_rect.has_point(local_mouse):
			continue

		var sz := front_b.data.tile_size
		var gp := front_b.grid_position
		var inside_front_footprint := (
			hover_grid.x >= gp.x and hover_grid.x < gp.x + sz.x and
			hover_grid.y >= gp.y and hover_grid.y < gp.y + sz.y
		)

		var occludes_something := false
		if not inside_front_footprint and world_pos.y < front_b.global_position.y:
			occludes_something = true
		else:
			var front_g_pos := front_b.sprite_node.to_global(hit_rect.position)
			var front_g_end := front_b.sprite_node.to_global(hit_rect.end)
			var front_screen := Rect2(front_g_pos, front_g_end - front_g_pos).abs()
			for behind_b in layer_buildings:
				if behind_b == front_b or not is_instance_valid(behind_b) or behind_b.sprite_node == null:
					continue
				if behind_b.global_position.y < front_b.global_position.y - 1.0:
					var br := behind_b.sprite_node.get_rect()
					var bg_pos := behind_b.sprite_node.to_global(br.position)
					var bg_end := behind_b.sprite_node.to_global(br.end)
					var behind_screen := Rect2(bg_pos, bg_end - bg_pos).abs()
					if front_screen.intersects(behind_screen):
						occludes_something = true
						break

		if occludes_something:
			next_faded.append(front_b)

	for prev_b in _hovered_faded_buildings:
		if is_instance_valid(prev_b) and not next_faded.has(prev_b):
			prev_b.set_occlusion_fade(false)
	for cur_b in next_faded:
		if is_instance_valid(cur_b):
			cur_b.set_occlusion_fade(true)
	_hovered_faded_buildings = next_faded

func _spawn_initial_command_center() -> void:
	if building_manager:
		building_manager.spawn_starting_command_center()
	if network_manager:
		network_manager.recalculate_all()
