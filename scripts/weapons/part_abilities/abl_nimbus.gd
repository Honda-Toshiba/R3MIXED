extends PartAbility

const AIR_DASHES: int = 3

func _init() -> void:
	ability_name = "Nimbus"
	ability_icon = preload("res://assets/textures/ui/abilities/tex_ui_hud_abl_nimbus.png")
	ability_description = "For 10 seconds, dash up to 3 times in a row while airborne. Touching the ground restores all 3 dashes. Unused temporary dashes disappear when Nimbus ends.\n30-second cooldown."
	duration = 10.0
	cooldown = 30.0
	duration_ended.connect(_end_effect)

func activate() -> void:
	if not can_activate or not initialized or not is_instance_valid(player_movement) or not is_inside_tree():
		return
	if is_instance_valid(player) and player.is_dead:
		return
	player_movement.grant_air_dashes(self, AIR_DASHES)
	start_activation()

func _end_effect() -> void:
	if is_instance_valid(player_movement):
		player_movement.revoke_air_dashes(self)
