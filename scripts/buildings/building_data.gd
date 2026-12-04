class_name BuildingData
extends Resource

@export var id: StringName
@export var toolbar_category: StringName
@export var toolbar_tabs: PackedStringArray
@export var toolbar_order: int
@export var display_name: String = ""
@export var description: String = ""
@export var icon: Texture2D
@export var sprite: Texture2D
@export var damaged_sprite: Texture2D
@export var ruined_sprite: Texture2D

@export_group("Размеры")
@export var tile_size: Vector2i = Vector2i(1, 1)

@export_group("Стоимость строительства")
@export var cost_ore: int = 0
@export var cost_materials: int = 0
@export var cost_energy_initial: int = 0

@export_group("Экономика (за тик)")
@export var energy_production: int = 0
@export var energy_consumption: int = 0
@export var power_priority: int = 1 # 0 = Оборона/Жизнеобеспечение, 1 = Логистика, 2 = Промышленность
@export var ore_production: int = 0
@export var ore_consumption: int = 0
@export var materials_production: int = 0
@export var materials_consumption: int = 0
@export var population_capacity: int = 0
@export var workers_required: int = 0
@export var research_points_production: int = 0

@export_group("Прочность")
@export var max_hp: int = 100

@export_group("Правила размещения")
@export var allowed_layers: String = "any" # "any", "surface_only", "underground_only", "above_only"
@export var is_structural: bool = false
@export var unlocks_layer_above: bool = false
@export var unlocks_layer_below: bool = false
@export var required_tech_id: StringName = &""

@export_group("Сетевые свойства")
@export var network_type: String = "none" # "power_source", "power_consumer", "power_cable",
                                          # "supply_source", "supply_consumer", "supply_cable",
                                          # "elevator", "warehouse", "none"
@export var is_connector: bool = false # true для кабелей, конвейеров, лифтов
@export var connection_range: int = 1 # Радиус автоподключения (в тайлах)
@export var throughput: int = 0 # Пропускная способность (для лифтов)
@export var connects_layers: bool = false # true только для shaft_elevator

@export_group("Визуальное выравнивание")
@export var base_offset_y: float = 0.0 # Ручная юстировка смещения по Y (0 = идеальная посадка на сетку)

@export_group("Оборонные свойства")
@export var is_defense: bool = false
@export var defense_role: String = "" # "wall", "turret", "railgun", "shield", "munitions", "sensor", "repair"
@export var is_solid: bool = false
@export var custom_script: Script = null
@export var attack_range: float = 0.0
@export var attack_damage: float = 0.0
@export var attack_rate: float = 0.0
@export var ammo_consumption_per_shot: int = 1
@export var shield_radius: float = 0.0
@export var sensor_radius: float = 0.0
@export var repair_range: float = 8.0
@export var repair_rate: float = 0.0
@export var ammo_production: int = 0

# --- Procedural Megacity Metadata (§6.2) ---
@export_group("Visual Clustering")
@export var visual_cluster_group: StringName = &""
@export var supports_rotation: bool = false
@export var anchor_sockets_id: StringName = &""

func get_orientation_sprite(step: int) -> Texture2D:
	if sprite == null or not supports_rotation or step == 0:
		return sprite
	var base_path := sprite.resource_path.get_basename()
	var rotated_path := "%s_rot%d.png" % [base_path, step]
	if ResourceLoader.exists(rotated_path, "Texture2D"):
		return load(rotated_path) as Texture2D
	if step % 2 != 0:
		var legacy_path := base_path + "_rot.png"
		if ResourceLoader.exists(legacy_path, "Texture2D"):
			return load(legacy_path) as Texture2D
	return sprite

static func set_sprite_art(node: Sprite2D, art: Texture2D) -> bool:
	if node.texture == art:
		return false
	var display_art := art
	var display_scale := Vector2.ONE
	if art and art.resource_path.begins_with("res://assets/sprites/buildings/"):
		var hd_path := "res://assets/sprites/buildings_hd/" + art.resource_path.get_file()
		if node.texture and node.texture.resource_path == hd_path:
			return false
		if ResourceLoader.exists(hd_path, "Texture2D"):
			var hd := load(hd_path) as Texture2D
			if hd and hd.get_size() == art.get_size() * 2:
				display_art = hd
				display_scale = Vector2(0.5, 0.5)
	node.scale = display_scale
	node.texture = display_art
	return true

static func align_sprite_base(node: Sprite2D, base_y: float) -> void:
	if node.texture:
		node.offset = Vector2(0, base_y / node.scale.y - node.texture.get_height() * 0.5)
