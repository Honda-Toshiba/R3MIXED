extends PartAbility

const SPEED_MULTIPLIER: float = 2.0

@export var duration: float = 3.0
var _boost_active: bool = false

func _init() -> void:
	ability_name = "Adrenaline"
	ability_icon = preload("res://assets/textures/ui/abilities/tex_ui_hud_abl_adrenaline.png")
	cooldown = 10.0

func activate() -> void:
	if not can_activate or not initialized or not is_instance_valid(player_movement) or not is_inside_tree():
		return

	start_cooldown()
	_boost_active = true
	player_movement.SPEED *= SPEED_MULTIPLIER

	# The boost ends separately from the cooldown started above.
	get_tree().create_timer(duration, false).timeout.connect(_end_boost)

func _end_boost() -> void:
	if not _boost_active:
		return
	if is_instance_valid(player_movement):
		player_movement.SPEED /= SPEED_MULTIPLIER
	_boost_active = false

func _exit_tree() -> void:
	_end_boost()
