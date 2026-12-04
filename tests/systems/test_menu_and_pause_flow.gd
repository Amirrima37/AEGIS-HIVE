extends GutTest

const MAIN_MENU = preload("res://ui/menu/main_menu.tscn")
const MAIN = preload("res://scenes/main.tscn")
const BIOMES = preload("res://scripts/world/biomes.gd")
const TERRAIN = preload("res://scripts/world/terrain_generator.gd")

func after_each() -> void:
	get_tree().paused = false
	GameState.world_seed = GameState.DEFAULT_WORLD_SEED
	GameState.reset_for_new_game()

func _button(root: Node, caption: String) -> Button:
	for item in root.find_children("*", "Button", true, false):
		if item.text == caption:
			return item
	return null

func _press_key(code: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = code
	event.keycode = code
	get_viewport().push_input(event)

func test_main_menu_opens_and_closes_each_panel() -> void:
	var menu: Control = MAIN_MENU.instantiate()
	add_child_autofree(menu)
	_button(menu, "Новая колония").pressed.emit()
	assert_eq(menu.modal.name, &"NewColonyPanel")
	assert_false(menu.modal._start.disabled)
	var expand := _button(menu.modal, "▸ Расширенные настройки")
	expand.button_pressed = true
	var panel: Control = menu.modal
	assert_eq(panel._biome.item_count, BIOMES.PROFILES.size())
	panel._biome.select(2)
	assert_true((panel._preset as Control).is_visible_in_tree())
	panel._preset.item_selected.emit(1)
	assert_eq(panel._biome.selected, 2, "Difficulty presets preserve the chosen biome")
	assert_eq(panel._fields["initial_grid_size"].get_item_text(panel._fields["initial_grid_size"].selected), "48")
	panel._fields["countdown_seconds"].value = 30
	assert_eq(panel._preset.selected, 3)
	panel._seed.text_changed.emit("9223372036854775808")
	assert_true(panel._start.disabled)
	panel._seed.text_changed.emit("-9223372036854775808")
	assert_false(panel._start.disabled)
	_button(menu.modal, "Назад").pressed.emit()
	await get_tree().process_frame
	assert_null(menu.modal)

	_button(menu, "Настройки").pressed.emit()
	assert_eq(menu.modal.name, &"SettingsPanel")
	assert_eq(menu.modal._tabs.get_tab_count(), 4)
	menu.modal._tabs.current_tab = 2
	_button(menu.modal, SettingsManager.key_label(&"pan_up", SettingsManager.bindings)).pressed.emit()
	_press_key(KEY_ESCAPE)
	assert_eq(menu.modal._capture, &"", "First Esc only ends key capture")
	_press_key(KEY_ESCAPE)
	await get_tree().process_frame
	assert_null(menu.modal)

	_button(menu, "О проекте").pressed.emit()
	assert_eq(menu.modal.name, &"AboutDialog")
	_button(menu.modal, "Закрыть").pressed.emit()
	await get_tree().process_frame
	assert_null(menu.modal)

func test_escape_priorities_and_tactical_pause() -> void:
	var game := MAIN.instantiate()
	add_child_autofree(game)
	await get_tree().process_frame
	var hud: GameHUD = game.get_node("HUD")
	var placer: BuildingPlacer = game.get_node("World/BuildingPlacer")
	var tech_tree: Control = game.get_node("World/TechTreeOverlayLayer/TechTreePanel")
	placer._on_demolish_mode_entered()
	EventBus.tech_tree_opened.emit(true)
	_press_key(KEY_ESCAPE)
	assert_false(tech_tree.visible)
	assert_eq(placer.current_mode, BuildingPlacer.Mode.DEMOLISHING)
	_press_key(KEY_ESCAPE)
	assert_eq(placer.current_mode, BuildingPlacer.Mode.IDLE)
	assert_false(get_tree().paused, "Canceling demolition consumes Esc")

	hud.build_toolbar._category_buttons["defense"].pressed.emit()
	_press_key(KEY_ESCAPE)
	assert_false(hud.build_toolbar.shelf_panel.visible, "Esc closes the shelf before opening pause")
	assert_false(get_tree().paused)

	GameState.is_paused = true
	_press_key(KEY_ESCAPE)
	assert_true(get_tree().paused)
	assert_true(hud.pause_menu.overlay.visible)
	_press_key(KEY_3)
	_press_key(KEY_SPACE)
	assert_eq(GameState.game_speed, 1.0)
	assert_true(GameState.is_paused)
	_button(hud.pause_menu, "Настройки").pressed.emit()
	assert_eq(hud.pause_menu.modal.name, &"SettingsPanel")
	_press_key(KEY_ESCAPE)
	await get_tree().process_frame
	assert_null(hud.pause_menu.modal)
	assert_true(get_tree().paused)
	_button(hud.pause_menu, "Перезапустить колонию").pressed.emit()
	assert_eq(hud.pause_menu.modal.name, &"ConfirmDialog")
	_press_key(KEY_ESCAPE)
	await get_tree().process_frame
	assert_null(hud.pause_menu.modal)
	assert_true(get_tree().paused)
	_press_key(KEY_ESCAPE)
	assert_false(get_tree().paused)
	assert_true(GameState.is_paused, "Tactical pause survives closing the system pause")
	assert_not_null(hud.collapse_overlay.find_child("BtnMainMenu", true, false))

func test_custom_colony_config_reaches_world() -> void:
	var config := GameState.get_colony_preset(2)
	config["countdown_seconds"] = 37.0
	config["wave_interval"] = 0.5
	config["available_tech_stage"] = 3
	GameState.apply_new_game_config(config, 2026)
	var game := MAIN.instantiate()
	add_child_autofree(game)
	var world: World = game.get_node("World")
	assert_eq(world.layer_manager.initial_grid_size, 96)
	assert_false(world.threat_manager.auto_waves_enabled)
	assert_eq(world.threat_manager.countdown_seconds, 37.0)
	assert_eq(world.threat_manager._get_next_wave_interval(1), 39.0)
	assert_eq(world.threat_manager._compute_next_threat_label(12), "ХИЩНИКИ + РОЙ")
	assert_eq(GameState.available_tech_stage, 3)
	assert_gt(world.research_manager.get_all_techs().size(), 0)
	for tech: TechData in world.research_manager.get_all_techs():
		assert_true(GameState.is_tech_unlocked(tech.id))

func test_each_biome_reaches_world_and_generates_its_own_surface() -> void:
	var surfaces := {}
	for biome: StringName in BIOMES.PROFILES:
		GameState.apply_new_game_config({"biome": biome, "initial_grid_size": 48}, 2026)
		var game := MAIN.instantiate()
		add_child(game)
		await get_tree().process_frame
		var manager := game.get_node("World/LayerManager") as LayerManager
		assert_eq(manager.biome, biome)
		var decor_paths := {}
		for node in manager.get_node("CanyonRelief").find_children("*", "Sprite2D", true, false):
			var sprite := node as Sprite2D
			decor_paths[sprite.texture.resource_path.get_file().get_basename()] = true
		assert_true(decor_paths.has(BIOMES.PROFILES[biome][4]), "The main decor must be visible for %s" % biome)
		var surface := manager.get_layer_data(0).tile_map_layer
		assert_true(surface.get_used_rect().has_point(Vector2i.ZERO))
		assert_true(surface.get_cell_source_id(Vector2i.ZERO) >= 0)
		var layout := surface.get_used_cells()
		layout.sort()
		assert_false(surfaces.has(hash(layout)), "Each biome has distinct terrain for the same seed")
		surfaces[hash(layout)] = true
		if BIOMES.is_wet(biome):
			var water := manager.get_node("CanyonRelief/NaturalFloor_-2") as TileMapLayer
			var cells := water.get_used_cells_by_id(TERRAIN.SOURCE_WATER)
			assert_gt(cells.size(), 0)
			var opened := manager.create_layer(-2).tile_map_layer
			manager.set_active_layer(-2)
			assert_true(water.visible)
			for cell in cells:
				if opened.get_cell_source_id(cell) != -1:
					fail_test("A visible water tile is buildable at %s" % str(cell))
					break
		GameState.reset_for_new_game(true)
		assert_eq(GameState.new_game_config["biome"], biome)
		game.queue_free()
		await get_tree().process_frame
	GameState.apply_new_game_config({"biome": "invalid"})
	assert_eq(GameState.new_game_config["biome"], BIOMES.CANYON)
