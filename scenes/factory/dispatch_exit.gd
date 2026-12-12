extends StaticBody3D

func can_interact() -> bool:
	return QuestManager.is_objective_done(&"golden_oose", &"tea") and not SceneTransition.is_busy()

func interact(_player: Node) -> Node:
	if can_interact():
		RunStats.return_to_hub()
	return null
