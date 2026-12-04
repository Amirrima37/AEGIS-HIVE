class_name EnemyData
extends Resource

@export var id: StringName = &""
@export var display_name: String = ""
@export var enemy_role: String = "swarmer" # "swarmer", "stalker", "burrower", "entity"
@export var sprite: Texture2D = null

@export_group("Габариты и живучесть")
@export var tile_size: Vector2i = Vector2i(1, 1)
@export var max_hp: int = 100
@export var anomaly_shield_hp: int = 0

@export_group("Движение и бой")
@export var move_speed: float = 2.0 # тайлов в секунду
@export var attack_damage: int = 20
@export var attack_interval: float = 1.0
@export var target_priority: String = "conduit_first" # "conduit_first", "structural_and_walls", "underground_core", "command_center"
@export var spawns_underground: bool = false
@export var core_drop: int = 0

@export_group("Визуал")
@export var base_offset_y: float = 0.0
