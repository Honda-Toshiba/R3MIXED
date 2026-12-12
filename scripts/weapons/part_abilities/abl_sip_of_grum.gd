extends PartAbility

const SPEED_MULTIPLIER: float = 2.0
const DAMAGE_MULTIPLIER: float = 0.75

var _effect_active: bool = false

func _init() -> void:
	ability_name = "Sip of Grum"
	ability_icon = preload("res://assets/textures/ui/abilities/tex_ui_hud_abl_sip_of_grum.png")
	ability_description = "Double movement and attack speed, but deal 25% less weapon damage for 7 seconds.\n10-second cooldown."
	duration = 7.0
	cooldown = 10.0
	duration_ended.connect(_end_effect)

func activate() -> void:
	if not can_activate or not initialized or not is_instance_valid(player) or not is_inside_tree():
		return

	_effect_active = true
	player.movement_speed_multiplier *= SPEED_MULTIPLIER
	player.attack_speed_multiplier *= SPEED_MULTIPLIER
	player.weapon_damage_multiplier *= DAMAGE_MULTIPLIER
	start_activation()

func _end_effect() -> void:
	if not _effect_active:
		return
	if is_instance_valid(player):
		player.movement_speed_multiplier /= SPEED_MULTIPLIER
		player.attack_speed_multiplier /= SPEED_MULTIPLIER
		player.weapon_damage_multiplier /= DAMAGE_MULTIPLIER
	_effect_active = false
