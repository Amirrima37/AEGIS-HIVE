class_name FacadeGreebleSolver
extends RefCounted

## FacadeGreebleSolver
## Procedural attachment solver for buildings:
## - Facade greebles (HVAC fans, cable conduits, ladders, plaques)
## - Roof greebles (vents, coolant tanks, comm dishes, beacons)
## Enforces:
## - Architecture-bound sockets (anchored under windows, on wall seams, on flat roof terraces)
## - Realistic micro-scale (scale 0.22..0.30, resulting in 14..20 px game scale)
## - Strict density limits (at most 1 facade greeble + at most 1 roof greeble per building)
## - Wall occlusion check (SW wall occluded by neighbor at (x, y+1), SE wall occluded by (x+1, y))
## - Deterministic placement via GameState.world_seed + pure integer hash
## - Automatic node lifecycle (GreeblesContainer in building visual_root)
## - Strict Read-Only Presentation Invariant (never modifies grids or simulation)

enum GreebleType {
	HVAC_SINGLE = 0,
	HVAC_DOUBLE = 1,
	BALCONY_SERVICE = 2,
	BALCONY_WIDE = 3,
	CONDUIT_VERTICAL = 4,
	LADDER_SAFETY = 5,
	HAZARD_SIGN = 6,
	WALL_CABLE_ANCHOR = 7,
	ROOF_VENT_MUSHROOM = 8,
	ROOF_TANK = 9,
	ROOF_COMM_DISH = 10,
	ROOF_WARNING_BEACON = 11,
	PIPE_BRACKET = 12,
	TRANSFORMER_BOX = 13,
	STEAM_EXHAUST = 14,
	STRUCTURAL_SPUR = 15
}

const ATLAS_PATH := "res://assets/sprites/decor/megastructure_greebles_atlas.png"
const CELL_SIZE := 64.0
const ATLAS_COLS := 4

# Spawn rates (percent 0..100)
var facade_spawn_rate: int = 85
var roof_spawn_rate: int = 80

# Cached AtlasTextures
var _atlas_tex: Texture2D = null
var _sub_textures: Dictionary = {} # int (GreebleType) -> AtlasTexture

# Track active greeble counts for testing and performance audit
var last_solved_buildings_count: int = 0
var last_spawned_greebles_count: int = 0

## Architectural Socket Registry
## Every building defines exact physical attachment points matching its 3D sprite geometry.
const BUILDING_SOCKETS: Dictionary = {
	&"habitation_block": [
		# 1. Under SW mid-level window on main concrete monolith
		{
			"id": 0,
			"name": "sw_window_under",
			"type": "sw",
			"offset": Vector2(-24.0, -62.0),
			"scale": Vector2(0.34, 0.34),
			"z_offset": 1,
			"allowed": [GreebleType.HVAC_SINGLE, GreebleType.CONDUIT_VERTICAL, GreebleType.HAZARD_SIGN, GreebleType.BALCONY_SERVICE]
		},
		# 2. Lower SW wall seam / service entry
		{
			"id": 1,
			"name": "sw_wall_seam",
			"type": "sw",
			"offset": Vector2(-24.0, -50.0),
			"scale": Vector2(0.34, 0.34),
			"z_offset": 1,
			"allowed": [GreebleType.LADDER_SAFETY, GreebleType.CONDUIT_VERTICAL, GreebleType.WALL_CABLE_ANCHOR, GreebleType.HVAC_SINGLE]
		},
		# 3. Main SE tower facade wall
		{
			"id": 2,
			"name": "se_tower_facade",
			"type": "se",
			"offset": Vector2(-8.0, -62.0),
			"scale": Vector2(0.34, 0.34),
			"z_offset": 1,
			"allowed": [GreebleType.HVAC_SINGLE, GreebleType.HAZARD_SIGN, GreebleType.WALL_CABLE_ANCHOR, GreebleType.BALCONY_SERVICE]
		},
		# 4. Flat horizontal terrace roof of lower-right stepped wing
		{
			"id": 3,
			"name": "wing_terrace",
			"type": "roof",
			"offset": Vector2(18.0, -90.0),
			"scale": Vector2(0.34, 0.34),
			"z_offset": 2,
			"allowed": [GreebleType.ROOF_COMM_DISH, GreebleType.ROOF_VENT_MUSHROOM, GreebleType.TRANSFORMER_BOX, GreebleType.ROOF_TANK, GreebleType.STEAM_EXHAUST]
		},
		# 5. Top roof slab of main monolith (next to cylindrical tank)
		{
			"id": 4,
			"name": "tower_roof",
			"type": "roof",
			"offset": Vector2(-6.0, -118.0),
			"scale": Vector2(0.32, 0.32),
			"z_offset": 2,
			"allowed": [GreebleType.ROOF_WARNING_BEACON, GreebleType.ROOF_VENT_MUSHROOM, GreebleType.ROOF_COMM_DISH]
		}
	],
	&"factory": [
		# Factory SW concrete facade
		{
			"id": 10,
			"name": "factory_sw_wall",
			"type": "sw",
			"offset": Vector2(-48.0, -44.0),
			"scale": Vector2(0.34, 0.34),
			"z_offset": 1,
			"allowed": [GreebleType.HVAC_DOUBLE, GreebleType.CONDUIT_VERTICAL, GreebleType.HAZARD_SIGN]
		},
		# Factory SE industrial piping facade
		{
			"id": 11,
			"name": "factory_se_wall",
			"type": "se",
			"offset": Vector2(48.0, -44.0),
			"scale": Vector2(0.34, 0.34),
			"z_offset": 1,
			"allowed": [GreebleType.PIPE_BRACKET, GreebleType.TRANSFORMER_BOX, GreebleType.STEAM_EXHAUST]
		},
		# Factory flat industrial roof deck
		{
			"id": 12,
			"name": "factory_roof_deck",
			"type": "roof",
			"offset": Vector2(0.0, -88.0),
			"scale": Vector2(0.34, 0.34),
			"z_offset": 2,
			"allowed": [GreebleType.ROOF_TANK, GreebleType.ROOF_VENT_MUSHROOM, GreebleType.STEAM_EXHAUST]
		}
	],
	&"warehouse": [
		# Warehouse loading dock SW wall
		{
			"id": 20,
			"name": "warehouse_sw_wall",
			"type": "sw",
			"offset": Vector2(-42.0, -28.0),
			"scale": Vector2(0.34, 0.34),
			"z_offset": 1,
			"allowed": [GreebleType.HAZARD_SIGN, GreebleType.CONDUIT_VERTICAL, GreebleType.TRANSFORMER_BOX]
		},
		# Warehouse SE service wall
		{
			"id": 21,
			"name": "warehouse_se_wall",
			"type": "se",
			"offset": Vector2(42.0, -28.0),
			"scale": Vector2(0.34, 0.34),
			"z_offset": 1,
			"allowed": [GreebleType.WALL_CABLE_ANCHOR, GreebleType.TRANSFORMER_BOX]
		},
		# Warehouse main roof deck
		{
			"id": 22,
			"name": "warehouse_roof",
			"type": "roof",
			"offset": Vector2(-12.0, -78.0),
			"scale": Vector2(0.34, 0.34),
			"z_offset": 2,
			"allowed": [GreebleType.HVAC_DOUBLE, GreebleType.ROOF_VENT_MUSHROOM, GreebleType.ROOF_WARNING_BEACON]
		}
	],
	&"research_center": [
		# Research center SW cleanroom wall
		{
			"id": 30,
			"name": "research_sw_wall",
			"type": "sw",
			"offset": Vector2(-40.0, -32.0),
			"scale": Vector2(0.34, 0.34),
			"z_offset": 1,
			"allowed": [GreebleType.HVAC_SINGLE, GreebleType.CONDUIT_VERTICAL]
		},
		# Research center observation roof terrace
		{
			"id": 31,
			"name": "research_roof_dish",
			"type": "roof",
			"offset": Vector2(12.0, -76.0),
			"scale": Vector2(0.34, 0.34),
			"z_offset": 2,
			"allowed": [GreebleType.ROOF_COMM_DISH, GreebleType.ROOF_WARNING_BEACON]
		}
	]
}

func _init() -> void:
	if ResourceLoader.exists(ATLAS_PATH):
		_atlas_tex = load(ATLAS_PATH)
		_init_sub_textures()

func _init_sub_textures() -> void:
	if not _atlas_tex:
		return
	for i in range(16):
		var col := i % ATLAS_COLS
		var row := i / ATLAS_COLS
		var sub := AtlasTexture.new()
		sub.atlas = _atlas_tex
		sub.region = Rect2(col * CELL_SIZE, row * CELL_SIZE, CELL_SIZE, CELL_SIZE)
		_sub_textures[i] = sub

func get_greeble_texture(type: int) -> Texture2D:
	if _sub_textures.has(type):
		return _sub_textures[type]
	return null

## Determines whether a building is eligible for procedural greebles
func is_qualifying_building(b: Building) -> bool:
	if not is_instance_valid(b) or not b.data:
		return false
	if b.hide_base_sprite:
		return false
	if b.current_hp <= 0:
		return false
	if b.data.is_connector:
		return false
	# Structural pillars or thin floors do not have domestic/industrial greebles
	if b.data.id in [&"power_cable", &"conveyor", &"shaft_elevator", &"defense_wall", &"armor_deck", &"support_pillar"]:
		return false
	return BUILDING_SOCKETS.has(b.data.id)

## Checks if another building occludes the South-West wall (facing +Y: neighbor at x, y+1)
func is_sw_wall_occluded(pos: Vector2i, z: int, bm: BuildingManager) -> bool:
	if not bm:
		return false
	var neighbor_pos := pos + Vector2i(0, 1)
	var neighbor: Building = bm.get_building_at(z, neighbor_pos)
	if not is_instance_valid(neighbor) or not neighbor.data:
		return false
	if neighbor.current_hp <= 0:
		return false
	# If neighbor is a solid building (not connector/flat deck), it blocks the SW wall
	if not neighbor.data.is_connector and neighbor.data.id != &"armor_deck":
		return true
	return false

## Checks if another building occludes the South-East wall (facing +X: neighbor at x+1, y)
func is_se_wall_occluded(pos: Vector2i, z: int, bm: BuildingManager) -> bool:
	if not bm:
		return false
	var neighbor_pos := pos + Vector2i(1, 0)
	var neighbor: Building = bm.get_building_at(z, neighbor_pos)
	if not is_instance_valid(neighbor) or not neighbor.data:
		return false
	if neighbor.current_hp <= 0:
		return false
	if not neighbor.data.is_connector and neighbor.data.id != &"armor_deck":
		return true
	return false

## Fast deterministic hash
func hash_slot(pos: Vector2i, seed_val: int, slot_id: int) -> int:
	var h: int = seed_val ^ (pos.x * 73856093) ^ (pos.y * 19349663) ^ (slot_id * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return abs(h ^ (h >> 16))

## Returns list of sockets for a specific building data ID
func get_sockets_for_building(b_id: StringName) -> Array:
	if BUILDING_SOCKETS.has(b_id):
		return BUILDING_SOCKETS[b_id]
	return []

## Solves all greebles on layer z
func solve_greebles(z: int, bm: BuildingManager, lm: LayerManager, override_seed: int = -1, job: VisualChunkJob = null, precollected: Array[Building] = []) -> void:
	last_solved_buildings_count = 0
	last_spawned_greebles_count = 0
	if not bm:
		return
		
	var seed_val: int = override_seed
	if seed_val < 0:
		seed_val = 1337
		var main_loop = Engine.get_main_loop()
		if main_loop is SceneTree and main_loop.root and main_loop.root.has_node("GameState"):
			var gs = main_loop.root.get_node("GameState")
			if gs and "world_seed" in gs:
				seed_val = gs.world_seed

	var buildings: Array[Building] = precollected if not precollected.is_empty() else (bm.get_buildings_in_rect(z, job.bounds.grow(0)) if job else bm.get_buildings_on_layer(z))
	
	var step := 0
	for b in buildings:
		step += 1
		if job and (step & 7) == 0 and job.expired() and not await job.resume_allowed():
			return
		if not is_instance_valid(b):
			continue
		if job and not precollected.is_empty() and not job.bounds.has_point(b.grid_position):
			continue
		if not is_qualifying_building(b):
			_clear_building_greebles(b)
			continue
			
		last_solved_buildings_count += 1
		_solve_single_building(b, z, bm, seed_val)

func _solve_single_building(b: Building, z: int, bm: BuildingManager, seed_val: int) -> void:
	var container := _get_or_create_container(b)
	if not container:
		return
		
	var sw_blocked := is_sw_wall_occluded(b.grid_position, z, bm)
	var se_blocked := is_se_wall_occluded(b.grid_position, z, bm)
	var all_sockets := get_sockets_for_building(b.data.id)
	if all_sockets.is_empty():
		_clear_building_greebles(b)
		return

	# Separate sockets by category
	var valid_facade_sockets: Array[Dictionary] = []
	var valid_roof_sockets: Array[Dictionary] = []
	
	for sock in all_sockets:
		var stype: String = sock["type"]
		if stype == "sw" and not sw_blocked:
			valid_facade_sockets.append(sock)
		elif stype == "se" and not se_blocked:
			valid_facade_sockets.append(sock)
		elif stype == "roof":
			valid_roof_sockets.append(sock)

	# Desired greeble placements: slot_id -> {offset, scale, z_offset, texture}
	var desired_greebles: Dictionary = {}
	var base_h := hash_slot(b.grid_position, seed_val, 0)
	
	# --- 1. Facade Greeble (At most ONE per building) ---
	if not valid_facade_sockets.is_empty():
		var facade_roll := (base_h % 100)
		if facade_roll < facade_spawn_rate:
			# Deterministically select one socket from valid facade sockets
			var chosen_idx := (base_h >> 4) % valid_facade_sockets.size()
			var sock: Dictionary = valid_facade_sockets[chosen_idx]
			var allowed: Array = sock["allowed"]
			var g_idx := (base_h >> 8) % allowed.size()
			var g_type: int = allowed[g_idx]
			var tex := get_greeble_texture(g_type)
			if tex:
				desired_greebles[sock["id"]] = {
					"offset": sock["offset"],
					"scale": sock["scale"],
					"z_offset": sock["z_offset"],
					"texture": tex
				}

	# --- 2. Roof Greeble (At most ONE per building) ---
	if not valid_roof_sockets.is_empty():
		var roof_h := hash_slot(b.grid_position, seed_val, 99)
		var roof_roll := (roof_h % 100)
		var is_landmark: bool = b.get_meta("district_roof_landmark", false)
		if is_landmark or roof_roll < roof_spawn_rate:
			var chosen_idx := (roof_h >> 4) % valid_roof_sockets.size()
			var sock: Dictionary = valid_roof_sockets[chosen_idx]
			var allowed: Array = sock["allowed"]
			var g_idx := (roof_h >> 8) % allowed.size()
			var g_type: int = allowed[g_idx]
			var scale: Vector2 = sock["scale"]
			var offset: Vector2 = sock["offset"]
			if is_landmark:
				g_type = GreebleType.ROOF_COMM_DISH if b.data.id == &"habitation_block" else GreebleType.ROOF_TANK
				# Both residential roof sockets accept the dish and the factory roof accepts the tank.
				scale *= 1.65
				offset.y -= 4.0
			var tex := get_greeble_texture(g_type)
			if tex:
				desired_greebles[sock["id"]] = {
					"offset": offset,
					"scale": scale,
					"z_offset": sock["z_offset"],
					"texture": tex
				}

	# Reconcile container children with desired_greebles
	var existing_nodes: Dictionary = {} # slot_id -> Sprite2D
	for child in container.get_children():
		if child is Sprite2D and child.has_meta("slot_id"):
			var sid: int = child.get_meta("slot_id")
			existing_nodes[sid] = child

	# Remove unwanted slots immediately without leaving detached orphans
	for sid in existing_nodes.keys():
		if not desired_greebles.has(sid):
			var node_to_remove: Node = existing_nodes[sid]
			if is_instance_valid(node_to_remove):
				if node_to_remove.get_parent() == container:
					container.remove_child(node_to_remove)
				node_to_remove.free()
			existing_nodes.erase(sid)

	# Update or add desired slots with proper micro-scale
	for sid in desired_greebles.keys():
		var info: Dictionary = desired_greebles[sid]
		var spr: Sprite2D = existing_nodes.get(sid, null)
		if spr == null or not is_instance_valid(spr):
			spr = Sprite2D.new()
			spr.name = "Greeble_%d" % sid
			spr.set_meta("slot_id", sid)
			container.add_child(spr)
			
		spr.texture = info["texture"]
		spr.position = info["offset"]
		spr.scale = info["scale"]
		spr.z_index = info["z_offset"]
		spr.centered = true
		last_spawned_greebles_count += 1

func _get_or_create_container(b: Building) -> Node2D:
	if not is_instance_valid(b):
		return null
	var parent_node: Node2D = b.visual_root if b.visual_root else b
	var container: Node2D = parent_node.get_node_or_null("GreeblesContainer")
	if container == null:
		container = Node2D.new()
		container.name = "GreeblesContainer"
		container.z_index = 2 # Render above base building sprite, below damage overlay
		container.y_sort_enabled = false
		parent_node.add_child(container)
	return container

func _clear_building_greebles(b: Building) -> void:
	if not is_instance_valid(b):
		return
	var parent_node: Node2D = b.visual_root if b.visual_root else b
	var container: Node2D = parent_node.get_node_or_null("GreeblesContainer")
	if container:
		for c in container.get_children():
			container.remove_child(c)
			c.free()

func clear_all() -> void:
	last_solved_buildings_count = 0
	last_spawned_greebles_count = 0
