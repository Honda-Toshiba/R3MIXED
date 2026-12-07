@abstract class_name PartAbility
extends Node

var initialized: bool = false
var can_activate: bool = true

@export var ability_name: String
@export var ability_icon: Texture2D
@export var cooldown: float

var player_movement: PlayerMovement
var _cooldown_timer: SceneTreeTimer
var _cooldown_duration: float = 0.0

func initialize(movement: PlayerMovement) -> void:
	player_movement = movement
	initialized = true

func start_cooldown() -> void:
	if not can_activate or not is_inside_tree():
		return
	_cooldown_duration = maxf(cooldown, 0.0)
	if _cooldown_duration <= 0.0:
		return
	can_activate = false
	# SceneTree timers continue while this weapon is outside the scene tree.
	_cooldown_timer = get_tree().create_timer(_cooldown_duration, false)
	_cooldown_timer.timeout.connect(_finish_cooldown)

func get_cooldown_progress() -> float:
	if can_activate or _cooldown_timer == null or _cooldown_duration <= 0.0:
		return 1.0
	return clampf(1.0 - _cooldown_timer.time_left / _cooldown_duration, 0.0, 1.0)

func _finish_cooldown() -> void:
	can_activate = true
	_cooldown_timer = null

@abstract func activate() -> void
