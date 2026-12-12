extends PartAbility

const HEAL_FRACTION: float = 0.01

var _combat: Node

func _init() -> void:
	ability_name = "Count Your Blessings"
	ability_icon = preload("res://assets/textures/ui/abilities/tex_ui_hud_abl_count_your_blessings.png")
	ability_description = "For 10 seconds, each hit on an enemy heals 1% of your maximum health.\n60-second cooldown."
	duration = 10.0
	cooldown = 60.0
	duration_ended.connect(_end_effect)

func activate() -> void:
	if not can_activate or not initialized or not is_instance_valid(player) or not is_inside_tree():
		return
	_combat = player.get_node_or_null("player_combat")
	if not is_instance_valid(_combat):
		return
	_combat.connect(&"damage_dealt", _on_damage_dealt)
	start_activation()

func _on_damage_dealt(amount: int, _critical: bool) -> void:
	if is_active and amount > 0 and is_instance_valid(player):
		player.heal(player.max_health * HEAL_FRACTION)

func _end_effect() -> void:
	if is_instance_valid(_combat) and _combat.is_connected(&"damage_dealt", _on_damage_dealt):
		_combat.disconnect(&"damage_dealt", _on_damage_dealt)
	_combat = null
