extends Resource

const Actor = preload("res://scripts/story/story_actor.gd")
const Choice = preload("res://scripts/story/story_choice.gd")

@export var actor: Actor
@export_multiline var text: String
## Also serves as the fallback when no choice is available.
@export var next_line: StringName
@export var choices: Array[Choice] = []
