class_name WalkingEnemy
extends Enemy

@export var walk_speed: float = 3.0
@export var stop_distance: float = 1.8
@export var repath_distance: float = 0.5

const WALK_ANIMATION: StringName = &"CharacterArmature|Walk"
const IDLE_ANIMATION: StringName = &"CharacterArmature|Idle"
const AVOIDANCE_CLEARANCE: float = 0.05

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var animator: AnimationPlayer = $"Root Scene/AnimationPlayer"
@onready var body_shape: CollisionShape3D = $CollisionShape3D

var player_body: CharacterBody3D
var awaiting_avoidance := false
var wants_to_walk := false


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
	nav_agent.velocity_computed.connect(_on_velocity_computed)

	set_physics_process(false)
	await get_tree().physics_frame

	nav_agent.target_position = player_body.global_position
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	var map := nav_agent.get_navigation_map()
	var map_ready := map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0
	var desired_velocity := Vector3.ZERO
	var to_player := player_body.global_position - global_position
	if map_ready and Vector2(to_player.x, to_player.z).length() > stop_distance:
		desired_velocity = get_chase_velocity()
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


func get_chase_velocity() -> Vector3:
	if nav_agent.target_position.distance_to(player_body.global_position) > repath_distance:
		nav_agent.target_position = player_body.global_position

	if nav_agent.is_navigation_finished():
		return Vector3.ZERO

	var next_point: Vector3 = nav_agent.get_next_path_position()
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
	to_player.y = 0.0
	if to_player.length() <= stop_distance:
		# Make room for nearby walkers without letting them push us into the player.
		var inward := to_player.normalized()
		safe_velocity -= inward * maxf(safe_velocity.dot(inward), 0.0)
	apply_movement(safe_velocity)


func apply_movement(horizontal_velocity: Vector3) -> void:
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
