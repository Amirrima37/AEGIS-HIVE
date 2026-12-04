extends Node2D

const Address := preload("res://scripts/world/sector_addressing_service.gd")
const FRONT_EDGES := [Vector2i.RIGHT, Vector2i.DOWN]
const ROCK_BANDS: Array[Color] = [
	Color("51463e"), Color("424c50"), Color("5b5147"), Color("48454e"),
]

var _faces: Array[Dictionary] = []

func rebuild(upper: LayerData, lower: LayerData, deeper: LayerData, seed_value: int) -> void:
	_faces.clear()
	if lower == null:
		queue_redraw()
		return
	var top := upper.tile_map_layer
	var below := lower.tile_map_layer
	var deep_map := deeper.tile_map_layer if deeper else null
	var tile_center := top.map_to_local(Vector2i.ZERO)
	var axis_x := top.map_to_local(Vector2i.RIGHT) - tile_center
	var axis_y := top.map_to_local(Vector2i.DOWN) - tile_center
	var seen: Dictionary[Vector2i, bool] = {}
	var rim := upper.rim_cells.duplicate()
	rim.sort()
	for cell: Vector2i in rim:
		for offset: Vector2i in FRONT_EDGES:
			var opening := cell + offset
			if seen.has(opening) or upper.terrain_components.has(opening):
				continue
			var exposed_map := below
			var source := exposed_map.get_cell_source_id(opening)
			if source < 0 and deep_map:
				exposed_map = deep_map
				source = exposed_map.get_cell_source_id(opening)
			if source < 0:
				continue
			var region := Vector2i(floori(opening.x / 7.0), floori(opening.y / 7.0))
			var band := Address.hash_cell(upper.z_level, region.x, region.y, 0x5C0C, seed_value)
			if band % 4 == 0:
				continue
			seen[opening] = true
			var midpoint := (top.map_to_local(cell) + top.map_to_local(opening)) * 0.5
			var across := axis_y if offset == Vector2i.RIGHT else axis_x
			var atlas := exposed_map.tile_set.get_source(source) as TileSetAtlasSource
			var detail := Address.hash_cell(upper.z_level, opening.x, opening.y, 0x5EAD, seed_value)
			var geology := Address.hash_cell(0, region.x, region.y, 0x29C1, seed_value) % ROCK_BANDS.size()
			_faces.append({
				"cell": opening, "opening": top.map_to_local(opening), "midpoint": midpoint, "across": across,
				"texture": atlas.texture if atlas and source == TerrainGenerator.SOURCE_STRUCTURE else null,
				"detail": detail, "built": upper.z_level > 0,
				"lit_side": offset == Vector2i.DOWN, "rock": geology, "deep": exposed_map == deep_map,
			})
	queue_redraw()

func get_face_count() -> int:
	return _faces.size()

func _draw() -> void:
	for face in _faces:
		var opening: Vector2 = face["opening"]
		var midpoint: Vector2 = face["midpoint"]
		var across: Vector2 = face["across"]
		var detail: int = face["detail"]
		var built: bool = face["built"]
		var lit_side: bool = face["lit_side"]
		var is_deep: bool = face["deep"]
		var texture: Texture2D = face["texture"]
		var diamond := PackedVector2Array([
			opening + Vector2(0, -32), opening + Vector2(64, 0),
			opening + Vector2(0, 32), opening + Vector2(-64, 0),
		])
		var lower_tint := Color(0.26, 0.35, 0.43, 0.49) if is_deep else Color(0.42, 0.52, 0.55, 0.51)
		if texture:
			draw_polygon(diamond, PackedColorArray([lower_tint]), PackedVector2Array([
				Vector2(0.5, 0), Vector2(1, 0.5), Vector2(0.5, 1), Vector2(0, 0.5),
			]), texture)
		var lip_a := midpoint - across * 0.49
		var lip_b := midpoint + across * 0.49
		# Taper the section into the existing empty diamond, keeping adjacent tiles clear.
		var base_a := lip_a.lerp(opening + Vector2(0, 17), 0.47)
		var base_b := lip_b.lerp(opening + Vector2(0, 17), 0.47)
		var top_tone := Color("454e52") if built else ROCK_BANDS[face["rock"]]
		if lit_side:
			top_tone = top_tone.lightened(0.12)
		draw_polygon(PackedVector2Array([lip_a, lip_b, base_b, base_a]), PackedColorArray([
			top_tone, top_tone, Color("161d23"), Color("161d23"),
		]))
		draw_line(lip_a, lip_b, top_tone.lightened(0.31), 1.0, true)
		for band in [0.23, 0.52, 0.76]:
			var a := lip_a.lerp(base_a, band)
			var b := lip_b.lerp(base_b, band)
			var seam := top_tone.lightened(0.20) if built else top_tone.lerp(Color("ab9b88"), band * 0.36)
			draw_line(a, b, Color(seam, 0.64), 1.15 if built else 1.7, true)
		if built and detail % 3 != 0:
			for fraction in [0.25, 0.75]:
				var start := lip_a.lerp(lip_b, fraction)
				var end := base_a.lerp(base_b, fraction)
				draw_line(start, end, Color("262f33"), 3.5, true)
				draw_line(start, start.lerp(end, 0.31), Color("9a8b69"), 1.6, true)
