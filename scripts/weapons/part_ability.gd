@abstract class_name PartAbility
extends Node

var initialized: bool = false

@export var ability_name: String
@export var cooldown: float

var player_movement: PlayerMovement

func initialize(movement: PlayerMovement) -> void:
	player_movement = movement
	initialized = true

@abstract func activate() -> void
