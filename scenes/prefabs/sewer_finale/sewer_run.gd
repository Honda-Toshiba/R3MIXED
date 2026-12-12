extends Node3D

const QUEST := &"flush_em_out"
var pending: Dictionary[StringName, Node] = {}
var active_room: StringName
var remaining := 0
var retrying := false

func _enter_tree() -> void:
	# Hold later rosters outside the physics world until their gate opens.
	for roster in $Enemies.get_children():
		roster.owner = null
		pending[roster.name] = roster
		$Enemies.remove_child(roster)

func _ready() -> void:
	if not QuestManager.is_accepted(QUEST):
		QuestManager.accept(QUEST) # Also allow running this scene directly.
	QuestManager.objective_completed.connect(_on_completed)
	$Player/player_manager.health_changed.connect(_on_health_changed)
	$Finale.defeated.connect(func(): QuestManager.report_event(&"defeated:elevator"))
	var checkpoint := Transform3D.IDENTITY
	for gate in $Gates.get_children():
		if QuestManager.is_objective_done(QUEST, gate.name):
			checkpoint = gate.get_node("Checkpoint").global_transform
			gate.set_open(true, true)
			pending[gate.name].free()
			pending.erase(gate.name)
		elif active_room == &"":
			_activate(gate.name)
	if checkpoint != Transform3D.IDENTITY:
		$Player.global_transform = checkpoint
		$Player.reset_physics_interpolation()
	if QuestManager.is_objective_done(&"mechanical_monstrosity", &"elevator"):
		$Finale.restore_exit()
	_finish_entry()

func _finish_entry() -> void:
	# The initial F6 scene receives no scene_changed signal. On transitions,
	# wait for PlayerState to restore carried gear before checking inventory.
	await get_tree().process_frame
	if not QuestManager.is_objective_done(QUEST, &"reach_manhole"):
		QuestManager.advance(QUEST, &"reach_manhole")
	var stats: Player = $Player/player_manager
	for weapon in stats.inventory.weapons:
		if weapon:
			return
	var starter := Weapon.create_drop([preload("res://data/parts/heads/head_fish.tres")],
			[preload("res://data/parts/tails/tail_torch.tres")], [0,0,100,0,0], [0,100,0,0,0])
	stats.pickup_weapon(starter, Weapon.build_viewmodel(starter))

func _activate(id: StringName) -> void:
	var roster: Node = pending[id]
	pending.erase(id)
	active_room = id
	remaining = roster.get_child_count()
	for enemy: Enemy in roster.get_children():
		enemy.died.connect(_on_room_death.bind(id), CONNECT_ONE_SHOT)
	$Enemies.add_child(roster)

func _on_room_death(id: StringName) -> void:
	if active_room != id:
		return
	remaining -= 1
	if remaining == 0:
		QuestManager.report_event(StringName("cleared:" + String(id)))

func _on_completed(quest: QuestData, objective: QuestObjective) -> void:
	if quest.id != QUEST or objective.id != active_room:
		return
	var gate := $Gates.get_node(NodePath(String(active_room)))
	gate.set_open(true)
	active_room = &""
	var next := gate.get_index() + 1
	if next < $Gates.get_child_count():
		_activate.call_deferred($Gates.get_child(next).name)

func _on_health_changed(hp: int, _maximum: int) -> void:
	if hp != 0 or retrying:
		return
	retrying = true
	_retry.call_deferred()

func _retry() -> void:
	while SceneTransition.is_busy():
		await get_tree().process_frame
	await SceneTransition.change_scene(scene_file_path)

func _exit_tree() -> void:
	for roster: Node in pending.values():
		roster.free()
	pending.clear()

func playtest_room_targets() -> Array[Enemy]:
	var targets: Array[Enemy] = []
	if active_room != &"":
		var roster := $Enemies.get_node(NodePath(String(active_room)))
		for actor: Enemy in roster.get_children():
			if not actor.is_dead:
				targets.append(actor)
	elif $Finale/BossHUD.visible and not $Finale/Elevator.is_dead:
		# The boss's normal death sequence also dismisses the surviving crew.
		targets.append($Finale/Elevator)
	return targets
