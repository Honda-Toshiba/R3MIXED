extends Control

const DAMAGE_NUMBER := preload("res://scenes/ui/damage_number.tscn")

@export var combat: Node

func _ready() -> void:
	combat.connect(&"damage_dealt", _show_damage)

func _show_damage(amount: int) -> void:
	var number := DAMAGE_NUMBER.instantiate()
	add_child(number)
	number.launch(amount, size * 0.5)
