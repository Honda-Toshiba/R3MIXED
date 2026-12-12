extends PartAbility

const HEALTH_COST_FRACTION: float = 0.5
const DAMAGE_MULTIPLIER: float = 5.0

func _init() -> void:
	ability_name = "Impatience"
	ability_icon = preload("res://assets/textures/ui/abilities/tex_ui_hud_abl_impatience.png")
	ability_description = "Suffer damage equal to 50% of your maximum health to detonate all Fodder marks. Each marked enemy takes 5 times this weapon's damage.\n30-second cooldown."
	duration = 0.0
	cooldown = 30.0

func activate() -> void:
	if not can_activate or not initialized or not is_instance_valid(player) or player.health <= 0 or not is_inside_tree():
		return
	var weapon := player.get_current_weapon()
	var combat := player.get_node_or_null("player_combat")
	if weapon == null or combat == null:
		return
	var damage := roundi(weapon.damage * player.get_weapon_damage_multiplier() * DAMAGE_MULTIPLIER)
	start_activation()
	# This cost bypasses the brief protection between incoming melee hits.
	player.health -= ceili(player.max_health * HEALTH_COST_FRACTION)
	combat.detonate_fodder_marks(damage)
