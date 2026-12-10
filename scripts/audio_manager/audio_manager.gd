extends Node

const HEAVY_LANDING_SPEED := 22.0

@onready var player: Player = $"../player_manager"
@onready var light_landing: AudioStreamPlayer = $LightLanding
@onready var heavy_landing: AudioStreamPlayer = $HeavyLanding
@onready var fish_hit: AudioStreamPlayer = $FishHit
@onready var gun_hit: AudioStreamPlayer = $GunHit

func _on_player_landed(impact_speed: float) -> void:
	if impact_speed >= HEAVY_LANDING_SPEED:
		heavy_landing.play()
	else:
		# Start just before the impact in the WAV.
		light_landing.play(0.09)

func _on_damage_dealt(_amount: int, _critical: bool) -> void:
	var weapon := player.get_current_weapon()
	if weapon == null or weapon.head == null:
		return

	if weapon.head.id == &"head_gun":
		# Skip the quiet lead-in before the impact.
		gun_hit.play(0.075)
	else:
		fish_hit.play()
