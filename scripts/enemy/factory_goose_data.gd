extends StationaryEnemyData

@export_group("Egg throw")
@export_range(0.1, 1.5, 0.05, "suffix:s") var windup := 0.45
@export_range(30.0, 720.0, 5.0, "suffix:°/s") var turn_speed := 285.0
