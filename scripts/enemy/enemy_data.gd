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
@export_range(0.5, 100.0, 0.5, "or_greater", "suffix:m") var detection_range := 12.0
@export_range(1, 32, 1, "or_greater") var preferred_group_size := 1

@export_group("Ragdoll")
## Scales corpse reactions to steps and melee hits. At 0 the corpse falls normally but receives no contact impulse.
## 1 uses the scene's step and swing speeds. Higher values add speed and lift.
@export_range(0.0, 10.0, 0.1, "suffix:×") var ragdoll_strength: float = 1.0
