class_name WalkingEnemyData
extends EnemyData

@export_group("Attack")
@export var attack: EnemyAttackData = MeleeAttackData.new()

@export_group("Movement")
@export_range(0.0, 100.0, 0.01, "or_greater") var walk_speed: float = 3.3
## Preferred horizontal body-origin distance for melee. Zero closes to physical contact.
@export_range(0.0, 100.0, 0.01, "or_greater", "suffix:m") var stop_distance: float = 0.0
## Ranged walkers aim for this fraction of their projectile's travel distance.
@export_range(0.0, 1.0, 0.01) var ranged_distance_fraction := 0.75
## Distance either side of the preferred radius before the walker repositions.
@export_range(0.05, 4.0, 0.05, "suffix:m") var distance_tolerance := 0.4
@export_range(0.0, 100.0, 0.01, "or_greater") var repath_distance: float = 0.5

@export_group("Melee")
@export_range(0.0, 1.0, 0.01, "suffix:s") var hold_grace := 0.30
@export_range(0.0, 2.0, 0.01, "suffix:m") var hold_slack := 0.40
