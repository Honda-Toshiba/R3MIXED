extends Node3D

signal defeated
const FIGHT_THEME := preload("res://assets/Audio/music/music_elevator.ogg")
const DIALOGUE := preload("res://dialogues/elevator_intro.dialogue")
const BALLOON := preload("res://scenes/ui/dialogue_balloon.tscn")
signal face_acknowledged
var holding_face := false
var started := false

func _ready() -> void:
	$ElevatorWreck/CollisionShape3D.shape = $Elevator/CollisionShape3D.shape
	get_viewport().size_changed.connect(_fit_boss_hud)
	_fit_boss_hud()
	$Threshold.body_entered.connect(_on_enter)
	$Elevator.phase_changed.connect(_on_phase)
	$Elevator.health_updated.connect(func(hp: int): $BossHUD/Panel/Rows/Health.value = hp)
	$Elevator.destroyed.connect(_on_destroyed)
	$BossHUD/Panel/Rows/Health.max_value = $Elevator.data.max_health

func _on_enter(body: Node3D) -> void:
	if started or not body is PlayerMovement or not QuestManager.is_objective_done(&"flush_em_out", &"CisternApproach"):
		return
	started = true
	Music.fade_out(0.0)
	_intro.call_deferred(body)

func _intro(body: PlayerMovement) -> void:
	var gameplay := get_viewport().get_camera_3d()
	# WeaponCamera shares the main World3D and renders layer 2 on its own.
	# Keep the live rig in its hierarchy so animation method tracks still resolve.
	var capsule_visual: MeshInstance3D = body.get_node("MeshInstance3D")
	var was_visible := capsule_visual.visible
	capsule_visual.hide()
	var hidden_layers: Array[CanvasLayer] = []
	var original_process := body.process_mode
	body.process_mode = Node.PROCESS_MODE_DISABLED
	body.controls_locked = true
	body.velocity = Vector3.ZERO
	body.global_transform = $PlayerStart.global_transform
	body.head.rotation.x = 0.0
	body.reset_physics_interpolation()
	for layer: CanvasLayer in body.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			layer.hide()
			hidden_layers.append(layer)
	get_node("../Gates/CisternApproach").set_open(false)
	var weapon_camera: Camera3D = body.get_node("Head/PlayerCamera/WeaponCanvas/SubViewportContainer/SubViewport/WeaponCamera")
	weapon_camera.global_transform = gameplay.global_transform
	var cam: Camera3D = $CutsceneCamera
	cam.global_transform = gameplay.global_transform
	cam.make_current()
	await _shot($ArmsShot, $ArmsMount.global_position + Vector3.DOWN * 0.42, 0.65)
	await _say("arrival")
	await _shot($FlushShot, $Discharge.global_position + Vector3.UP * 2.6, 0.75)
	$FlushAudio.play()
	for knock in 3:
		$Elevator/Crash.play()
		_flush_spray(Vector3(18.4, 0.15, knock - 1.0))
		await get_tree().create_timer(0.37, false).timeout
	$Discharge/Shutter.set_open(true)
	await get_tree().create_timer(0.75, false).timeout
	var boss := $Elevator as Enemy
	boss.show()
	boss.position = Vector3(21.6, 0.08, 0)
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tween.tween_property(boss, "position", Vector3(0, 0.08, 0), 1.35)
	tween.tween_method(_track_cab, 0.0, 1.0, 1.35)
	for i in 5:
		tween.tween_callback(_flush_spray.bind(Vector3(18.0 - i * 3.7, 0.1, 0))).set_delay(i * 0.19)
	await tween.finished
	$FlushAudio.stop()
	$Discharge/Shutter.set_open(false)
	await _shot($FaceShot, boss.global_position + Vector3.UP * 2.4, 0.85)
	if not QuestManager.is_accepted(&"mechanical_monstrosity"):
		QuestManager.advance(&"flush_em_out", &"whirring")
		QuestManager.accept(&"mechanical_monstrosity")
	holding_face = true
	$Continue.show()
	await face_acknowledged
	$Continue.hide()
	await _shot($ArmsShot, $ArmsMount.global_position + Vector3.DOWN * 0.42, 0.65)
	await _say("reaction")
	await _shot($ReturnShot, boss.global_position + Vector3.UP * 2.1, 0.48)
	capsule_visual.visible = was_visible
	gameplay.make_current()
	for layer in hidden_layers:
		layer.show()
	body.controls_locked = false
	body.process_mode = original_process
	$BossHUD.show()
	$Elevator.start(body)
	Music.play(FIGHT_THEME, -10.0, false, 0.18, true)

func _shot(marker: Marker3D, focus: Vector3, duration: float) -> void:
	var dest := marker.global_transform.looking_at(focus, Vector3.UP)
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property($CutsceneCamera, "global_transform", dest, duration)
	await tween.finished

func _track_cab(_progress: float) -> void:
	$CutsceneCamera.look_at($Elevator.global_position + Vector3.UP * 2.1)

func _flush_spray(point: Vector3) -> void:
	$Elevator._burst(to_global(point), Color(0.37, 0.81, 0.94), 1.15)

func _say(cue: String) -> void:
	var balloon := DialogueManager.show_dialogue_balloon_scene(BALLOON, DIALOGUE, cue)
	await balloon.tree_exited

func _fit_boss_hud() -> void:
	var screen := get_viewport().get_visible_rect().size
	$BossHUD/Panel.scale = Vector2.ONE * minf(screen.x / 1920.0, screen.y / 1080.0)

func _on_phase(caption: String, weak: bool) -> void:
	var status: Label = $BossHUD/Panel/Rows/Status
	status.text = caption
	status.modulate = Color(0.35, 1.0, 0.9) if weak else Color(1.0, 0.76, 0.44)

func _input(event: InputEvent) -> void:
	if holding_face and ((event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or (event.is_action_pressed("ui_accept") and not event.is_echo())):
		holding_face = false
		get_viewport().set_input_as_handled()
		face_acknowledged.emit()

func _on_destroyed() -> void:
	Music.fade_out(0.0)
	$BossHUD.hide()
	var player: PlayerMovement = get_node("../Player")
	var gameplay := get_viewport().get_camera_3d()
	var capsule: MeshInstance3D = player.get_node("MeshInstance3D")
	var capsule_visible := capsule.visible
	capsule.hide()
	var old_mode := player.process_mode
	var old_disable := player.disable_mode
	player.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	var hidden: Array[CanvasLayer] = []
	for layer: CanvasLayer in player.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			hidden.append(layer)
			layer.hide()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var cam: Camera3D = $CutsceneCamera
	cam.cull_mask = gameplay.cull_mask
	cam.global_transform = gameplay.global_transform
	cam.make_current()
	var focus: Vector3 = $Elevator.global_position + Vector3.UP * 2.4
	var toward_center := (global_position - focus).slide(Vector3.UP).normalized()
	if toward_center.is_zero_approx():
		toward_center = Vector3.LEFT
	var end := focus + toward_center * 9.0 + Vector3.UP * 2.2
	var ray := PhysicsRayQueryParameters3D.create(focus, end, 1)
	var wall := get_world_3d().direct_space_state.intersect_ray(ray)
	if not wall.is_empty():
		end = wall.position + wall.normal * 0.3
	var shot := Transform3D(Basis.IDENTITY, end).looking_at(focus, Vector3.UP)
	var pan := create_tween().set_trans(Tween.TRANS_SINE)
	pan.tween_property(cam, "global_transform", shot, 0.55)
	await pan.finished
	for offset: Vector3 in [Vector3(-2,0.7,1), Vector3(1,2,-2), Vector3(-1,-1,-2)]:
		$Elevator._burst(focus + offset, Color.ORANGE, 1.3)
		$Elevator/Crash.play()
		await get_tree().create_timer(0.34, false).timeout
	$Elevator.explode()
	$Elevator.release_wreck()
	await get_tree().create_timer(1.55, false).timeout
	var back := create_tween().set_trans(Tween.TRANS_SINE)
	back.tween_property(cam, "global_transform", gameplay.global_transform, 0.5)
	await back.finished
	gameplay.make_current()
	for layer in hidden:
		layer.show()
	player.process_mode = old_mode
	player.disable_mode = old_disable
	capsule.visible = capsule_visible
	var level_music: LevelMusic = get_node("../LevelMusic")
	Music.play(level_music.stream, level_music.volume_db, level_music.duck_under_sounds, level_music.fade_in_time)
	defeated.emit()
	restore_exit()

func restore_exit() -> void:
	started = true
	get_node("../Gates/CisternApproach").set_open(true)
	$Exit.unlock()
