extends CanvasLayer

const UI = preload("res://ui/menu/menu_ui.gd")
const SETTINGS = preload("res://ui/menu/settings_panel.tscn")
const CONFIRM = preload("res://ui/menu/confirm_dialog.tscn")

var overlay: Control
var modal: Control
var _resume: Button
var _card: PanelContainer
var _previous_tactical_pause := false

func _ready() -> void:
	overlay = Control.new()
	overlay.hide()
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.scrim(overlay)
	_card = UI.card(overlay, 520, UI.T.BORDER_AMBER)
	var body := UI.column(_card)
	UI.label(body, "Колония на паузе", 38)
	_resume = UI.button(body, "Продолжить", close, true)
	UI.button(body, "Настройки", _open_modal.bind(SETTINGS))
	UI.button(body, "Перезапустить колонию", _ask.bind(
		"Начать колонию заново? Текущий прогресс будет потерян.", "Перезапустить", restart_colony
	))
	UI.button(body, "В главное меню", _ask.bind(
		"Вернуться в главное меню? Текущий прогресс будет потерян.", "В главное меню", return_to_main_menu
	))
	if not OS.has_feature("web"):
		UI.button(body, "Выход на рабочий стол", _ask.bind(
			"Завершить игру? Текущий прогресс будет потерян.", "Выход", func(): get_tree().quit()
		))

func open() -> void:
	if overlay.visible:
		return
	_previous_tactical_pause = GameState.is_paused
	get_tree().paused = true
	overlay.show()
	_resume.grab_focus()

func close() -> void:
	if not overlay.visible:
		return
	overlay.hide()
	GameState.is_paused = _previous_tactical_pause
	get_tree().paused = false

func restart_colony() -> void:
	var tree := get_tree()
	close()
	tree.paused = false
	GameState.reset_for_new_game(true)
	tree.reload_current_scene()

func return_to_main_menu() -> void:
	var tree := get_tree()
	close()
	tree.paused = false
	GameState.world_seed = GameState.DEFAULT_WORLD_SEED
	GameState.reset_for_new_game()
	tree.change_scene_to_file("res://ui/menu/main_menu.tscn")

func _open_modal(scene: PackedScene) -> void:
	_card.hide()
	modal = scene.instantiate()
	modal.tree_exited.connect(_on_modal_closed)
	overlay.add_child(modal)

func _on_modal_closed() -> void:
	modal = null
	_card.show()
	if _resume.is_inside_tree() and overlay.visible:
		_resume.grab_focus()

func _ask(message: String, caption: String, action: Callable) -> void:
	_open_modal(CONFIRM)
	modal.configure(message, caption, action)

func _input(event: InputEvent) -> void:
	if not overlay.visible:
		return
	if is_instance_valid(modal):
		if modal.handle_back(event, true):
			get_viewport().set_input_as_handled()
	elif UI.is_cancel(event):
		close()
		get_viewport().set_input_as_handled()
