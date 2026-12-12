@abstract class_name PartAbility
extends Node

signal duration_ended

var initialized: bool = false
var can_activate: bool = true
var is_active: bool = false

@export var ability_name: String
@export var ability_icon: Texture2D
@export_multiline var ability_description: String = ""
@export var duration: float = 0.0
@export var cooldown: float

var player_movement: PlayerMovement
var player: Player
var _timer_tree: SceneTree
var _duration_timer: SceneTreeTimer
var _active_duration: float = 0.0
var _cooldown_timer: SceneTreeTimer
var _cooldown_duration: float = 0.0

func initialize(movement: PlayerMovement, manager: Player = null) -> void:
	player_movement = movement
	player = manager
	initialized = true

func start_activation() -> void:
	if not can_activate or not is_inside_tree():
		return
	_timer_tree = get_tree()
	can_activate = false
	is_active = true
	_active_duration = maxf(duration, 0.0)
	if _active_duration <= 0.0:
		end_duration()
		return
	_duration_timer = _timer_tree.create_timer(_active_duration, false)
	_duration_timer.timeout.connect(end_duration)

func end_duration(begin_cooldown: bool = true) -> void:
	if not is_active:
		return
	is_active = false
	if _duration_timer != null:
		if _duration_timer.timeout.is_connected(end_duration):
			_duration_timer.timeout.disconnect(end_duration)
		_duration_timer = null
	duration_ended.emit()
	if begin_cooldown:
		start_cooldown()

func start_cooldown() -> void:
	if is_active or _cooldown_timer != null:
		return
	if is_inside_tree():
		_timer_tree = get_tree()
	if not is_instance_valid(_timer_tree):
		return
	_cooldown_duration = maxf(cooldown, 0.0)
	if _cooldown_duration <= 0.0:
		_finish_cooldown()
		return
	can_activate = false
	# SceneTree timers continue while this weapon is outside the scene tree.
	_cooldown_timer = _timer_tree.create_timer(_cooldown_duration, false)
	_cooldown_timer.timeout.connect(_finish_cooldown)

func get_duration_progress() -> float:
	if not is_active or _duration_timer == null or _active_duration <= 0.0:
		return 0.0
	return clampf(_duration_timer.time_left / _active_duration, 0.0, 1.0)

func advance_cooldown_recovery(delta: float, recovery_speed: float) -> void:
	if _cooldown_timer == null:
		return
	# SceneTreeTimer already counts at normal speed, even for unequipped weapons.
	# The player applies the held weapon's extra recovery to every inventory ability.
	var extra_recovery := delta * (maxf(recovery_speed, 0.0) - 1.0)
	_cooldown_timer.time_left = maxf(_cooldown_timer.time_left - extra_recovery, 0.0)

func get_cooldown_progress() -> float:
	if is_active:
		return 0.0
	if can_activate or _cooldown_timer == null or _cooldown_duration <= 0.0:
		return 1.0
	return clampf(1.0 - _cooldown_timer.time_left / _cooldown_duration, 0.0, 1.0)

func _finish_cooldown() -> void:
	can_activate = true
	_cooldown_timer = null

func _notification(what: int) -> void:
	# Destroying an ability cleans up its effect without creating an unused cooldown.
	if what == NOTIFICATION_PREDELETE:
		end_duration(false)

@abstract func activate() -> void
