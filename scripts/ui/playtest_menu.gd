extends CanvasLayer

const MULTIPLIERS := [1, 2, 3, 5, 10]
var infinite_health := false
var damage_multiplier := 1
var _deleting := false
var _old_pause := false
var _old_mouse := Input.MOUSE_MODE_CAPTURED

func _ready() -> void:
	hide()
	if not OS.is_debug_build():
		set_process_input(false)
		return
	for value: int in MULTIPLIERS:
		%Damage.add_item("%d×" % value, value)
	%Damage.item_selected.connect(func(index: int): damage_multiplier = %Damage.get_item_id(index))
	%God.toggled.connect(_toggle_health)
	%Heal.pressed.connect(_heal)
	%Drop.pressed.connect(_drop_nearest)
	%Clear.pressed.connect(_clear)
	%DeleteSave.pressed.connect(_ask_delete)
	%CancelDelete.pressed.connect(_cancel_delete)
	%ConfirmDelete.pressed.connect(_delete_save)
	%Resume.pressed.connect(_close)
	get_tree().scene_changed.connect(_close)

func _input(event: InputEvent) -> void:
	if _deleting:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		get_viewport().set_input_as_handled()
		if visible:
			_close()
		else:
			_open()
	elif visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if %DeletePage.visible:
			_cancel_delete()
		else:
			_close()

func _open() -> void:
	if not _body() or SceneTransition.is_busy():
		return
	_old_pause = get_tree().paused
	_old_mouse = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	%Rows.show()
	%DeletePage.hide()
	%Feedback.text = ""
	%Clear.disabled = _room_targets().is_empty()
	show()
	%Resume.grab_focus()

func _close() -> void:
	if not visible:
		return
	hide()
	get_tree().paused = _old_pause
	Input.mouse_mode = _old_mouse

func _ask_delete() -> void:
	%Rows.hide()
	%DeletePage.show()
	%CancelDelete.grab_focus()


func _cancel_delete() -> void:
	%DeletePage.hide()
	%Rows.show()
	%DeleteSave.grab_focus()


func _delete_save() -> void:
	if _deleting:
		return
	_deleting = true
	%ConfirmDelete.disabled = true
	%CancelDelete.disabled = true
	var error := await RunStats.delete_playtest_save()
	_deleting = false
	%ConfirmDelete.disabled = false
	%CancelDelete.disabled = false
	if error != OK:
		_cancel_delete()
		%Feedback.text = "Reset failed: " + error_string(error)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _body() -> PlayerMovement:
	return get_tree().get_first_node_in_group(&"player") as PlayerMovement

func _toggle_health(enabled: bool) -> void:
	infinite_health = enabled
	if enabled:
		_heal()

func _heal() -> void:
	var body := _body()
	if body:
		var stats: Player = body.get_node("player_manager")
		if stats.health > 0:
			stats.health = stats.max_health
			%Feedback.text = "Health restored"

func _room_targets() -> Array[Enemy]:
	var scene := get_tree().current_scene
	var targets: Array[Enemy] = []
	if not scene:
		return targets
	var roster := scene.get_node_or_null("Enemies")
	if scene.has_method(&"playtest_room_targets"):
		return scene.playtest_room_targets()
	if roster:
		for actor in roster.get_children():
			if actor is Enemy and not actor.is_dead:
				targets.append(actor)
	return targets

func _drop_nearest() -> void:
	var body := _body()
	if not body:
		return
	var nearest: Enemy
	var best_distance := INF
	for node in get_tree().current_scene.find_children("*", "CharacterBody3D", true, false):
		var enemy := node as Enemy
		if not enemy or enemy.is_dead or not enemy.is_visible_in_tree() or enemy.is_queued_for_deletion():
			continue
		var distance := body.global_position.distance_squared_to(enemy.global_position)
		if distance < best_distance:
			nearest = enemy
			best_distance = distance
	if not nearest:
		%Feedback.text = "No living enemy nearby"
		return
	_close()
	await get_tree().physics_frame
	if is_instance_valid(nearest) and not nearest.is_dead and not nearest.is_queued_for_deletion():
		nearest.drop_weapon()

func _clear() -> void:
	var targets := _room_targets()
	_close()
	for actor in targets:
		if is_instance_valid(actor) and not actor.is_dead:
			actor.die()
