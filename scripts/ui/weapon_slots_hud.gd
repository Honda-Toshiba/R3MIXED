extends Control

const WeaponSlot = preload("res://scripts/ui/weapon_slot.gd")

@export var player: Player
@export_range(0.01, 1.0) var fade_duration: float = 0.25

@onready var slots: Array[WeaponSlot] = [$Slot1, $Slot2, $Slot3]
@onready var idle_timer: Timer = $IdleTimer

var _fade_tween: Tween

func _ready() -> void:
	idle_timer.timeout.connect(_fade_out)
	player.inventory.weapons_changed.connect(_refresh_weapons)
	player.inventory.weapon_added.connect(_reveal)
	player.slot_changed.connect(_select_slot)
	get_viewport().size_changed.connect(_fit_screen)
	_fit_screen()
	_refresh_weapons()
	_select_slot(player.current_slot, false)

func _refresh_weapons() -> void:
	for index in range(slots.size()):
		var weapon: Weapon = player.inventory.weapons[index] if index < player.inventory.weapons.size() else null
		slots[index].set_weapon(weapon)

func _select_slot(selected: int, animate: bool = true) -> void:
	_reveal()
	for index in range(slots.size()):
		slots[index].set_selected(index == selected, animate)

func _reveal() -> void:
	if _fade_tween != null:
		_fade_tween.kill()
	modulate.a = 1.0
	idle_timer.start()

func _fade_out() -> void:
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "modulate:a", 0.0, fade_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _fit_screen() -> void:
	# Keep the stack centered on the left and above the health HUD on small screens.
	var height := get_viewport_rect().size.y
	var available_height := maxf(height - 200.0, 1.0)
	var factor := minf(1.0, minf(height / 960.0, available_height / 524.0))
	scale = Vector2.ONE * factor
	var center_y := minf(height * 0.5, height - 180.0 - 262.0 * factor)
	position.y = center_y - 262.0
