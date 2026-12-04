class_name LayerManager
extends Node2D

const LayerData = preload("res://scripts/world/layer_data.gd")
const TerrainGenerator = preload("res://scripts/world/terrain_generator.gd")
const TerrainShader = preload("res://shaders/terrain_texture.gdshader")
const CanyonRelief = preload("res://scripts/world/canyon_relief.gd")
const Biomes = preload("res://scripts/world/biomes.gd")

@export var initial_grid_size: int = 64
@export var default_layer: int = 0

var layers: Dictionary = {} # int -> LayerData
var active_layer_z: int = 0
var shared_tileset: TileSet
var canyon_heights: Dictionary = {}
var biome: StringName = Biomes.CANYON
var _canyon_relief: CanyonRelief
var _compromised_layers: Array[int] = []
var _is_applying_cascade: bool = false

func _ready() -> void:
	biome = Biomes.resolve(GameState.new_game_config.get("biome"))
	if GameState.has_colony_config:
		initial_grid_size = int(GameState.new_game_config["initial_grid_size"])
	_init_shared_tileset()
	
	# Connect to EventBus signals
	EventBus.layer_change_requested.connect(_on_layer_change_requested)
	EventBus.layer_jump_requested.connect(_on_layer_jump_requested)
	EventBus.layer_created.connect(_on_layer_created_requested)
	if EventBus.has_signal("request_create_layer_above"):
		EventBus.request_create_layer_above.connect(_on_request_create_layer_above)
	if EventBus.has_signal("request_create_layer_below"):
		EventBus.request_create_layer_below.connect(_on_request_create_layer_below)
	if EventBus.has_signal("building_placed"):
		EventBus.building_placed.connect(_on_building_placed_structural)
	if EventBus.has_signal("building_removed"):
		EventBus.building_removed.connect(_on_building_changed_structural)
	if EventBus.has_signal("building_damaged"):
		EventBus.building_damaged.connect(_on_building_damaged_structural)
	if EventBus.has_signal("layer_removed"):
		EventBus.layer_removed.connect(_on_layer_removed_structural)
	if EventBus.has_signal("game_mode_changed"):
		EventBus.game_mode_changed.connect(func(_m): validate_structural_integrity())
	
	# Create initial surface layer (z=0)
	create_layer(0)
	var surface: LayerData = layers[0]
	canyon_heights = TerrainGenerator.build_canyon_heights(surface.terrain_components, initial_grid_size)
	_canyon_relief = CanyonRelief.new()
	_canyon_relief.name = "CanyonRelief"
	add_child(_canyon_relief)
	var floor_materials := {}
	for elevation in range(TerrainGenerator.CANYON_BOTTOM, 0):
		floor_materials[elevation] = make_terrain_material(elevation, GameState.world_seed, biome)
	_canyon_relief.build(canyon_heights, surface.tile_map_layer, floor_materials,
		GameState.world_seed, float(GameState.new_game_config["ore_richness"]), biome)
	set_active_layer(0)

func _init_shared_tileset() -> void:
	shared_tileset = TileSet.new()
	shared_tileset.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	shared_tileset.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	shared_tileset.tile_size = Vector2i(128, 64)
	
	_add_texture_source(TerrainGenerator.SOURCE_SURFACE, _terrain_mask(Color.RED))
	_add_texture_source(TerrainGenerator.SOURCE_UNDERGROUND, _terrain_mask(Color.LIME))
	_add_texture_source(TerrainGenerator.SOURCE_ORE_IRON, _terrain_mask(Color.BLUE))
	_add_texture_source(TerrainGenerator.SOURCE_ORE_CRYSTAL, _terrain_mask(Color.YELLOW))
	_add_texture_source(TerrainGenerator.SOURCE_WATER, _terrain_mask(Color.MAGENTA))
	_add_texture_source(TerrainGenerator.SOURCE_STRUCTURE, preload("res://assets/tiles/structure_tile.png"))

func _terrain_mask(color: Color) -> ImageTexture:
	# Diamond mask with a material tag. The ground shader supplies continuous detail.
	var mask := Image.create_empty(128, 64, false, Image.FORMAT_RGBA8)
	mask.fill(Color(color, 0.0))
	for y in range(64):
		var half_width := 2 * mini(y + 1, 64 - y)
		for x in range(64 - half_width, 64 + half_width):
			mask.set_pixel(x, y, color)
	return ImageTexture.create_from_image(mask)

func _add_texture_source(source_id: int, texture: Texture2D) -> void:
	var atlas = TileSetAtlasSource.new()
	atlas.texture = texture
	atlas.texture_region_size = Vector2i(128, 64)
	atlas.create_tile(Vector2i(0, 0))
	shared_tileset.add_source(atlas, source_id)

static func make_terrain_material(z: int, world_seed: int, biome_id: StringName = Biomes.CANYON) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TerrainShader
	material.set_shader_parameter("layer_elevation", float(z))
	var profile: Array = Biomes.PROFILES[biome_id]
	material.set_shader_parameter("biome_style", Biomes.PROFILES.keys().find(biome_id))
	material.set_shader_parameter("dark_ground", Vector3(profile[2].r, profile[2].g, profile[2].b))
	material.set_shader_parameter("light_ground", Vector3(profile[3].r, profile[3].g, profile[3].b))
	material.set_shader_parameter("terrain_offset", Vector2(float(posmod(world_seed, 4093)), float(posmod(world_seed, 2053))))
	return material

func create_layer(z: int) -> LayerData:
	if layers.has(z):
		return layers[z]
	
	var tml = TileMapLayer.new()
	tml.name = "Layer_%d" % z
	tml.tile_set = shared_tileset
	tml.material = make_terrain_material(z, GameState.world_seed, biome)
	tml.position = TerrainGenerator.elevation_offset(z)
	tml.y_sort_enabled = true
	# z_index ensures proper isometric layering order
	tml.z_index = z * 10
	add_child(tml)
	if is_instance_valid(_canyon_relief):
		move_child(_canyon_relief, -1)
	
	# Dedicated container for buildings so they are drawn above floor tiles and y-sorted among each other
	var b_container = Node2D.new()
	b_container.name = "Buildings"
	b_container.y_sort_enabled = true
	b_container.z_index = 1
	tml.add_child(b_container)

	# Страта FloorDecor (процедурные напольные элементы §6.2)
	var floor_decor := Node2D.new()
	floor_decor.name = "FloorDecor"
	floor_decor.z_index = 0
	floor_decor.y_sort_enabled = false
	tml.add_child(floor_decor)

	# Страта AerialDecor (воздушные пролёты, кабели, мостики §6.2)
	var aerial_decor := Node2D.new()
	aerial_decor.name = "AerialDecor"
	aerial_decor.z_index = 3
	aerial_decor.y_sort_enabled = false
	tml.add_child(aerial_decor)
	
	var data = LayerData.new(z, tml)
	layers[z] = data
	
	_generate_initial_tiles(data)
	
	EventBus.layer_created.emit(z)
	_update_layers_visibility()
	return data

func _generate_initial_tiles(layer_data: LayerData) -> void:
	var seed_val: int = GameState.world_seed if GameState else 1337
	var rules := GameState.new_game_config
	TerrainGenerator.apply_to_tilemap(
		layer_data.tile_map_layer, layer_data.z_level, initial_grid_size, seed_val,
		float(rules["canyon_density"]), float(rules["ore_richness"]), canyon_heights, biome
	)
	layer_data.index_terrain()

func set_active_layer(z: int) -> void:
	if not layers.has(z):
		return
	
	active_layer_z = z
	GameState.current_layer = z
	EventBus.active_layer_changed.emit(z)
	_update_layers_visibility()

func _update_layers_visibility() -> void:
	if is_instance_valid(_canyon_relief):
		_canyon_relief.set_active_elevation(active_layer_z)
	for z_key in layers.keys():
		var data: LayerData = layers[z_key]
		var tml: TileMapLayer = data.tile_map_layer
		
		if z_key > active_layer_z:
			# Любые ярусы ВЫШЕ активного скрываются, чтобы их тайлы, здания и сетка
			# не перекрывали активный слой и не делали его полупрозрачным!
			tml.visible = false
		elif z_key == active_layer_z:
			# Текущий рабочий ярус: строго видим и на 100% непрозрачен
			tml.visible = true
			tml.modulate = Color(1.0, 1.0, 1.0, 1.0)
		else:
			# Ярусы НИЖЕ активного: просвечивают сквозь открытые участки (почти прозрачные)
			var diff = active_layer_z - z_key
			if diff == 1:
				tml.visible = true
				tml.modulate = Color(0.65, 0.7, 0.75, 0.12)
			elif diff == 2:
				tml.visible = true
				tml.modulate = Color(0.5, 0.5, 0.6, 0.04)
			else:
				tml.visible = false

func _on_layer_change_requested(delta: int) -> void:
	var target_z = active_layer_z + delta
	if layers.has(target_z):
		set_active_layer(target_z)

func _on_layer_jump_requested(target_z: int) -> void:
	if layers.has(target_z):
		set_active_layer(target_z)

func _on_layer_created_requested(z: int) -> void:
	if not layers.has(z):
		create_layer(z)

func _get_building_manager() -> Node:
	if is_inside_tree():
		return get_tree().root.find_child("BuildingManager", true, false)
	return null

func _on_request_create_layer_above() -> void:
	var keys = get_existing_z_levels()
	var z_target = (keys.max() if not keys.is_empty() else 0) + 1
	var is_unl = GameState and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
	if not is_unl:
		var bm = _get_building_manager()
		if bm and bm.has_method("has_structural_support"):
			if not bm.has_structural_support(z_target):
				var msg = "Нужна опорная колонна на ярусе %d" % (z_target - 1)
				push_warning("Cannot create layer +%d: Requires a support pillar on layer %d" % [z_target, z_target - 1])
				if EventBus and EventBus.has_signal("layer_creation_failed"):
					EventBus.layer_creation_failed.emit(z_target, msg)
				return
	create_layer(z_target)

func _on_request_create_layer_below() -> void:
	var keys = get_existing_z_levels()
	var z_target = (keys.min() if not keys.is_empty() else 0) - 1
	var is_unl = GameState and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
	if not is_unl:
		if z_target <= -3:
			var has_deep_drill_tech := GameState != null and GameState.is_tech_unlocked(&"deep_drilling")
			if not has_deep_drill_tech:
				var deep_msg := "Требуется технология «Глубокое бурение» для ярусов z <= -3"
				push_warning("Cannot create layer %d: Requires deep_drilling tech" % z_target)
				if EventBus and EventBus.has_signal("layer_creation_failed"):
					EventBus.layer_creation_failed.emit(z_target, deep_msg)
				return
		var bm = _get_building_manager()
		if bm and bm.has_method("has_excavation_rig"):
			if not bm.has_excavation_rig(z_target):
				# Check if rig exists on drill layer but lacks power
				var drill_layer = z_target + 1
				var has_unpowered_rig := false
				if bm.has_method("get_buildings_on_layer"):
					for b in bm.get_buildings_on_layer(drill_layer):
						if b.data and b.data.unlocks_layer_below:
							has_unpowered_rig = true
							break
				var msg = "Запитайте буровую на ярусе %d!" % drill_layer if has_unpowered_rig else "Нужна буровая установка на ярусе %d" % drill_layer
				push_warning("Cannot create layer %d: %s" % [z_target, msg])
				if EventBus and EventBus.has_signal("layer_creation_failed"):
					EventBus.layer_creation_failed.emit(z_target, msg)
				return
	create_layer(z_target)

func get_existing_z_levels() -> Array:
	var keys = layers.keys()
	keys.sort()
	return keys

func get_layer_data(z: int) -> LayerData:
	return layers.get(z, null)

func remove_layer(z: int) -> void:
	if z == 0 or not layers.has(z):
		return
	var data = layers[z]
	layers.erase(z)
	if is_instance_valid(data.tile_map_layer):
		data.tile_map_layer.queue_free()
	EventBus.layer_removed.emit(z)
	if active_layer_z == z:
		set_active_layer(0)
	validate_structural_integrity()

func is_layer_structurally_sound(z: int) -> bool:
	if z == 0:
		return true
	var is_unl = GameState and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
	if is_unl:
		return true
	var bm = _get_building_manager()
	if bm == null:
		return true
	if z > 0:
		# Inductive check: every level from 1 up to z must have structural support below it
		for cur in range(1, z + 1):
			if layers.has(cur) and not bm.has_structural_support(cur):
				return false
		return bm.has_structural_support(z)
	elif z < 0:
		return bm.has_excavation_rig(z)
	return true

func get_compromised_layers() -> Array[int]:
	return _compromised_layers.duplicate()

func validate_structural_integrity() -> Array[int]:
	var compromised: Array[int] = []
	var bm = _get_building_manager()
	var is_unl = GameState and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
	if is_unl:
		if bm and bm.has_method("get_all_buildings"):
			for b in bm.get_all_buildings():
				if is_instance_valid(b) and "is_structurally_unsupported" in b:
					b.is_structurally_unsupported = false
		_compromised_layers.clear()
		return compromised
		
	if bm == null:
		return compromised
	
	var z_levels = get_existing_z_levels()
	var is_upper_supported: Dictionary = {0: true}
	for z in z_levels:
		if z > 0:
			var parent_ok = bool(is_upper_supported.get(z - 1, false))
			var pillar_ok = bm.has_structural_support(z)
			var any_unsupported_building := false
			if bm.has_method("get_buildings_on_layer") and bm.has_method("is_building_supported"):
				for b in bm.get_buildings_on_layer(z):
					if not is_instance_valid(b) or b.current_hp <= 0:
						continue
					var b_supported: bool = parent_ok and bm.is_building_supported(b)
					if "is_structurally_unsupported" in b:
						b.is_structurally_unsupported = not b_supported
					if not b_supported:
						any_unsupported_building = true
			var layer_ok = parent_ok and pillar_ok
			is_upper_supported[z] = layer_ok
			if not layer_ok or any_unsupported_building:
				compromised.append(z)
				if not _compromised_layers.has(z):
					if EventBus and EventBus.has_signal("layer_integrity_compromised"):
						EventBus.layer_integrity_compromised.emit(z, "missing_support_pillar")
		elif z < 0 and not bm.has_excavation_rig(z):
			compromised.append(z)
			if not _compromised_layers.has(z):
				if EventBus and EventBus.has_signal("layer_integrity_compromised"):
					EventBus.layer_integrity_compromised.emit(z, "missing_excavation_rig")
	
	_compromised_layers = compromised.duplicate()
	return compromised

func _apply_structural_cascade_damage(target_layers: Array[int], hp_ratio: float = 0.35) -> void:
	if _is_applying_cascade or target_layers.is_empty():
		return
	var is_unl = GameState and GameState.has_method("is_unlimited_mode") and GameState.is_unlimited_mode()
	if is_unl:
		return
	var bm = _get_building_manager()
	if bm == null or not bm.has_method("get_buildings_on_layer"):
		return
	_is_applying_cascade = true
	for z in target_layers:
		if z <= 0:
			continue
		var total_dmg := 0
		var affected := 0
		for b in bm.get_buildings_on_layer(z):
			if not is_instance_valid(b) or b.data == null or b.current_hp <= 0:
				continue
			if bm.has_method("is_building_supported") and bm.is_building_supported(b):
				continue
			var dmg = max(1, int(ceil(float(b.data.max_hp) * hp_ratio)))
			b.take_damage(dmg)
			total_dmg += dmg
			affected += 1
		if affected > 0 and EventBus and EventBus.has_signal("layer_cascade_damage"):
			EventBus.layer_cascade_damage.emit(z, total_dmg, affected)
	_is_applying_cascade = false

func apply_tick_structural_decay() -> void:
	var compromised = validate_structural_integrity()
	var upper_compromised: Array[int] = []
	for z in compromised:
		if z > 0:
			upper_compromised.append(z)
	if not upper_compromised.is_empty():
		_apply_structural_cascade_damage(upper_compromised, 0.10)

func _on_building_placed_structural(b: Node2D) -> void:
	if b and (("data" in b and b.data and b.data.is_structural) or ("z_level" in b and b.z_level > 0)):
		validate_structural_integrity()

func _on_building_changed_structural(b: Node2D) -> void:
	if b and (("data" in b and b.data and b.data.is_structural) or ("z_level" in b and b.z_level > 0)):
		var compromised = validate_structural_integrity()
		if not _is_applying_cascade:
			var upper: Array[int] = []
			for z in compromised:
				if z > 0:
					upper.append(z)
			if not upper.is_empty():
				_apply_structural_cascade_damage(upper, 0.35)

func _on_building_damaged_structural(b: Node2D, _amount: int, current_hp: int) -> void:
	if current_hp <= 0 and b and "data" in b and b.data and b.data.is_structural:
		var compromised = validate_structural_integrity()
		if not _is_applying_cascade:
			var upper: Array[int] = []
			for z in compromised:
				if z > 0:
					upper.append(z)
			if not upper.is_empty():
				_apply_structural_cascade_damage(upper, 0.35)

func _on_layer_removed_structural(_z: int) -> void:
	validate_structural_integrity()
