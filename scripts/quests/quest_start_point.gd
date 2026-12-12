class_name QuestStartPoint
extends StaticBody3D
## Where a quest begins, e.g. The ZalaNPC's manhole. While the quest is active, aiming at
## it shows the interact hint, and pressing interact opens the quest start menu
## (briefing + START). A recorded finish also unlocks this entrance for replay.
## Found by the player's PlayerInteract raycast, so keep it on the Ground layer.

@export var quest: QuestData
@export var closes_after: StringName
@export var menu_scene: PackedScene = preload("res://scenes/ui/quest_start_menu.tscn")


## PlayerInteract only offers the interact hint while this is true.
func can_interact() -> bool:
	if quest == null or SceneTransition.is_busy():
		return false
	return RunStats.can_replay(quest.level_scene) or (
			QuestManager.is_active(quest.id) and not QuestManager.is_objective_done(quest.id, closes_after))


## Opens the quest start menu and returns it. The menu frees itself when closed.
func interact(_interactor: Node) -> Node:
	if not can_interact():
		return null
	var menu := menu_scene.instantiate() as QuestStartMenu
	menu.quest = quest
	menu.replay = RunStats.can_replay(quest.level_scene)
	get_tree().current_scene.add_child(menu)
	return menu
