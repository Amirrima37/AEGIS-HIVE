extends RefCounted

const Address := preload("res://scripts/world/sector_addressing_service.gd")
const Lighting := preload("res://scripts/world/solvers/district_lighting.gd")
const CHUNK_SIZE := OccupancyGrid.CHUNK_SIZE
const NEIGHBORS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const NEIGHBORHOOD := 3

enum Profile { NEUTRAL, HABITATION, INDUSTRY, BASTION, GEOFRONT, PLATFORM }

const MARK_COLORS: Array[Color] = [
	Color("7d8b8b"), Color("d3b18a"), Color("a6b0ae"),
	Color("c1a477"), Color("8ba3ab"), Color("a4bbc2"),
]
const PAVEMENT: Array[Color] = [
	Color("333b40"), Color("443e38"), Color("343f45"),
	Color("3d423a"), Color("30383b"), Color("343e49"),
]

# The map holds only the visible floor decoration. Buildings and simulation keep their own state.
var _chunks: Dictionary[Vector3i, Node2D] = {}

static func building_profile(data: BuildingData, z: int) -> Profile:
	if data.id == &"command_center":
		return Profile.NEUTRAL
	if data.population_capacity > 0:
		return Profile.HABITATION
	if data.is_defense and data.defense_role != "munitions":
		return Profile.BASTION
	if (data.materials_production > 0 or data.ore_production > 0 or data.ammo_production > 0
			or data.network_type == "warehouse" or data.energy_production > 0):
		return Profile.INDUSTRY
	if data.is_connector or data.is_structural:
		return Profile.NEUTRAL
	return Profile.GEOFRONT if z < 0 else (Profile.PLATFORM if z > 0 else Profile.NEUTRAL)

func solve(
	layer: LayerData, bm: BuildingManager, buildings: Array[Building],
	seed_value: int, core: Rect2i, job: VisualChunkJob = null
) -> void:
	var z := layer.z_level
	var tml := layer.tile_map_layer
	var floor_decor := tml.get_node_or_null("FloorDecor") as Node2D
	if floor_decor == null:
		return
	var anchors: Dictionary[Vector2i, int] = {}
	var candidates: Dictionary[Vector2i, bool] = {}
	for b in buildings:
		if job and job.expired() and not await job.resume_allowed():
			return
		if not is_instance_valid(b) or not b.data:
			continue
		var profile := building_profile(b.data, z)
		if profile != Profile.NEUTRAL:
			anchors[b.grid_position] = profile
			_collect_frontage(b, tml, bm, core, candidates)

	for b in buildings:
		if job and job.expired() and not await job.resume_allowed():
			return
		if not is_instance_valid(b) or not b.data or not b.sprite_node or not core.has_point(b.grid_position):
			continue
		if b.data.is_connector or b.data.is_structural:
			continue
		var profile := _profile_at(b.grid_position, z, anchors)
		Lighting.apply_to(b.sprite_node, [b], profile)
		b.set_meta("district_roof_landmark", _is_roof_landmark(b, profile, anchors, seed_value))

	var marks: Dictionary[Vector3i, Array] = {}
	for cell in candidates:
		if job and job.expired() and not await job.resume_allowed():
			return
		var profile := _profile_at(cell, z, anchors)
		if profile == Profile.NEUTRAL:
			continue
		var hash := Address.hash_cell(z, cell.x, cell.y, 0x4AEC1, seed_value)
		var is_landmark := hash % 11 == 0 and _has_open_frontage(cell, tml, bm, z)
		var key := _chunk_for(cell, z)
		if not marks.has(key):
			marks[key] = []
		marks[key].append([tml.map_to_local(cell), profile, hash, is_landmark])

	if job:
		var key := _chunk_for(core.position, z)
		_replace_chunk(key, floor_decor, marks.get(key, []))
	else:
		forget_layer(z)
		for key in marks:
			_replace_chunk(key, floor_decor, marks[key])

func _collect_frontage(
	b: Building, tml: TileMapLayer, bm: BuildingManager, core: Rect2i,
	candidates: Dictionary[Vector2i, bool]
) -> void:
	var size := b.data.tile_size
	for y in range(-1, size.y + 1):
		for x in range(-1, size.x + 1):
			# One exterior strip on each side of the real footprint.
			if (x < 0 or x == size.x) == (y < 0 or y == size.y):
				continue
			var cell := b.grid_position + Vector2i(x, y)
			if core.has_point(cell) and not candidates.has(cell) and _is_open(cell, b.z_level, tml, bm):
				candidates[cell] = true

func _profile_at(cell: Vector2i, z: int, anchors: Dictionary[Vector2i, int]) -> Profile:
	var votes := PackedInt32Array([0, 0, 0, 0, 0, 0])
	for y in range(-NEIGHBORHOOD, NEIGHBORHOOD + 1):
		for x in range(-NEIGHBORHOOD, NEIGHBORHOOD + 1):
			var distance := absi(x) + absi(y)
			if distance > NEIGHBORHOOD:
				continue
			var profile: int = anchors.get(cell + Vector2i(x, y), Profile.NEUTRAL)
			votes[profile] += NEIGHBORHOOD + 1 - distance
	var best := Profile.NEUTRAL
	var count := 0
	for profile in range(1, votes.size()):
		if votes[profile] > count:
			best = profile as Profile
			count = votes[profile]
		elif count > 0 and votes[profile] == count and anchors.get(cell) == profile:
			best = profile as Profile
	if best == Profile.NEUTRAL:
		return Profile.GEOFRONT if z < 0 else (Profile.PLATFORM if z > 0 else Profile.NEUTRAL)
	return best

func _has_open_frontage(cell: Vector2i, tml: TileMapLayer, bm: BuildingManager, z: int) -> bool:
	var open_count := 0
	for offset: Vector2i in NEIGHBORS:
		if _is_open(cell + offset, z, tml, bm):
			open_count += 1
	return open_count >= 2

func _is_roof_landmark(
	b: Building, profile: Profile, anchors: Dictionary[Vector2i, int], seed_value: int
) -> bool:
	# Landmarks crown established housing and industry. Compare adjacent candidates
	# so a row of identical buildings gets a single high point.
	if b.data.id not in [&"habitation_block", &"factory"] or b.hide_base_sprite:
		return false
	var pos := b.grid_position
	var hash := Address.hash_cell(b.z_level, pos.x, pos.y, 0xA607B, seed_value)
	var neighbors := 0
	for y in range(-2, 3):
		for x in range(-2, 3):
			var other := pos + Vector2i(x, y)
			if other == pos or anchors.get(other, Profile.NEUTRAL) != profile:
				continue
			neighbors += 1
			var other_hash := Address.hash_cell(b.z_level, other.x, other.y, 0xA607B, seed_value)
			if other_hash < hash or (other_hash == hash and other < pos):
				return false
	return neighbors >= 2

func _is_open(cell: Vector2i, z: int, tml: TileMapLayer, bm: BuildingManager) -> bool:
	var source := tml.get_cell_source_id(cell)
	return source >= 0 and source < TerrainGenerator.SOURCE_ORE_IRON and bm.get_building_at(z, cell) == null

func _chunk_for(cell: Vector2i, z: int) -> Vector3i:
	return Vector3i(floori(float(cell.x) / CHUNK_SIZE), floori(float(cell.y) / CHUNK_SIZE), z)

func _replace_chunk(key: Vector3i, parent: Node2D, marks: Array) -> void:
	_remove_chunk(key)
	if marks.is_empty():
		return
	var node := Node2D.new()
	node.name = "District_%d_%d" % [key.x, key.y]
	node.draw.connect(_draw_marks.bind(node, marks))
	parent.add_child(node)
	parent.move_child(node, 0)
	_chunks[key] = node

func _draw_marks(node: Node2D, marks: Array) -> void:
	for mark: Array in marks:
		var origin: Vector2 = mark[0]
		var profile: int = mark[1]
		var hash: int = mark[2]
		var paint := Color(MARK_COLORS[profile], 0.6)
		node.draw_colored_polygon(PackedVector2Array([
			origin + Vector2(0, -28), origin + Vector2(56, 0),
			origin + Vector2(0, 28), origin + Vector2(-56, 0),
		]), Color(PAVEMENT[profile], 0.68))
		var direction := -1.0 if hash & 1 else 1.0
		var along := Vector2(1.0, direction * 0.5)
		var across := Vector2(-1.0, direction * 0.5)
		if mark[3]:
			var corners := PackedVector2Array([
				origin - along * 22, origin - across * 22, origin + along * 22, origin + across * 22,
			])
			node.draw_colored_polygon(corners, Color(paint.darkened(0.65), 0.57))
			corners.append(corners[0])
			node.draw_polyline(corners, paint, 1.0, true)
			var code := "%02d" % (hash % 90 + 10)
			node.draw_string(ThemeDB.fallback_font, origin + Vector2(-7, 4), code,
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, paint)
		elif hash % 3 == 0:
			continue
		elif profile == Profile.HABITATION:
			for i in range(-2, 3):
				var start := origin + along * i * 7.0 - across * 5.0
				node.draw_line(start, start + across * 10.0, paint, 1.5, true)
		elif profile == Profile.INDUSTRY:
			node.draw_line(origin - along * 21, origin + along * 21, paint, 1.5, true)
			node.draw_line(origin - across * 11, origin + across * 11, paint, 1.0, true)
		elif profile == Profile.BASTION:
			for i in range(-2, 3):
				var start := origin + along * i * 7.0
				node.draw_line(start - across * 7, start + across * 7 + along * 4, paint, 2.0, true)
		else:
			node.draw_line(origin - along * 12, origin, paint, 1.5, true)
			node.draw_line(origin, origin + across * 11, paint, 1.5, true)

func _remove_chunk(key: Vector3i) -> void:
	var node := _chunks.get(key) as Node2D
	if is_instance_valid(node):
		node.free()
	_chunks.erase(key)

func forget_layer(z: int) -> void:
	for key in _chunks.keys():
		if key.z == z:
			_remove_chunk(key)

func clear_all() -> void:
	for key in _chunks.keys():
		_remove_chunk(key)
