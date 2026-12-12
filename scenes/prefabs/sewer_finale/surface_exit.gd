extends StaticBody3D

func unlock() -> void:
	show()
	collision_layer = 1

func can_interact() -> bool:
	return visible and QuestManager.is_objective_done(&"mechanical_monstrosity", &"elevator") and not SceneTransition.is_busy()

func interact(_player: Node) -> Node:
	if can_interact():
		RunStats.return_to_hub()
	return null
