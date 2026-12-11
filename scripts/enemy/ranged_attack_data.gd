class_name RangedAttackData
extends EnemyAttackData

## The root must be an EnemyProjectile with its own CollisionShape3D and visual.
@export var projectile_scene: PackedScene = preload("res://scenes/prefabs/Enemies/enemy_orb.tscn")
@export_range(0.1, 150.0, 0.1, "or_greater", "suffix:m/s") var projectile_speed := 10.0


func _init() -> void:
	attack_range = 12.0
