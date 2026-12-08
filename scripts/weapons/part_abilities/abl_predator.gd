extends PartAbility

const CRIT_DAMAGE_MULTIPLIER: float = 2.0

var _boost_active: bool = false

func _init() -> void:
	ability_name = "Predator"
	ability_description = "Double critical damage for 5 seconds.\n10-second cooldown."
	ability_icon = preload("res://assets/textures/ui/abilities/tex_ui_hud_abl_predator.png")
	duration = 5.0
	cooldown = 10.0
	duration_ended.connect(_end_boost)

func activate() -> void:
	if not can_activate or not initialized or not is_instance_valid(player) or not is_inside_tree():
		return

	_boost_active = true
	player.crit_damage_multiplier *= CRIT_DAMAGE_MULTIPLIER
	start_activation()

func _end_boost() -> void:
	if not _boost_active:
		return
	if is_instance_valid(player):
		player.crit_damage_multiplier /= CRIT_DAMAGE_MULTIPLIER
	_boost_active = false
