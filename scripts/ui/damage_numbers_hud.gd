extends Control

const DAMAGE_NUMBER := preload("res://scenes/ui/damage_number.tscn")

@export var combat: Node
@export var player: Player

func _ready() -> void:
	combat.connect(&"damage_dealt", _show_damage)
	player.healed.connect(_show_healing)

func _show_healing(amount: int) -> void:
	if amount <= 0:
		return
	var number := DAMAGE_NUMBER.instantiate()
	number.name = "HealingNumber"
	add_child(number)
	# Keep healing readable below damage and critical-hit callouts.
	number.launch_healing(amount, size * 0.5 + Vector2(0.0, 96.0))

func _show_damage(amount: int, critical: bool = false) -> void:
	var number := DAMAGE_NUMBER.instantiate()
	add_child(number)
	number.launch(amount, size * 0.5, critical)
	if critical:
		var callout := DAMAGE_NUMBER.instantiate()
		callout.name = "CritCallout"
		add_child(callout)
		callout.add_theme_font_size_override("font_size", 36)
		callout.add_theme_constant_override("outline_size", 4)
		callout.launch_text("CRIT!", size * 0.5 + Vector2(0.0, -96.0), true)
