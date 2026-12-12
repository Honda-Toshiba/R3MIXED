extends StationaryEnemy

const GooseData = preload("res://scripts/enemy/factory_goose_data.gd")
const AIM_TOLERANCE := PI / 5.0

@export_range(0.0, 1.0, 0.01) var volley_offset := 0.0


@onready var goose_stats: GooseData = data as GooseData
@onready var pose: Node3D = $Pose
@onready var held_egg: MeshInstance3D = $Muzzle/HeldEgg
var windup_left := 0.0


func _ready() -> void:
	set_process_unhandled_input(false)
	if not goose_stats:
		push_error("Factory goose requires its goose data resource.")
		set_physics_process(false)
		return
	super._ready()


func set_encounter_role(role: Role, target: CharacterBody3D) -> void:
	if role == encounter_role and target == target_body:
		return
	super.set_encounter_role(role, target)
	finish_windup()
	if role == Role.ATTACK:
		# Different perches enter the volley at different beats.
		muzzle.next_shot_time = maxf(muzzle.next_shot_time,
				encounter.simulation_time + volley_offset * data.attack_interval)


func _physics_process(delta: float) -> void:
	if is_dead or not is_instance_valid(target_body) or not target_body.can_process():
		finish_windup()
		return
	var offset := target_body.global_position - global_position
	var facing := rotation.y
	if Vector2(offset.x, offset.z).length_squared() > 0.001:
		facing = atan2(-offset.x, -offset.z)
		rotation.y = rotate_toward(rotation.y, facing, deg_to_rad(goose_stats.turn_speed) * delta)
	var aligned := absf(angle_difference(rotation.y, facing)) <= AIM_TOLERANCE
	if windup_left > 0.0:
		windup_left = maxf(0.0, windup_left - delta)
		var progress := 1.0 - windup_left / goose_stats.windup
		pose.rotation.x = sin(progress * PI) * 0.16
		held_egg.scale = Vector3.ONE * lerpf(0.45, 1.0, progress)
		if windup_left == 0.0:
			finish_windup()
			# The shared attack checks cover and player health again on release.
			muzzle.update_attack(self, target_body, stats.attack, aligned)
		return
	if not aligned or encounter.simulation_time < muzzle.next_shot_time:
		return
	if not has_clear_shot(target_body):
		muzzle.next_shot_time = encounter.simulation_time + EnemyRangedAttack.BLOCKED_RETRY
		return
	held_egg.scale = Vector3.ONE * 0.45
	held_egg.show()
	windup_left = goose_stats.windup


func finish_windup() -> void:
	windup_left = 0.0
	pose.rotation.x = 0.0
	held_egg.hide()
