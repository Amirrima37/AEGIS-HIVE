extends Control

const UI = preload("res://ui/menu/menu_ui.gd")

func _ready() -> void:
	UI.scrim(self)
	var body := UI.column(UI.card(self, 700, UI.T.BORDER_HIGHLIGHT))
	UI.label(body, "О проекте", 38)
	UI.label(body, "Project: Aegis-Hive   /   %s" % ProjectSettings.get_setting("application/config/version"), 23, UI.T.ACCENT_CYAN)
	UI.label(body, "Суровый изометрический градострой о мегаструктуре вокруг Белой Дыры. Возводите ярусы города-улья, поддерживайте снабжение и защищайте колонию от фауны и катаклизмов.")
	UI.label(body, "Godot %s   /   Лицензия проекта MIT" % Engine.get_version_info()["string"], 20, UI.T.TEXT_MUTED)
	UI.label(body, "Благодарности авторам Beehave, Phantom Camera, Tree Maps 2.0, TileMapDual, GUT и GDQuest godot-shaders (MIT).", 20, UI.T.TEXT_MUTED)
	UI.button(body, "Закрыть", UI.close_modal.bind(self)).grab_focus()
	UI.fade_in(self)

func handle_back(event: InputEvent) -> bool:
	if not UI.is_escape(event):
		return false
	UI.close_modal(self)
	return true
