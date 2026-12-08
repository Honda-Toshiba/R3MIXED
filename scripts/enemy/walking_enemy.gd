class_name WalkingEnemy
extends Enemy

@export var walk_speed: float = 3.0
@export var stop_distance: float = 1.8
@export var repath_distance: float = 0.5

const WALK_ANIMATION: StringName = &"CharacterArmature|Walk"
const IDLE_ANIMATION: StringName = &"CharacterArmature|Idle"
const DROP_ANIMATION: StringName = &"CharacterArmature|Jump_Idle"
const AVOIDANCE_CLEARANCE: float = 0.05

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var animator: AnimationPlayer = $"Root Scene/AnimationPlayer"
@onready var body_shape: CollisionShape3D = $CollisionShape3D

var player_body: CharacterBody3D
var awaiting_avoidance := false
var wants_to_walk := false
var drop_target := Vector3.INF
var pending_drop: NavigationLink3D
var approach_left := 0.0
var retry_left := 0.0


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

	var capsule := body_shape.shape as CapsuleShape3D
	if capsule:
		var shape_scale := body_shape.global_basis.get_scale().abs()
		var offset := body_shape.global_position - global_position
		# Avoidance uses the body origin, so its radius must cover the offset capsule.
		var scaled_radius := capsule.radius * maxf(shape_scale.x, shape_scale.z)
		var horizontal_offset := Vector2(offset.x, offset.z).length()
		nav_agent.radius = scaled_radius + horizontal_offset + AVOIDANCE_CLEARANCE
		nav_agent.height = capsule.height * shape_scale.y
	nav_agent.max_speed = walk_speed
	nav_agent.avoidance_priority = 0.5
	nav_agent.velocity_computed.connect(_on_velocity_computed)
	nav_agent.link_reached.connect(_on_link_reached)
	nav_agent.set_navigation_layer_value(2, true)

	set_physics_process(false)
	await get_tree().physics_frame

	nav_agent.target_position = player_body.global_position
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if drop_target.is_finite():
		move_drop(delta)
		return
	if retry_left > 0.0:
		retry_left = maxf(0.0, retry_left - delta)
		if retry_left == 0.0:
			nav_agent.avoidance_priority = 0.5
			nav_agent.set_navigation_layer_value(2, true)
			nav_agent.target_position = player_body.global_position
	var map := nav_agent.get_navigation_map()
	var map_ready := map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0
	var desired_velocity := Vector3.ZERO
	var to_player := player_body.global_position - global_position
	if map_ready and not in_stopping_range(to_player):
		if approach_left > 0.0:
			desired_velocity = approach_drop(delta)
		else:
			desired_velocity = get_chase_velocity()
	elif approach_left > 0.0:
		cancel_drop()
	if drop_target.is_finite():
		move_drop(delta)
		return
	wants_to_walk = not desired_velocity.is_zero_approx()
	if wants_to_walk:
		look_at(global_position + desired_velocity, Vector3.UP)

	if not is_on_floor():
		velocity += get_gravity() * delta
	else:
		velocity.y = 0.0

	awaiting_avoidance = map_ready and nav_agent.avoidance_enabled
	if awaiting_avoidance:
		nav_agent.velocity = desired_velocity
	else:
		apply_movement(desired_velocity)


func in_stopping_range(to_player: Vector3) -> bool:
	return Vector2(to_player.x, to_player.z).length() <= stop_distance and to_player.y >= -0.1


func _on_link_reached(details: Dictionary) -> void:
	var link := details.get("owner") as NavigationLink3D
	if link and link.is_in_group("ledge_drop"):
		pending_drop = link
		approach_left = 2.0


func cancel_drop() -> void:
	pending_drop = null
	approach_left = 0.0
	retry_left = 1.0
	nav_agent.set_navigation_layer_value(2, false)
	nav_agent.target_position = player_body.global_position


func approach_drop(delta: float) -> Vector3:
	approach_left -= delta
	if approach_left <= 0 or not is_instance_valid(pending_drop) or not pending_drop.enabled:
		cancel_drop()
		return Vector3.ZERO
	var generator := pending_drop.get_parent()
	var entry := pending_drop.get_global_start_position()
	var exit := pending_drop.get_global_end_position()
	var direction := (entry - global_position).slide(Vector3.UP)
	if not generator.has_method("launch_velocity") or direction.length() > nav_agent.path_desired_distance + 0.25 or nav_agent.target_position.distance_to(player_body.global_position) > repath_distance:
		cancel_drop()
		return Vector3.ZERO
	if direction.length() > 0.005:
		return (direction / delta).limit_length(walk_speed)

	var start: Vector3 = generator.ground_at(global_position, 0.2)
	var end: Vector3 = generator.ground_at(exit, 1.0)
	if is_on_floor() and start.is_finite() and end.is_finite() and absf((entry.y - start.y) - (exit.y - end.y)) < 0.1:
		var launch: Vector3 = generator.launch_velocity(body_shape, start, end, -get_gravity().y, delta, true)
		if launch.is_finite():
			velocity = launch
			drop_target = end
			pending_drop = null
			approach_left = 0.0
			look_at(global_position + launch.slide(Vector3.UP), Vector3.UP)
			return Vector3.ZERO
	cancel_drop()
	return Vector3.ZERO


func move_drop(delta: float) -> void:
	awaiting_avoidance = false
	velocity += get_gravity() * delta
	play_animation(DROP_ANIMATION)
	move_and_slide()
	if is_on_floor():
		drop_target = Vector3.INF
		nav_agent.target_position = player_body.global_position


func get_chase_velocity() -> Vector3:
	if nav_agent.target_position.distance_to(player_body.global_position) > repath_distance:
		nav_agent.target_position = player_body.global_position

	if nav_agent.is_navigation_finished():
		return Vector3.ZERO

	var next_point: Vector3 = nav_agent.get_next_path_position()
	if approach_left > 0.0:
		return Vector3.ZERO
	var direction: Vector3 = next_point - global_position
	direction.y = 0.0

	if direction.length() < 0.05:
		return Vector3.ZERO

	return direction.normalized() * walk_speed


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if not awaiting_avoidance or not is_physics_processing():
		return

	awaiting_avoidance = false
	var to_player := player_body.global_position - global_position
	if in_stopping_range(to_player):
		to_player.y = 0.0
		# Make room for nearby walkers without letting them push us into the player.
		var inward := to_player.normalized()
		safe_velocity -= inward * maxf(safe_velocity.dot(inward), 0.0)
	apply_movement(safe_velocity)


# Avoidance can steer outside the path corridor before link_reached fires.
func has_floor_ahead(motion: Vector3) -> bool:
	var ahead := body_shape.global_position + motion + motion.normalized() * 0.45
	ahead.y = global_position.y
	var ray := PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * 0.5, ahead - Vector3.UP * 0.85, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and hit.normal.y >= cos(floor_max_angle)


func apply_movement(horizontal_velocity: Vector3) -> void:
	if is_on_floor() and not horizontal_velocity.is_zero_approx():
		if not has_floor_ahead(horizontal_velocity * get_physics_process_delta_time()):
			var x := Vector3(horizontal_velocity.x, 0, 0)
			var z := Vector3(0, 0, horizontal_velocity.z)
			if x.length() > 0.05 and has_floor_ahead(x * get_physics_process_delta_time()):
				horizontal_velocity = x
			elif z.length() > 0.05 and has_floor_ahead(z * get_physics_process_delta_time()):
				horizontal_velocity = z
			else:
				horizontal_velocity = Vector3.ZERO
			if retry_left <= 0.0:
				nav_agent.avoidance_priority = 1.0
				cancel_drop()
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z
	move_and_slide()

	var movement := get_real_velocity()
	if wants_to_walk and Vector2(movement.x, movement.z).length() > 0.05:
		play_animation(WALK_ANIMATION)
	else:
		play_animation(IDLE_ANIMATION)


func play_animation(animation_name: StringName) -> void:
	if animator.current_animation != animation_name or not animator.is_playing():
		animator.play(animation_name)
