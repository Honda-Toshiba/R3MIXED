class_name DialogueNPC
extends StaticBody3D
## An NPC the player can talk to: look at it from within reach and press "interact".
## The player's PlayerInteract node finds it with a raycast and calls interact().

## Dialogue to play (a .dialogue file).
@export var dialogue_resource: DialogueResource
## Cue in the dialogue file to start from.
@export var start_cue: String = "start"
## While talking, the player's view turns toward this point (the NPC's face).
@export var look_target: Node3D
## The dialogue box scene to show (empty = Dialogue Manager's balloon setting).
@export var balloon_scene: PackedScene


## Starts the conversation and returns the dialogue box node. The box frees
## itself when the conversation is over (listen for tree_exited).
func interact(_interactor: Node) -> Node:
	if balloon_scene == null:
		return DialogueManager.show_dialogue_balloon(dialogue_resource, start_cue, [self])
	return DialogueManager.show_dialogue_balloon_scene(balloon_scene, dialogue_resource, start_cue, [self])


## World point the player's view should turn to while talking.
func get_look_point() -> Vector3:
	return look_target.global_position if is_instance_valid(look_target) else global_position + Vector3.UP * 1.6
