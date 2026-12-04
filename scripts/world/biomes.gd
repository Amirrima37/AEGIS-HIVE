extends RefCounted

const CANYON := &"canyon"
const PROFILES := {
	&"canyon": ["Стартовый каньон", "Пепельное плато, слоистые обрывы и веерная экзофлора.", Color("615e59"), Color("968a75"), "canyon_fan_colony", "canyon_talus_cluster"],
	&"rain": ["Дождевые каньоны", "Речные рукава, мокрый базальт и высокие кроны.", Color("273b33"), Color("697951"), "rain_canyon_canopy", ""],
	&"silicon": ["Кремниевые поля", "Тёплые трещины и светлые колонии на тёмном щебне.", Color("302e34"), Color("9b927d"), "silicon_crown_colony", "silicon_hollow_shell"],
	&"tidal": ["Приливные чаши", "Тёмное мелководье, каменные ступени и ячеистые колонии.", Color("35494a"), Color("999680"), "tidal_cell_mat", ""],
	&"frost": ["Морозные уступы", "Синие ледяные языки между чёрными каменными гребнями.", Color("353f49"), Color("aac2c7"), "frost_shelf_rim", ""],
	&"dust": ["Пылевые плато", "Длинные ветровые заносы и редкие подветренные колонии.", Color("524239"), Color("b5956c"), "dust_lee_colony", ""],
	&"thermal": ["Тепловые галереи", "Тёмные террасы под слоями конденсата и колонии у тёплых трещин.", Color("302f36"), Color("837a67"), "thermal_filament_drape", ""],
}

static func resolve(value: Variant) -> StringName:
	if (value is String or value is StringName) and PROFILES.has(value):
		return StringName(value)
	return CANYON

static func is_wet(biome: StringName) -> bool:
	return biome == &"rain" or biome == &"tidal"

static func has_plateau(biome: StringName, p: Vector2i, noise: float, bend: float, density: float) -> bool:
	var x := float(p.x)
	var y := float(p.y)
	match biome:
		&"rain": return absf(x - (15.0 + bend * 16.0)) > 4.1 + density and absf(x + 0.53 * y + 20.0) > 2.8
		&"silicon": return absf(sin((x + y * 0.43 + bend * 10.0) * 0.19)) > 0.21 * density or noise > 0.31
		&"tidal": return x < 15.0 + bend * 13.0 - 0.18 * y and noise > -0.37 + (density - 1.0) * 0.25
		&"frost": return absf(x - 0.57 * y - 16.0 + bend * 15.0) > 4.0 + 2.0 * density and noise > -0.34
		&"dust": return noise > -0.47 and (absf(x + y * 0.35 - 19.0 + bend * 19.0) > 2.4 * density)
		&"thermal": return absf(cos((x - y * 0.31 + bend * 18.0) * 0.16)) > 0.16 + 0.16 * density and noise > -0.36
	return noise > -0.20 + (density - 1.0) * 0.45 and absf(x - (17.0 + bend * 14.0)) >= 3.8 + (density - 1.0) * 3.0
