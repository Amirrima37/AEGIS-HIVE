class_name SectorAddressingService
extends RefCounted

## SectorAddressingService
## Pure, deterministic sector identification and hashing based on coordinates and world_seed.
## Follows PROCEDURAL_MEGACITY_PLAN.md §2.2 and Stage 6 specification.

const LETTERS: Array[String] = ["A", "B", "C", "D", "E", "F", "G", "H", "J", "K"]
const SURFACE_PREFIXES: Array[String] = ["Сектор", "Жилой массив", "Карьерный узел", "Промзона", "Узел связи", "Бастион"]
const PLATFORM_PREFIXES: Array[String] = ["Платформа", "Шпиль", "Эстакада", "Верхний ярус", "Консоль"]
const UNDERGROUND_PREFIXES: Array[String] = ["Геофронт", "Каверна", "Вентшахта", "Забой", "Катакомбы", "Целик"]

static func hash_cell(z: int, x: int, y: int, salt: int = 0, world_seed: int = 1337) -> int:
	var h: int = world_seed ^ (salt * 0x9E3779B9)
	h = ((h ^ (z * 0x85EBCA6B)) * 0xC2B2AE35) & 0x7FFFFFFF
	h = ((h ^ (x * 0x27D4EB2F)) * 0x165667B1) & 0x7FFFFFFF
	h = ((h ^ (y * 0x9E3779B1)) * 0x85EBCA6B) & 0x7FFFFFFF
	h ^= h >> 16
	return h & 0x7FFFFFFF

static func hash_edge(z: int, p1: Vector2i, p2: Vector2i, world_seed: int = 1337) -> int:
	# Symmetric vertex order: edge (A->B) always equals (B->A)
	var a := p1 if (p1.x < p2.x or (p1.x == p2.x and p1.y <= p2.y)) else p2
	var b := p2 if a == p1 else p1
	return hash_cell(z, (a.x * 73856093) ^ b.x, (a.y * 19349663) ^ b.y, 0x517CC1B7, world_seed)

static func get_sector_name(pos: Vector3i, world_seed: int = 1337) -> String:
	var cx := int(floor(float(pos.x) / 16.0))
	var cy := int(floor(float(pos.y) / 16.0))
	var cz := pos.z
	
	var h := hash_cell(cz, cx, cy, 0x4D5E6F, world_seed)
	
	var prefix: String
	if cz > 0:
		prefix = PLATFORM_PREFIXES[h % PLATFORM_PREFIXES.size()]
	elif cz < 0:
		prefix = UNDERGROUND_PREFIXES[h % UNDERGROUND_PREFIXES.size()]
	else:
		prefix = SURFACE_PREFIXES[h % SURFACE_PREFIXES.size()]
	
	var letter := LETTERS[(h >> 4) % LETTERS.size()]
	var num := ((h >> 8) % 16) + 1
	
	return "%s %s-%d" % [prefix, letter, num]
