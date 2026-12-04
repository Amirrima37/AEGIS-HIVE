class_name LayerData
extends RefCounted

var z_level: int = 0
var display_name: String = ""
var layer_type: String = "surface" # "surface", "above", "underground"
var tile_map_layer: TileMapLayer = null
var terrain_components: Dictionary = {} # Vector2i -> connected component
var rim_cells: Array[Vector2i] = []
var created_at_tick: int = 0

func _init(p_z: int, p_tile_map: TileMapLayer) -> void:
	z_level = p_z
	tile_map_layer = p_tile_map
	
	if z_level == 0:
		layer_type = "surface"
		display_name = "Поверхность (z=0)"
	elif z_level > 0:
		layer_type = "above"
		display_name = "Платформа +%d" % z_level
	else:
		layer_type = "underground"
		display_name = "Геофронт %d" % z_level

func index_terrain() -> void:
	terrain_components.clear()
	rim_cells.clear()
	var component := 0
	for cell in tile_map_layer.get_used_cells():
		if terrain_components.has(cell):
			continue
		component += 1
		var pending: Array[Vector2i] = [cell]
		terrain_components[cell] = component
		while not pending.is_empty():
			var pos: Vector2i = pending.pop_back()
			var is_rim := false
			for offset: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				var neighbor := pos + offset
				if tile_map_layer.get_cell_source_id(neighbor) < 0:
					is_rim = true
				elif not terrain_components.has(neighbor):
					terrain_components[neighbor] = component
					pending.append(neighbor)
			if is_rim:
				rim_cells.append(pos)
