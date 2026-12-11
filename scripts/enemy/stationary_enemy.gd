class_name StationaryEnemy
extends Enemy

@onready var muzzle: EnemyRangedAttack = $Muzzle
var stats: StationaryEnemyData
var target_body: CharacterBody3D


func _ready() -> void:
	stats = data as StationaryEnemyData
	if not stats or not stats.attack:
		push_error("%s requires StationaryEnemyData with a ranged attack." % name)
		set_physics_process(false)
		return
	set_physics_process(false)
	super._ready()


func can_engage() -> bool:
	return stats != null and stats.attack != null and stats.attack_damage > 0


func has_clear_shot(target: CharacterBody3D) -> bool:
	return can_engage() and muzzle.clear_shot(self, target, stats.attack)


func set_encounter_role(role: Role, target: CharacterBody3D) -> void:
	super.set_encounter_role(role, target)
	target_body = target
	set_physics_process(role == Role.ATTACK)


func _physics_process(_delta: float) -> void:
	if not is_dead and encounter_role == Role.ATTACK and is_instance_valid(target_body):
		muzzle.update_attack(self, target_body, stats.attack, true)
