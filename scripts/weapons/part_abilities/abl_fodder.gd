extends PartAbility

@export_range(0.1, 120.0, 0.1, "or_greater", "suffix:s") var marker_duration: float = 30.0

var _combat: Node

func _init() -> void:
	ability_name = "Fodder"
	ability_icon = preload("res://assets/textures/ui/abilities/tex_ui_hud_abl_fodder.png")
	ability_description = "For 10 seconds, hits mark enemies for 30 seconds. Hits refresh the mark. Marked enemies take double weapon damage from weapons without a Namsa head.\n60-second cooldown."
	duration = 10.0
	cooldown = 60.0
	duration_ended.connect(_end_effect)

func activate() -> void:
	if not can_activate or not initialized or not is_instance_valid(player) or not is_inside_tree():
		return
	_combat = player.get_node_or_null("player_combat")
	if not is_instance_valid(_combat):
		return
	_combat.connect(&"enemy_hit", _on_enemy_hit)
	start_activation()

func _on_enemy_hit(enemy: Enemy, amount: int, _critical: bool) -> void:
	if is_active and amount > 0 and is_instance_valid(enemy):
		enemy.apply_fodder_mark(marker_duration)

func _end_effect() -> void:
	if is_instance_valid(_combat) and _combat.is_connected(&"enemy_hit", _on_enemy_hit):
		_combat.disconnect(&"enemy_hit", _on_enemy_hit)
	_combat = null
