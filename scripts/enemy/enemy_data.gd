class_name EnemyData
extends Resource

@export var id: StringName = &""
@export var name: String = ""
@export var max_health: int = 100

@export var head_pool: Array[WeaponPart]
@export var tail_pool: Array[WeaponPart]
@export var odds_head: Array[int]
@export var odds_tail: Array[int]

@export_group("Awareness")
@export_range(0.5, 100.0, 0.5, "or_greater", "suffix:m") var detection_range := 14.0
## Pursue the player on detection while squads take their attack turns.
@export var chase_independently := false
@export_range(1, 32, 1, "or_greater") var preferred_group_size := 1
## Preferred distance along the approach path while another squad of this type attacks.
@export_range(0.0, 100.0, 0.25, "or_greater", "suffix:m") var waiting_distance := 7.0

@export_group("Attack")
@export_range(0, 100, 1, "or_greater") var attack_damage := 5
@export_range(0.1, 10.0, 0.05, "or_greater", "suffix:s") var attack_interval := 2.0

@export_group("Ragdoll")
## Scales corpse reactions to steps and melee hits. At 0 the corpse falls normally but receives no contact impulse.
## 1 uses the scene's step and swing speeds. Higher values add speed and lift.
@export_range(0.0, 10.0, 0.1, "suffix:×") var ragdoll_strength: float = 1.0
