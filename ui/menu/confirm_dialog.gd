extends Control

const UI = preload("res://ui/menu/menu_ui.gd")

var _message: Label
var _confirm: Button
var _action: Callable

func _ready() -> void:
	UI.scrim(self, 0.68)
	var body := UI.column(UI.card(self, 620, UI.T.BORDER_AMBER))
	_message = UI.label(body, "", 32)
	var controls := UI.row(body)
	var cancel := UI.button(controls, "Отмена", UI.close_modal.bind(self))
	_confirm = UI.button(controls, "Подтвердить", _on_confirmed, true)
	for button in [cancel, _confirm]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.grab_focus()

func configure(message: String, caption: String, action: Callable) -> void:
	_message.text = message
	_confirm.text = caption
	_action = action

func _on_confirmed() -> void:
	UI.close_modal(self)
	if _action.is_valid():
		_action.call()

func handle_back(event: InputEvent, use_game_binding := false) -> bool:
	if not (UI.is_escape(event) or (use_game_binding and UI.is_cancel(event))):
		return false
	UI.close_modal(self)
	return true
