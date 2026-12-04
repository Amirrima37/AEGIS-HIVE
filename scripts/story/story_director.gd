extends Node

const StoryEvent = preload("res://scripts/story/story_event.gd")
const StoryLine = preload("res://scripts/story/story_line.gd")
const StoryChoice = preload("res://scripts/story/story_choice.gd")
const DialogueView = preload("res://ui/dialogue/dialogue_view.gd")

@export var events: Array[StoryEvent] = []
@export var demo_event: StringName

@onready var _view: DialogueView = $Dialogue/DialogueView

var _catalog: Dictionary[StringName, StoryEvent] = {}
var _pending: Array[StoryEvent] = []
var _completed: Dictionary[StringName, bool] = {}
var _flags: Dictionary[StringName, String] = {}
var _active: StoryEvent
var _line: StoryLine
var _offers: Array[StoryChoice] = []
var _owns_pause := false
var _previous_focus: WeakRef

func _ready() -> void:
	set_process(false)
	for event in events:
		if event == null:
			continue
		var error := event.validation_error()
		if not error.is_empty() or _catalog.has(event.id):
			push_error("Story event '%s': %s" % [event.id, error if not error.is_empty() else "Duplicate ID."])
			continue
		_catalog[event.id] = event
	EventBus.story_event_requested.connect(request_event)
	EventBus.building_placed.connect(_on_building_placed)
	EventBus.research_completed.connect(_on_research_completed)
	_view.advance_requested.connect(_advance)
	_view.choice_requested.connect(_choose)

func request_event(id: StringName) -> void:
	var event: StoryEvent = _catalog.get(id)
	if event == null or _active == event or event in _pending or not _can_start(event):
		return
	_pending.append(event)
	set_process(true)

func get_flag(id: StringName, default_value := "") -> String:
	return _flags.get(id, default_value)

func is_completed(id: StringName) -> bool:
	return _completed.has(id)

func _process(_delta: float) -> void:
	# Start outside the signal that requested the event, after its game action has finished.
	if get_tree().paused:
		return
	while not _pending.is_empty():
		var event: StoryEvent = _pending.pop_front()
		if _can_start(event):
			_start(event)
			return
	set_process(false)

func _unhandled_key_input(event: InputEvent) -> void:
	if demo_event.is_empty() or get_tree().paused or GameState.colony_collapsed:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		request_event(demo_event)
		get_viewport().set_input_as_handled()

func _on_building_placed(building: Node2D) -> void:
	if building is Building and building.data != null:
		_dispatch(StoryEvent.Trigger.BUILDING_PLACED, building.data.id)

func _on_research_completed(tech_id: StringName) -> void:
	_dispatch(StoryEvent.Trigger.RESEARCH_COMPLETED, tech_id)

func _dispatch(trigger: StoryEvent.Trigger, value: StringName) -> void:
	for event in _catalog.values():
		if event.trigger == trigger and event.trigger_value == value:
			request_event(event.id)

func _can_start(event: StoryEvent) -> bool:
	return not GameState.colony_collapsed and (not event.once_per_colony or not is_completed(event.id)) \
		and _matches_flags(event.required_flags)

func _matches_flags(required: Dictionary[StringName, String]) -> bool:
	for id in required:
		if not _flags.has(id) or _flags[id] != required[id]:
			return false
	return true

func _start(event: StoryEvent) -> void:
	set_process(false)
	_active = event
	var focus := get_viewport().gui_get_focus_owner()
	_previous_focus = weakref(focus) if focus else null
	_owns_pause = true
	get_tree().paused = true
	_show_line(event.entry_line)
	EventBus.story_event_started.emit(event.id)

func _show_line(id: StringName) -> void:
	if id.is_empty():
		_finish()
		return
	_line = _active.lines[id]
	_offers.clear()
	for choice in _line.choices:
		if _matches_flags(choice.required_flags):
			_offers.append(choice)
	_view.present_line(_line, _offers)

func _advance() -> void:
	if _active and _offers.is_empty():
		_show_line(_line.next_line)

func _choose(index: int) -> void:
	if not _active or index < 0 or index >= _offers.size():
		return
	var choice := _offers[index]
	var event_id := _active.id
	for flag in choice.set_flags:
		_flags[flag] = choice.set_flags[flag]
	EventBus.story_choice_selected.emit(event_id, choice.id)
	_show_line(choice.next_line)

func _finish() -> void:
	var id := _active.id
	_completed[id] = true
	_active = null
	_line = null
	_offers.clear()
	_view.dismiss()
	_release_pause()
	if _previous_focus:
		var focus := _previous_focus.get_ref() as Control
		if focus and focus.is_visible_in_tree():
			focus.grab_focus()
	_previous_focus = null
	EventBus.story_event_finished.emit(id)
	set_process(not _pending.is_empty())

func _release_pause() -> void:
	if _owns_pause:
		_owns_pause = false
		get_tree().paused = false

func _exit_tree() -> void:
	_release_pause()
