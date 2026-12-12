extends Node

const DEATH_MENU := preload("res://scenes/ui/death_menu.tscn")

@export var player: Player

func _ready() -> void:
	player.died.connect(_on_died)

func _on_died() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.player_movement.controls_locked = true
	player.player_movement.velocity = Vector3.ZERO
	# Add the popup outside a physics hit callback.
	_open_menu.call_deferred()

func _open_menu() -> void:
	if is_inside_tree():
		add_child(DEATH_MENU.instantiate())
