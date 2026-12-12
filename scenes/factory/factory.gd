extends Node3D

const QUEST := &"golden_oose"
var _retrying := false

func _ready() -> void:
	# Starting this scene directly in the editor skips the Hub conversation.
	if not QuestManager.is_accepted(QUEST):
		QuestManager.accept(QUEST)
	# Godot does not emit scene_changed for the game's initial scene (including F6).
	QuestManager.advance(QUEST, &"factory_door")
	var checkpoint := _current_checkpoint()
	if checkpoint:
		$Player.global_transform = checkpoint.global_transform
		$Player.reset_physics_interpolation()
	$Player/player_manager.health_changed.connect(_on_health_changed)


func _current_checkpoint() -> Marker3D:
	var checkpoint: Marker3D
	for room in $SurvivalRooms.get_children():
		if not room.exit_is_open():
			break
		checkpoint = room.get_node("BeyondGate")
	return checkpoint


func _on_health_changed(hp: int, _maximum: int) -> void:
	if hp > 0 or _retrying:
		return
	_retrying = true
	for room in $SurvivalRooms.get_children():
		if not QuestManager.is_objective_done(QUEST, room.objective_id):
			QuestManager.restart_objective(QUEST, room.objective_id)
			break
	_retry.call_deferred()


func _retry() -> void:
	while SceneTransition.is_busy():
		await get_tree().process_frame
	await SceneTransition.change_scene(scene_file_path)


# The existing playtest menu asks a level for the enemies in the player's room.
func playtest_room_targets() -> Array[Enemy]:
	var targets: Array[Enemy] = []
	var player := $Player as Node3D
	for floor_node: CSGBox3D in get_tree().get_nodes_in_group(&"factory_encounter_floor"):
		if not is_ancestor_of(floor_node) or not _over_floor(player, floor_node):
			continue
		for child in $Enemies.get_children():
			var bird := child as Enemy
			if bird and not bird.is_dead and _over_floor(bird, floor_node):
				targets.append(bird)
		if floor_node.name == &"ArenaFloor":
			var boss: Enemy = $OoseEncounter/Oose
			if $OoseEncounter/BossHUD.visible and not boss.is_dead:
				targets.append(boss)
				targets.append_array($OoseEncounter.flock)
		break
	return targets


func _over_floor(body: Node3D, floor_node: CSGBox3D) -> bool:
	var point := floor_node.to_local(body.global_position).abs()
	return point.x <= floor_node.size.x * 0.5 and point.z <= floor_node.size.z * 0.5
