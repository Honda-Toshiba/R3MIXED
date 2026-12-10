extends Node
## Quest flags for the current play session (autoload "QuestState").
## Dialogue files read and change these directly, e.g. `if QuestState.zala_met`.
## Nothing here is saved to disk yet.

signal quest_accepted(quest_id: StringName)

## True once the player has heard Zala's first conversation.
var zala_met: bool = false

## True once the player said yes to Zala's sewer quest. The sewer entrance
## should check this (see can_enter_sewer()).
var sewer_quest_accepted: bool = false


func accept_sewer_quest() -> void:
	if sewer_quest_accepted:
		return
	sewer_quest_accepted = true
	quest_accepted.emit(&"sewer")


func can_enter_sewer() -> bool:
	return sewer_quest_accepted
