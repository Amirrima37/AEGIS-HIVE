class_name CataclysmHazard
extends Node2D

const FISSURE_DUST := preload("res://scenes/world/fissure_dust.tscn")

var hazard_type: String = "acid_crater" # "seismic_fissure" | "acid_crater"
var z_level: int = 0
var grid_position: Vector2i = Vector2i.ZERO
var tile_size: Vector2i = Vector2i(1, 1)
var remaining_ticks: int = 5
var blocks_movement: bool = false

var sprite_node: Sprite2D = null

func init(
	p_type: String,
	p_pos: Vector2i,
	p_z: int,
	p_duration_ticks: int,
	p_tml: TileMapLayer = null
) -> void:
	hazard_type = p_type
	grid_position = p_pos
	z_level = p_z
	remaining_ticks = p_duration_ticks
	z_index = -1

	if hazard_type == "seismic_fissure":
		tile_size = Vector2i(2, 2)
		blocks_movement = true
	else:
		tile_size = Vector2i(1, 1)
		blocks_movement = false

	_setup_sprite()
	_sync_position(p_tml)
	if hazard_type == "seismic_fissure":
		var dust := FISSURE_DUST.instantiate() as CPUParticles2D
		dust.finished.connect(dust.queue_free, CONNECT_ONE_SHOT)
		add_child(dust)

func _setup_sprite() -> void:
	if sprite_node == null:
		sprite_node = Sprite2D.new()
		sprite_node.name = "HazardSprite"
		sprite_node.centered = true
		add_child(sprite_node)
	var path := "res://assets/sprites/hazards/%s.png" % hazard_type
	if ResourceLoader.exists(path):
		sprite_node.texture = load(path) as Texture2D

func _sync_position(tml: TileMapLayer) -> void:
	if tml and is_instance_valid(tml):
		var origin_l := tml.map_to_local(grid_position)
		var end_l := tml.map_to_local(grid_position + tile_size - Vector2i(1, 1))
		position = (origin_l + end_l) * 0.5
	else:
		var center := Vector2(grid_position) + Vector2(tile_size - Vector2i(1, 1)) * 0.5
		position = Vector2((center.x - center.y) * 64.0, (center.x + center.y) * 32.0)

func tick_down() -> bool:
	remaining_ticks -= 1
	return remaining_ticks <= 0
