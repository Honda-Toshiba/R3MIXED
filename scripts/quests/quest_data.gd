class_name QuestData
extends Resource
## A quest's fixed information. Save one .tres per quest in res://data/quests/;
## QuestManager finds every quest in that folder on startup, so nothing else
## needs registering. Progress lives in QuestManager, not here.

## New entries are appended so existing .tres difficulty values keep their meaning.
enum Difficulty { EASY, NORMAL, HARD, DEADLY, MEDIUM }

const DIFFICULTY_NAMES: PackedStringArray = ["EASY", "NORMAL", "HARD", "DEADLY", "MEDIUM"]
## Borderlands-style colour language: green easy, white normal, orange hard, red deadly.
const DIFFICULTY_COLORS: Array[Color] = [
	Color(0.45, 0.9, 0.3),
	Color(1.0, 1.0, 1.0),
	Color(1.0, 0.6, 0.15),
	Color(1.0, 0.22, 0.2),
	Color(1.0, 0.85, 0.35),
]

## Used by code and dialogue, e.g. QuestManager.accept("flush_em_out").
@export var id: StringName = &""
@export var title: String = ""
## Who gave the quest. Shown in the quest start menu.
@export var giver: String = ""
@export var difficulty: Difficulty = Difficulty.NORMAL
@export_multiline var description: String = ""
@export var objectives: Array[QuestObjective] = []
## Level that the quest start menu's START button loads. Leave empty for quests
## that don't take you to another level.
@export_file("*.tscn") var level_scene: String = ""


func get_difficulty_name() -> String:
	return DIFFICULTY_NAMES[difficulty]


func get_difficulty_color() -> Color:
	return DIFFICULTY_COLORS[difficulty]


func get_objective(objective_id: StringName) -> QuestObjective:
	for objective in objectives:
		if objective.id == objective_id:
			return objective
	return null
