extends PartAbility

var _combat: Node
var _crit_triggered: bool = false

func _init() -> void:
	ability_name = "Rambling Addiction"
	ability_description = "For 10 seconds, landing a crit guarantees crits until the ability ends.\n20-second cooldown."
	ability_icon = preload("res://assets/textures/ui/abilities/tex_ui_hud_abl_rambling_addiction.png")
	duration = 10.0
	cooldown = 20.0
	duration_ended.connect(_end_effect)

func activate() -> void:
	if not can_activate or not initialized or not is_instance_valid(player) or not is_inside_tree():
		return
	_combat = player.get_node_or_null("player_combat")
	if not is_instance_valid(_combat):
		return

	_crit_triggered = false
	_combat.connect(&"damage_dealt", _on_damage_dealt)
	start_activation()

func _on_damage_dealt(amount: int, critical: bool) -> void:
	if not is_active or _crit_triggered or not critical or amount <= 0 or not is_instance_valid(player):
		return
	_crit_triggered = true
	player.add_guaranteed_crit_source(self)

func _end_effect() -> void:
	if is_instance_valid(_combat) and _combat.is_connected(&"damage_dealt", _on_damage_dealt):
		_combat.disconnect(&"damage_dealt", _on_damage_dealt)
	if is_instance_valid(player):
		player.remove_guaranteed_crit_source(self)
	_crit_triggered = false
