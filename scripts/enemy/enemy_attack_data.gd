@abstract
class_name EnemyAttackData
extends Resource

## Melee cast length or maximum projectile travel, in world metres.
@export_range(0.05, 100.0, 0.05, "or_greater", "suffix:m") var attack_range := 1.4
