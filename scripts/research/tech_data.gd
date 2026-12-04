class_name TechData
extends Resource

@export var id: StringName = &""
@export var title: String = ""
@export var description: String = ""
@export var branch: String = "" # "energy", "defense", "infrastructure", "xenoscience"

@export_group("Costs")
@export var cost_ore: int = 0
@export var cost_materials: int = 0
@export var cost_entity_cores: int = 0
@export var ticks_required: int = 10

@export_group("Requirements")
@export var prerequisites: Array[StringName] = []
@export var min_stage: int = 5

@export_group("Effects")
@export var unlocks_building: StringName = &""
@export var effect_description: String = ""
