extends Resource

@export var id: StringName
@export_multiline var text: String
## An empty destination ends the event.
@export var next_line: StringName
@export var required_flags: Dictionary[StringName, String] = {}
@export var set_flags: Dictionary[StringName, String] = {}
