extends PartAbility

const SPEED_MULTIPLIER: float = 2.0

@export var duration: float = 3.0
var can_activate: bool = true
var _boost_active: bool = false

func _init() -> void:
	ability_name = "Adrenaline"
	cooldown = 10.0

func activate() -> void:
	if not can_activate or not initialized or not is_instance_valid(player_movement) or not is_inside_tree():
		return

	can_activate = false
	_boost_active = true
	player_movement.SPEED *= SPEED_MULTIPLIER

	# Both timers start on activation, so the boost is part of the cooldown.
	# SceneTree timers keep running while the weapon is unequipped.
	get_tree().create_timer(duration, false).timeout.connect(_end_boost)
	get_tree().create_timer(cooldown, false).timeout.connect(_finish_cooldown)

func _end_boost() -> void:
	if not _boost_active:
		return
	if is_instance_valid(player_movement):
		player_movement.SPEED /= SPEED_MULTIPLIER
	_boost_active = false

func _finish_cooldown() -> void:
	can_activate = true

func _exit_tree() -> void:
	_end_boost()
