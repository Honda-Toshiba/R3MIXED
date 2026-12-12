extends Node3D

const QUEST := &"golden_oose"
const BOSS_ID := &"almighty_oose"
const TRACK := preload("res://assets/Audio/music/music_almighty_oose.ogg")
const INTRO := preload("res://dialogues/almighty_oose.dialogue")
const BALLOON := preload("res://scenes/ui/dialogue_balloon.tscn")
const CHICKEN := preload("res://scenes/prefabs/Enemies/factory_chicken.tscn")
const FLOCK_LIMIT := 4

@onready var boss = $Oose
@onready var threshold: Area3D = $Threshold
@onready var entrance = $"../SurvivalRooms/Packing/Gate"
var started := false
var in_intro := false
var master_was_muted := false
var player: PlayerMovement
var reserve: Array[WalkingEnemy] = []
var flock: Array[WalkingEnemy] = []
var remains: Array[WalkingEnemy] = []
var scheduled: Array[Node3D] = []
var dash_passages: Array[WalkingEnemy] = []
var summon_delay := 0.0

func _ready() -> void:
	set_physics_process(false)
	started = QuestManager.is_objective_done(QUEST, BOSS_ID)
	set_process(not started)
	if started:
		return
	threshold.body_entered.connect(_check_entry.unbind(1), CONNECT_DEFERRED)
	QuestManager.objective_completed.connect(_objective_completed)
	boss.health_updated.connect(func(hp: int): $BossHUD/Panel/Rows/Health.value = hp)
	boss.status_changed.connect(_status)
	boss.summon_requested.connect(_schedule_flock)
	boss.died.connect(_victory)
	$BossHUD/Panel/Rows/Health.max_value = boss.data.max_health
	$BossHUD/Panel/Rows/Health.value = boss.data.max_health
	get_viewport().size_changed.connect(_fit_hud)
	_fit_hud()

func _fit_hud() -> void:
	var screen := get_viewport().get_visible_rect().size
	$BossHUD/Panel.scale = Vector2.ONE * minf(screen.x / 1920.0, screen.y / 1080.0)

func _objective_completed(quest: QuestData, objective: QuestObjective) -> void:
	if quest.id == QUEST and objective.id == &"survive_transfer_hall":
		_check_entry.call_deferred()

func _check_entry() -> void:
	if started or not QuestManager.is_objective_done(QUEST, &"survive_transfer_hall"):
		return
	for body in threshold.get_overlapping_bodies():
		if body is PlayerMovement and body.get_node("player_manager").health > 0:
			started = true
			player = body
			_reveal()
			return

func _reveal() -> void:
	in_intro = true
	var master := AudioServer.get_bus_index(&"Master")
	master_was_muted = AudioServer.is_bus_mute(master)
	AudioServer.set_bus_mute(master, true)
	Music.fade_out(0.0)
	var mode := player.process_mode
	var layers: Array[CanvasLayer] = []
	for layer: CanvasLayer in player.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			layer.hide()
			layers.append(layer)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.velocity = Vector3.ZERO
	player._planar_velocity = Vector3.ZERO
	player.global_transform = $EntryStand.global_transform
	player.head.rotation.x = 0.0
	player.reset_physics_interpolation()
	entrance.set_open(false)
	var camera: Camera3D = $RevealCamera
	camera.look_at(global_position + Vector3.UP * 2.55)
	camera.make_current()
	boss.face(player.global_position)
	boss.show()
	boss.get_node("Pose").scale = Vector3.ONE * 0.012
	$Whirlwind.burst()
	var rise := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	rise.tween_interval(0.32)
	rise.tween_property(boss.get_node("Pose"), "scale", Vector3.ONE, 1.95)
	await rise.finished
	var balloon := DialogueManager.show_dialogue_balloon_scene(BALLOON, INTRO, "reveal")
	await balloon.tree_exited
	player.get_node("Head/PlayerCamera").make_current()
	player.process_mode = mode
	for layer in layers:
		layer.show()
	_restore_sound()
	# An editor-started Hub can reach the arena with all weapon slots empty.
	var stats: Player = player.get_node("player_manager")
	if stats.inventory.weapons.all(func(weapon): return weapon == null):
		var starter := Weapon.create_drop([preload("res://data/parts/heads/head_fish.tres")],
				[preload("res://data/parts/tails/tail_torch.tres")], [0, 0, 100, 0, 0], [0, 100, 0, 0, 0])
		stats.pickup_weapon(starter, Weapon.build_viewmodel(starter))
	$BossHUD.show()
	Music.play(TRACK, -10.0, true, 0.24, true)
	player.dash_used_up.connect(_on_player_dash)
	boss.start(player)

func _restore_sound() -> void:
	if in_intro:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), master_was_muted)
		in_intro = false

func _process(delta: float) -> void:
	# Prepare at most one detached chicken per rendered frame, even on slow frames.
	if reserve.size() + flock.size() < FLOCK_LIMIT:
		reserve.append(CHICKEN.instantiate())
	if scheduled.is_empty():
		if reserve.size() + flock.size() >= FLOCK_LIMIT:
			set_process(false)
		return
	summon_delay -= delta
	if summon_delay > 0.0 or reserve.is_empty():
		return
	var mark: Node3D = scheduled.pop_front()
	summon_delay = 0.30
	if player.global_position.distance_to(mark.global_position) < 2.8:
		return
	var chick: WalkingEnemy = reserve.pop_back()
	chick.position = mark.position
	$Chickens.add_child(chick)
	chick.alert_to_player(player)
	flock.append(chick)
	chick.died.connect(_chicken_died.bind(chick), CONNECT_ONE_SHOT)
	mark.burst()

func _on_player_dash() -> void:
	if boss.phase not in [boss.Phase.AIM, boss.Phase.CHARGE]:
		return
	for chick in flock:
		if chick not in dash_passages:
			_set_dash_passage(chick, true)
			dash_passages.append(chick)
	set_physics_process(not dash_passages.is_empty())

func _set_dash_passage(chick: WalkingEnemy, enabled: bool) -> void:
	# The live chicken's bones can also block a dash through its capsule.
	var bodies: Array[Node] = [chick]
	if chick.ragdoll:
		bodies.append_array(chick.ragdoll.get_children())
	for body in bodies:
		if body is not PhysicsBody3D:
			continue
		if enabled:
			player.add_collision_exception_with(body)
			body.add_collision_exception_with(player)
		else:
			player.remove_collision_exception_with(body)
			body.remove_collision_exception_with(player)

func _physics_process(_delta: float) -> void:
	if player.dash_time_left > 0:
		return
	for i in range(dash_passages.size() - 1, -1, -1):
		var chick := dash_passages[i]
		if is_instance_valid(chick):
			var body := chick.get_node("CollisionShape3D") as CollisionShape3D
			var clearance := player.capsule.radius + (body.shape as CapsuleShape3D).radius + 0.08
			var separation := (body.global_position - player.collider.global_position).slide(Vector3.UP)
			if not chick.is_dead and separation.length_squared() < clearance * clearance:
				continue
			_set_dash_passage(chick, false)
		dash_passages.remove_at(i)
	set_physics_process(not dash_passages.is_empty())

func _schedule_flock() -> void:
	var candidates := $Perches.get_children()
	candidates.shuffle()
	for mark: Node3D in candidates:
		if scheduled.size() + flock.size() >= FLOCK_LIMIT:
			break
		if player.global_position.distance_to(mark.global_position) < 4.0:
			continue
		if flock.any(func(chick): return chick.global_position.distance_to(mark.global_position) < 2.5):
			continue
		scheduled.append(mark)
		mark.burst()
	summon_delay = 0.55
	set_process(true)

func _chicken_died(chick: WalkingEnemy) -> void:
	flock.erase(chick)
	remains.append(chick)
	if remains.size() > FLOCK_LIMIT:
		var oldest: WalkingEnemy = remains.pop_front()
		oldest.queue_free()
	if not boss.is_dead:
		set_process(true)

func _status(caption: String, weak: bool) -> void:
	var label: Label = $BossHUD/Panel/Rows/Status
	label.text = caption
	label.modulate = Color(0.45, 1.0, 0.83) if weak else Color(1.0, 0.84, 0.4)

func _victory() -> void:
	scheduled.clear()
	set_process(false)
	$BossHUD.hide()
	$Whirlwind.global_position = boss.global_position
	$Whirlwind.burst()
	for chick in flock:
		chick.queue_free()
	flock.clear()
	entrance.set_open(true)
	QuestManager.report_event(&"defeated:almighty_oose")
	var music: LevelMusic = $"../LevelMusic"
	Music.play(music.stream, music.volume_db, music.duck_under_sounds, music.fade_in_time)

func _exit_tree() -> void:
	_restore_sound()
	for chick in reserve:
		chick.free()
	reserve.clear()
