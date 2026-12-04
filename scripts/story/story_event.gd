extends Resource

const Line = preload("res://scripts/story/story_line.gd")

enum Trigger { MANUAL, BUILDING_PLACED, RESEARCH_COMPLETED }

@export var id: StringName
@export var trigger: Trigger = Trigger.MANUAL
## Building or research ID for automatic triggers.
@export var trigger_value: StringName
@export var once_per_colony := true
@export var required_flags: Dictionary[StringName, String] = {}
@export var entry_line: StringName
@export var lines: Dictionary[StringName, Line] = {}

func validation_error() -> String:
	if id.is_empty() or not lines.has(entry_line) or entry_line.is_empty():
		return "Missing event ID or entry line."
	if trigger != Trigger.MANUAL and trigger_value.is_empty():
		return "An automatic trigger needs a building or research ID."
	for line_id in lines:
		var line := lines[line_id]
		if line_id.is_empty() or line == null or line.text.strip_edges().is_empty():
			return "Missing dialogue text or line ID (%s)." % line_id
		if not _has_destination(line.next_line):
			return "Unknown destination %s on line %s." % [line.next_line, line_id]
		var choice_ids: Array[StringName] = []
		for choice in line.choices:
			if choice == null or choice.id.is_empty() or choice.text.strip_edges().is_empty():
				return "Invalid choice on line %s." % line_id
			if choice.id in choice_ids or not _has_destination(choice.next_line):
				return "Duplicate choice or unknown destination for %s on line %s." % [choice.id, line_id]
			choice_ids.append(choice.id)
	return ""

func _has_destination(destination: StringName) -> bool:
	return destination.is_empty() or lines.has(destination)
