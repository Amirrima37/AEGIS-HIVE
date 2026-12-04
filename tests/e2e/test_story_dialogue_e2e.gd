extends "res://tests/colony_fixture.gd"

const RIG = preload("res://data/buildings/excavation_rig.tres")

func _use_shared_scene() -> bool:
	return false

func _tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	get_viewport().push_input(event)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	get_viewport().push_input(release)

func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

func _click(control: Control) -> void:
	var position := control.get_global_transform_with_canvas() * (control.size * 0.5)
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	get_viewport().push_input(motion, true)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = position
	event.global_position = position
	event.pressed = true
	get_viewport().push_input(event, true)
	var release := event.duplicate() as InputEventMouseButton
	release.pressed = false
	get_viewport().push_input(release, true)

func test_demo_choice_arms_one_building_event_and_restores_gameplay() -> void:
	var director := main_node.get_node("StoryDirector")
	var view := director.get_node("Dialogue/DialogueView") as Control
	var line := view.find_child("LineText") as RichTextLabel
	var options := view.find_child("Choices") as VBoxContainer
	var portrait := view.find_child("Portrait") as TextureRect
	var start_ids: Array[StringName] = []
	var listener := func(id: StringName) -> void: start_ids.append(id)
	EventBus.story_event_started.connect(listener)
	GameState.is_paused = true

	_tap(KEY_F8)
	await _settle()
	assert_eq(start_ids, [&"demo_signal"] as Array[StringName])
	assert_true(get_tree().paused)
	assert_true(view.visible)
	assert_not_null(portrait.texture)
	assert_true(line.text.begins_with("Командный центр"))
	assert_gte(line.visible_characters, 0)
	assert_lt(line.visible_characters, line.get_total_character_count())
	assert_false(options.visible)
	var initial_count := line.visible_characters
	await get_tree().create_timer(0.2).timeout
	assert_gt(line.visible_characters, initial_count, "Typing advances while the colony is paused.")

	_tap(KEY_ENTER)
	assert_eq(line.visible_characters, -1, "The first press reveals the current line.")
	assert_true(line.text.begins_with("Командный центр"))
	_tap(KEY_ENTER)
	assert_true(line.text.begins_with("Похоже"))
	assert_false(options.visible)
	_tap(KEY_ENTER)
	assert_true(options.visible)
	assert_eq(options.get_child_count(), 2)
	_tap(KEY_DOWN)
	assert_eq(get_viewport().gui_get_focus_owner(), options.get_child(1))
	_tap(KEY_ENTER)
	assert_eq(director.get_flag(&"demo_beacon"), "defer")
	assert_true(line.text.begins_with("Принято"))
	_tap(KEY_ENTER)
	_tap(KEY_ENTER)
	assert_false(view.visible)
	assert_false(get_tree().paused)
	assert_true(GameState.is_paused, "Dialogue preserves the tactical pause.")

	GameState.set_game_mode(GameState.GameMode.UNLIMITED)
	assert_not_null(building_mgr.place_building(RIG, Vector2i(3, 3), 0))
	await _settle()
	assert_false(view.visible, "Declining the task does not trigger a follow-up.")

	_tap(KEY_F8)
	await _settle()
	for _press in 3:
		_tap(KEY_ENTER)
	await _settle()
	_click(options.get_child(0))
	assert_eq(director.get_flag(&"demo_beacon"), "check")
	assert_true(line.text.begins_with("Частоту передала"))
	_tap(KEY_ENTER)
	_tap(KEY_ENTER)

	hud.open_pause_menu()
	assert_not_null(building_mgr.place_building(RIG, Vector2i(6, 3), 0))
	assert_not_null(building_mgr.place_building(RIG, Vector2i(9, 3), 0))
	await _settle()
	assert_false(view.visible, "A pending story event waits for the pause menu.")
	hud.pause_menu.close()
	await _settle()
	assert_true(view.visible)
	assert_true(line.text.begins_with("Вижу новую буровую"))
	_tap(KEY_ENTER)
	_tap(KEY_ENTER)
	assert_true(director.is_completed(&"demo_signal_followup"))
	assert_not_null(building_mgr.place_building(RIG, Vector2i(12, 3), 0))
	await _settle()
	assert_eq(start_ids, [&"demo_signal", &"demo_signal", &"demo_signal_followup"] as Array[StringName])
	assert_false(get_tree().paused)
	EventBus.story_event_started.disconnect(listener)
