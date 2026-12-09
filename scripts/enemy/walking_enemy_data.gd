class_name WalkingEnemyData
extends EnemyData

@export_group("Movement")
@export_range(0.0, 100.0, 0.01, "or_greater") var walk_speed: float = 3.0
@export_range(0.0, 100.0, 0.01, "or_greater") var stop_distance: float = 1.8
@export_range(0.0, 100.0, 0.01, "or_greater") var repath_distance: float = 0.5

@export_group("Melee")
@export_range(0, 100, 1, "or_greater") var attack_damage := 5
@export_range(1.0, 10.0, 0.05, "or_greater", "suffix:s") var attack_interval := 2.0
