extends StaticBody3D

const QUEST := &"golden_oose"

func _ready() -> void:
	if QuestManager.is_objective_done(QUEST, &"tea"):
		queue_free()

func can_interact() -> bool:
	return QuestManager.is_active(QUEST) and QuestManager.is_objective_done(QUEST, &"survive_transfer_hall") and not QuestManager.is_objective_done(QUEST, &"tea")

func interact(_player: Node) -> Node:
	if can_interact():
		QuestManager.report_event(&"collected:gargle_tea")
		queue_free()
	return null
