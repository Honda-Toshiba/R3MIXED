class_name WalkingEnemy
extends Enemy

@export var walk_speed: float = 3.0
@export var stop_distance: float = 1.8
@export var repath_distance: float = 0.5

const WALK_ANIMATION: StringName = &"CharacterArmature|Walk"
const IDLE_ANIMATION: StringName = &"CharacterArmature|Idle"
const LOOKAHEAD: float = 1.0
const DETOUR_RETRY: float = 0.2
const DETOUR_TIMEOUT: float = 3.0
const DETOUR_ARRIVAL: float = 0.55
const PASSING_CLEARANCE: float = 0.15

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var animator: AnimationPlayer = $"Root Scene/AnimationPlayer"
@onready var body_collider: CollisionShape3D = $CollisionShape3D
@onready var walker_cast: ShapeCast3D = $CollisionShape3D/WalkerCast
@onready var chase_arrival: float = nav_agent.target_desired_distance

var player_body: CharacterBody3D
var detour_time_left: float = 0.0
var detour_retry_left: float = 0.0
var detour_side: float = 1.0


func _ready() -> void:
	super._ready()

	player_body = get_tree().get_first_node_in_group("player") as CharacterBody3D

	if player_body == null:
		push_error("WalkingEnemy: Player not found!")
		set_physics_process(false)
		return

	if animator == null:
		push_error("WalkingEnemy: AnimationPlayer not found!")
		set_physics_process(false)
		return

	walker_cast.shape = body_collider.shape
	walker_cast.add_exception(self)

	set_physics_process(false)
	await get_tree().physics_frame

	nav_agent.target_position = player_body.global_position
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	detour_retry_left = maxf(detour_retry_left - delta, 0.0)
	if detour_time_left > 0.0:
		detour_time_left -= delta
		if detour_time_left <= 0.0:
			detour_side = -detour_side
			resume_chase()
		elif nav_agent.is_navigation_finished():
			detour_side = 1.0
			resume_chase()

	var to_player: Vector3 = player_body.global_position - global_position
	to_player.y = 0.0

	if to_player.length() <= stop_distance:
		detour_side = 1.0
		if detour_time_left > 0.0:
			resume_chase()
		stop_walking()
	else:
		chase_player(to_player.length() - stop_distance)

	if not is_on_floor():
		velocity += get_gravity() * delta
	else:
		velocity.y = 0.0

	move_and_slide()


func chase_player(distance_to_stop: float) -> void:
	if detour_time_left <= 0.0 and nav_agent.target_position.distance_to(player_body.global_position) > repath_distance:
		nav_agent.target_position = player_body.global_position

	if nav_agent.is_navigation_finished():
		stop_walking()
		return

	var next_point: Vector3 = nav_agent.get_next_path_position()
	var direction: Vector3 = next_point - global_position
	direction.y = 0.0

	if direction.length() < 0.05:
		stop_walking()
		return

	var cast_distance := minf(LOOKAHEAD, direction.length())
	if detour_time_left <= 0.0:
		cast_distance = minf(cast_distance, distance_to_stop)
	direction = direction.normalized()

	# Cover at least the movement that can happen this physics tick.
	var motion := direction * maxf(cast_distance, walk_speed * get_physics_process_delta_time())
	# Sidestep without swinging the offset capsule into another walker.
	var can_turn := detour_time_left <= 0.0 and get_blocking_walker(motion, true) == null
	var blocker := get_blocking_walker(motion) if not can_turn else null
	var speed := walk_speed
	if blocker:
		var safe_distance := motion.length() * walker_cast.get_closest_collision_safe_fraction()
		if detour_time_left <= 0.0 and detour_retry_left <= 0.0:
			detour_retry_left = DETOUR_RETRY
			if try_detour(blocker, direction):
				stop_walking()
				return
		speed = minf(speed, safe_distance / get_physics_process_delta_time())
		if speed < 0.05:
			stop_walking()
			return

	velocity.x = direction.x * speed
	velocity.z = direction.z * speed

	if can_turn:
		look_at(global_position + direction, Vector3.UP)
	play_animation(WALK_ANIMATION)


func get_blocking_walker(motion: Vector3, check_turn := false) -> CharacterBody3D:
	var original_transform := walker_cast.global_transform
	if check_turn:
		var turn := Basis.looking_at(motion, Vector3.UP) * global_basis.orthonormalized().inverse()
		walker_cast.global_transform = Transform3D(
			turn * original_transform.basis,
			global_position + turn * (original_transform.origin - global_position)
		)
		walker_cast.target_position = Vector3.ZERO
		walker_cast.force_shapecast_update()
		if walker_cast.is_colliding():
			walker_cast.global_transform = original_transform
			return walker_cast.get_collider(0) as CharacterBody3D
	walker_cast.target_position = walker_cast.to_local(walker_cast.global_position + motion)
	walker_cast.force_shapecast_update()
	if check_turn:
		walker_cast.global_transform = original_transform

	for index in range(walker_cast.get_collision_count()):
		if check_turn or walker_cast.get_collision_normal(index).dot(motion) < 0.0:
			return walker_cast.get_collider(index) as CharacterBody3D
	return null


func try_detour(blocker: CharacterBody3D, forward: Vector3) -> bool:
	var blocker_collider := blocker.get_node("CollisionShape3D") as CollisionShape3D
	var clearance := capsule_reach(body_collider) + capsule_reach(blocker_collider) + PASSING_CLEARANCE
	var right := forward.cross(Vector3.UP)
	var map := nav_agent.get_navigation_map()
	for side in [detour_side, -detour_side]:
		for anchor in [blocker.global_position + forward * PASSING_CLEARANCE, global_position]:
			if try_detour_point(map, anchor + right * float(side) * clearance):
				detour_side = side
				return true
	return false


func try_detour_point(map: RID, sample: Vector3) -> bool:
	var point := NavigationServer3D.map_get_closest_point(map, sample)
	var snap := point - sample
	if Vector2(snap.x, snap.z).length() > 0.5 or absf(snap.y) > 1.25:
		return false

	var path := NavigationServer3D.map_get_path(map, global_position, point, true, nav_agent.navigation_layers)
	if path.is_empty() or path[-1].distance_to(point) > 0.25:
		return false

	var first_step := Vector3.ZERO
	for waypoint in path:
		first_step = waypoint - global_position
		first_step.y = 0.0
		if first_step.length() > nav_agent.path_desired_distance:
			break
	if first_step.length() < 0.05 or get_blocking_walker(first_step.limit_length(LOOKAHEAD)):
		return false

	nav_agent.target_desired_distance = DETOUR_ARRIVAL
	nav_agent.target_position = point - Vector3.UP * nav_agent.path_height_offset
	detour_time_left = DETOUR_TIMEOUT
	return true


func capsule_reach(collider: CollisionShape3D) -> float:
	var capsule := collider.shape as CapsuleShape3D
	var shape_scale := collider.global_basis.get_scale().abs()
	var offset := collider.global_position - (collider.get_parent() as Node3D).global_position
	return capsule.radius * maxf(shape_scale.x, shape_scale.z) + Vector2(offset.x, offset.z).length()


func resume_chase() -> void:
	detour_time_left = 0.0
	nav_agent.target_desired_distance = chase_arrival
	nav_agent.target_position = player_body.global_position


func stop_walking() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	play_animation(IDLE_ANIMATION)


func play_animation(animation_name: StringName) -> void:
	if animator.current_animation != animation_name or not animator.is_playing():
		animator.play(animation_name)
