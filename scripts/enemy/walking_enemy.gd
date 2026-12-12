class_name WalkingEnemy
extends Enemy

const Approach = preload("res://scripts/enemy/walker_approach.gd")
const MovementData = preload("res://scripts/enemy/walking_enemy_data.gd")
const AVOIDANCE_CLEARANCE: float = 0.05
const LedgeGenerator = preload("res://scripts/environment/ledge_link_generator.gd")
const JumpLink = preload("res://scripts/environment/enemy_jump_link.gd")
const MIN_TARGET_HEIGHT := -0.1
const CLAIM_DISTANCE := 4.0
const WAIT_INTERVAL := 0.15
const WAIT_LIMIT := 2.5
const QUEUE_LIMIT := 12.0
const ROUTE_COMMITMENT := 4.0
const SEARCH_STALL_TIME := 3.0
const SEARCH_CHECK_INTERVAL := 0.25
const SEARCH_PROGRESS := 0.1

enum MovementState { CHASING, APPROACHING_JUMP, WAITING_TO_JUMP, JUMPING }

@onready var nav_agent: Approach = $NavigationAgent3D
@onready var body_shape: CollisionShape3D = $CollisionShape3D
@onready var parked_obstacle: NavigationObstacle3D = $CollisionShape3D/ParkedObstacle
@onready var animation_tree = get_node_or_null("Root Scene/AnimationTree")
@onready var melee = $"Root Scene/MeleeReach"

@onready var muzzle: EnemyRangedAttack = $"Root Scene/Muzzle"
var ranged_attack: RangedAttackData
var retreat_goal := Vector3.INF
var retreating := false
var clear_aim := false
var firing_goal := Vector3.INF
var ranged_in_position := false
var spacing_left := 0.0
var melee_reach_limit := INF
var normal_arrival := 1.0
var normal_path_tolerance := 0.5
var avoidance_configured := true
var finishing_support := false
var movement_data: MovementData
var player_body: CharacterBody3D
var awaiting_avoidance := false
var search_check_left := 0.0
var search_stall_time := 0.0
var shortest_search_path := INF
var drop_target := Vector3.INF
var state := MovementState.CHASING
var pending_drop: JumpLink
var drop_goal := Vector3.INF
var diverted := false
var floor_repath_left := 0.0
var queue_left := 0.0
var waiting_for_route := false
var approach_left := 0.0
var retry_left := 0.0

const SIDE_STEP_SPEED := 1.25
const SIDE_STEP_LIMIT := 0.85
var step_requester: WalkingEnemy
var step_player := Vector3.INF
var step_cooldown_until := 0.0
var step_revision := -1
var step_until := 0.0


func _ready() -> void:
	if animation_tree == null or body_shape.shape == null:
		set_physics_process(false)
		return

	movement_data = data as MovementData
	if movement_data == null:
		push_error("%s requires WalkingEnemyData." % name)
		set_physics_process(false)
		return

	var melee_attack := movement_data.attack as MeleeAttackData
	ranged_attack = movement_data.attack as RangedAttackData
	if melee_attack and melee.shape:
		melee_attack.configure_reach(melee)
		melee_attack.configure_reach(melee.hold_reach)
	elif not ranged_attack:
		push_error("%s needs a ranged attack or a melee attack with a reach shape." % name)
		set_physics_process(false)
		return
	normal_arrival = nav_agent.target_desired_distance
	normal_path_tolerance = nav_agent.path_desired_distance
	avoidance_configured = nav_agent.avoidance_enabled
	super._ready()
	var capsule := body_shape.shape as CapsuleShape3D
	if capsule:
		var shape_scale := body_shape.global_basis.get_scale().abs()
		var offset := body_shape.global_position - global_position
		# Avoidance uses the body origin, so its radius must cover the offset capsule.
		var scaled_radius := capsule.radius * maxf(shape_scale.x, shape_scale.z)
		var horizontal_offset := Vector2(offset.x, offset.z).length()
		nav_agent.radius = scaled_radius + horizontal_offset + AVOIDANCE_CLEARANCE
		nav_agent.height = capsule.height * shape_scale.y
		# The obstacle inherits the capsule center. Supply its world size exactly once.
		parked_obstacle.set_disable_scale(true)
		parked_obstacle.position = Vector3.DOWN * capsule.height * 0.5
		parked_obstacle.radius = scaled_radius
		parked_obstacle.height = nav_agent.height
	nav_agent.max_speed = get_movement_speed()
	nav_agent.avoidance_priority = 0.5
	nav_agent.velocity_computed.connect(_on_velocity_computed)
	nav_agent.link_reached.connect(_on_link_reached)
	nav_agent.set_navigation_layer_value(2, can_jump())

	set_physics_process(false)
	await get_tree().physics_frame
	if not is_inside_tree() or is_dead:
		return
	nav_agent.avoidance_enabled = avoidance_configured and encounter_role != Role.DORMANT
	set_physics_process(true)


func can_engage() -> bool:
	return movement_data != null and movement_data.attack_damage > 0 and (not ranged_attack or ranged_attack.projectile_scene != null)


func can_pursue() -> bool:
	return true


func has_clear_shot(target: CharacterBody3D) -> bool:
	return ranged_attack != null and data.attack_damage > 0 and muzzle.clear_shot(self, target, ranged_attack)


func encounter_navigation_layers() -> int:
	return 3 if can_jump() else 1


func encounter_spacing() -> float:
	return nav_agent.radius * 2.0 + 0.15


func can_step_aside(requester: WalkingEnemy) -> bool:
	if (encounter_role != Role.SUPPORT or is_dead or is_queued_for_deletion() or not is_on_floor()
			or state != MovementState.CHASING or is_physics_processing() or not can_process()
			or not at_support_goal() or animation_tree.state == &"Punch" or nav_agent.holding_melee
			or not has_target() or player_body != requester.player_body or encounter != requester.encounter
			or nav_agent.get_navigation_map() != requester.nav_agent.get_navigation_map()
			or step_player.is_finite() or encounter.simulation_time < step_cooldown_until):
		return false
	var turn := encounter.turns.get(data.id) as Coordinator.AttackTurn
	return turn != null and turn.challenger != encounter.membership.get(self)


func step_aside(requester: WalkingEnemy, point: Vector3) -> void:
	parked_obstacle.avoidance_enabled = false
	step_requester = requester
	step_until = requester.nav_agent.pass_ready
	step_player = player_body.global_position
	step_revision = encounter.map_revision()
	step_cooldown_until = encounter.simulation_time + 6.0
	super.set_support_goal(point)
	set_physics_process(true)


func move_aside(delta: float) -> void:
	var motion := (support_goal - global_position).slide(Vector3.UP)
	var step := motion.limit_length(SIDE_STEP_SPEED * delta)
	if (not is_instance_valid(step_requester) or step_requester.is_dead or step_requester.is_queued_for_deletion()
			or encounter.simulation_time >= step_until or not has_target()
			or (player_body.global_position - step_player).slide(Vector3.UP).length() > 0.65
			or not step_requester.nav_agent.pass_end.is_finite() or not is_on_floor()
			or motion.length() < 0.015 or step_revision != encounter.map_revision()
			or test_move(global_transform, step) or not has_floor_ahead(step)):
		step_until = 0.0
		step_requester = null
		super.set_support_goal(global_position)
		apply_movement(Vector3.ZERO)
		return
	# Keep the body orientation used for the sweep. Only the model turns to watch the player.
	apply_movement(step / delta)


# The moving agent reserves room to turn. For the last agent radius of a
# straight walk to a waiting spot, use the real swept shape if it fits.
func update_parking_mask(direction: Vector3) -> void:
	var finish := false
	if (not direction.is_zero_approx() and state == MovementState.CHASING and is_on_floor()
			and support_goal.is_finite() and (finishing_support or nav_agent.get_avoidance_mask_value(Approach.PARKED_LAYER))):
		var offset := (support_goal - global_position).slide(Vector3.UP)
		var travel := offset.length() - (nav_agent.target_desired_distance + 0.05)
		var forward := direction.normalized()
		if travel > 0.0 and travel <= nav_agent.radius and forward.dot(offset.normalized()) > 0.99:
			var sweep := forward * (travel + get_movement_speed() * get_physics_process_delta_time())
			finish = not test_move(global_transform, sweep, null, Approach.PEER_CLEARANCE)
	if finish != finishing_support:
		finishing_support = finish
		nav_agent.set_avoidance_mask_value(Approach.PARKED_LAYER, not finish)


func set_support_goal(goal: Vector3) -> void:
	# The side step becomes this waiter's spot. Don't immediately send it back.
	if step_player.is_finite():
		if (has_target() and step_revision == encounter.map_revision()
				and step_player.distance_squared_to(player_body.global_position) < 2.25):
			return
		step_player = Vector3.INF
		step_until = 0.0
		step_requester = null
	if support_goal.is_finite() and support_goal.distance_squared_to(goal) < 0.04:
		return
	update_parking_mask(Vector3.ZERO)
	parked_obstacle.avoidance_enabled = false
	super.set_support_goal(goal)
	if state == MovementState.CHASING:
		nav_agent.target_position = goal
	nav_agent.avoidance_enabled = avoidance_configured
	set_physics_process(true)


func set_encounter_role(role: Role, target: CharacterBody3D) -> void:
	if encounter_role == role and player_body == target:
		if role == Role.SEARCH and not nav_agent.target_position.is_equal_approx(last_seen_position):
			start_search_path()
		return
	step_until = 0.0
	step_requester = null
	step_player = Vector3.INF
	update_parking_mask(Vector3.ZERO)
	parked_obstacle.avoidance_enabled = false
	super.set_encounter_role(role, target)
	player_body = target
	if target and not ranged_attack:
		melee_reach_limit = melee.maximum_stop_distance(target, movement_data.attack.attack_range)
	clear_combat_distance()
	awaiting_avoidance = false
	if state != MovementState.JUMPING:
		clear_drop()
	if animation_tree.state != &"Punch":
		nav_agent.release_position()
	nav_agent.avoidance_enabled = avoidance_configured and role != Role.DORMANT
	nav_agent.set_navigation_layer_value(2, can_jump())
	if role == Role.SEARCH:
		start_search_path()
	elif role == Role.DORMANT:
		melee.cancel()
		animation_tree.change_state(&"Idle")
	elif role == Role.ATTACK and state != MovementState.JUMPING:
		nav_agent.target_position = get_target_position()
	set_physics_process(true)


func preferred_melee_distance() -> float:
	return minf(movement_data.stop_distance, melee_reach_limit)


func clear_combat_distance() -> void:
	retreating = false
	retreat_goal = Vector3.INF
	spacing_left = 0.0
	clear_aim = false
	firing_goal = Vector3.INF
	ranged_in_position = false
	nav_agent.target_desired_distance = normal_arrival
	nav_agent.path_desired_distance = normal_path_tolerance


func update_combat_distance(delta: float) -> void:
	var offset := player_body.global_position - global_position
	var horizontal := offset.slide(Vector3.UP).length()
	var desired := preferred_melee_distance()
	var distance := horizontal
	var tolerance := movement_data.distance_tolerance
	var preferred_horizontal := desired
	spacing_left -= delta
	var refresh := spacing_left <= 0.0
	if refresh:
		spacing_left = maxf(0.05, nav_agent.refresh_interval)
	if ranged_attack:
		desired = ranged_attack.attack_range * clampf(movement_data.ranged_distance_fraction, 0.0, 1.0)
		# Turning a model with a forward muzzle should not move its preferred fighting ring.
		var height_difference := muzzle.aim_point(player_body).y - muzzle.global_position.y
		distance = Vector2(horizontal, height_difference).length()
		preferred_horizontal = sqrt(maxf(0.0, desired * desired - height_difference * height_difference))
		if refresh:
			clear_aim = has_clear_shot(player_body)
			if not clear_aim and distance <= desired + tolerance:
				firing_goal = nav_agent.firing_position(player_body, preferred_horizontal, firing_goal)
			else:
				firing_goal = Vector3.INF
	var too_close := distance < desired - tolerance
	if retreating:
		too_close = distance < desired - minf(0.1, tolerance)
	var want_retreat: bool = too_close and animation_tree.state != &"Punch"
	if ranged_attack:
		want_retreat = firing_goal.is_finite() or (want_retreat and clear_aim)
	else:
		want_retreat = want_retreat and absf(offset.y) < 1.5
		if want_retreat and is_on_floor():
			# A step back uphill can put a downhill target below melee reach.
			var normal := get_floor_normal()
			var uphill_grade := normal.dot(offset.slide(Vector3.UP).normalized()) / normal.y
			var rise := (desired - horizontal) * uphill_grade
			if rise > 0.0 and offset.y - rise < MIN_TARGET_HEIGHT:
				want_retreat = false
	if want_retreat:
		if firing_goal.is_finite():
			retreat_goal = firing_goal
		elif not retreating or refresh:
			retreat_goal = nav_agent.retreat_destination(player_body.global_position, preferred_horizontal)
		if not retreating:
			nav_agent.release_position()
			nav_agent.target_desired_distance = 0.12
			nav_agent.path_desired_distance = 0.12
			nav_agent.set_navigation_layer_value(2, false)
		retreating = true
	elif retreating:
		clear_combat_distance()
		nav_agent.set_navigation_layer_value(2, can_jump())
		nav_agent.target_position = player_body.global_position
	if not ranged_attack and not retreating:
		nav_agent.update_position(player_body, player_body.global_position, preferred_melee_distance(), delta)
	ranged_in_position = ranged_attack != null and clear_aim and distance <= desired + tolerance


func start_search_path() -> void:
	search_check_left = 0.0
	search_stall_time = 0.0
	shortest_search_path = INF
	if state != MovementState.JUMPING:
		nav_agent.target_position = last_seen_position


func search_finished(delta: float, map_ready: bool) -> bool:
	if state != MovementState.CHASING or not is_on_floor() or animation_tree.state == &"Punch":
		search_stall_time = 0.0
		shortest_search_path = INF
		return false
	search_stall_time += delta
	search_check_left -= delta
	if search_check_left > 0.0:
		return false
	search_check_left = SEARCH_CHECK_INTERVAL
	if map_ready and not waiting_for_route:
		var finished := nav_agent.is_navigation_finished()
		var path := nav_agent.get_current_navigation_path()
		if not path.is_empty():
			if finished:
				# Godot also finishes at the reachable end of a partial path.
				return true
			var index := clampi(nav_agent.get_current_navigation_path_index(), 0, path.size() - 1)
			var remaining := global_position.distance_to(path[index])
			for i in range(index + 1, path.size()):
				remaining += path[i - 1].distance_to(path[i])
			if remaining <= shortest_search_path - SEARCH_PROGRESS:
				shortest_search_path = remaining
				search_stall_time = 0.0
	return search_stall_time >= SEARCH_STALL_TIME


func _physics_process(delta: float) -> void:
	if state == MovementState.JUMPING:
		move_drop(delta)
		return
	if not has_target() or encounter_role == Role.DORMANT:
		if animation_tree.state == &"Punch":
			melee.cancel()
		velocity.x = 0.0
		velocity.z = 0.0
		velocity += get_gravity() * delta
		move_and_slide()
		if is_on_floor():
			set_physics_process(false)
		return

	floor_repath_left = maxf(0.0, floor_repath_left - delta)
	if state == MovementState.CHASING and retry_left > 0.0:
		retry_left = maxf(0.0, retry_left - delta)
		if retry_left == 0.0:
			waiting_for_route = false
			nav_agent.set_navigation_layer_value(2, can_jump())
			nav_agent.target_position = get_target_position()

	var map := nav_agent.get_navigation_map()
	var map_ready := map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0
	if encounter_role == Role.SEARCH and search_finished(delta, map_ready):
		encounter.finish_search(self)
		return
	if encounter_role == Role.ATTACK and map_ready and state == MovementState.CHASING and retry_left == 0.0 and is_on_floor():
		update_combat_distance(delta)
	elif animation_tree.state != &"Punch":
		nav_agent.release_position()
	var grounded := map_ready and state == MovementState.CHASING and is_on_floor() and not waiting_for_route
	if ranged_attack:
		muzzle.update_attack(self, player_body, ranged_attack, grounded and encounter_role == Role.ATTACK)
	else:
		var desired := preferred_melee_distance()
		var distance := (player_body.global_position - global_position).slide(Vector3.UP).length()
		var within_radius := desired <= 0.0 or distance <= desired + movement_data.distance_tolerance
		var can_swing := encounter_role == Role.ATTACK and within_radius and (not retreating or at_retreat_goal())
		nav_agent.set_melee_hold(melee.update_attack(delta, grounded, can_swing))
	if encounter_role == Role.SUPPORT and step_until > 0.0:
		move_aside(delta)
		return
	if encounter_role == Role.SUPPORT and grounded and at_support_goal() and animation_tree.state != &"Punch":
		awaiting_avoidance = false
		update_parking_mask(Vector3.ZERO)
		nav_agent.avoidance_enabled = false
		if avoidance_configured and not parked_obstacle.avoidance_enabled and parked_obstacle.radius > 0.0:
			parked_obstacle.set_navigation_map(map)
			parked_obstacle.avoidance_enabled = true
		apply_movement(Vector3.ZERO)
		if animation_tree.state != &"Walk":
			set_physics_process(false)
		return
	var desired_velocity := Vector3.ZERO
	if map_ready and should_move():
		if state == MovementState.CHASING:
			if not waiting_for_route:
				desired_velocity = get_chase_velocity()
		else:
			desired_velocity = approach_drop(delta)
	elif state != MovementState.CHASING:
		cancel_drop()
	if state == MovementState.JUMPING:
		move_drop(delta)
		return
	if not desired_velocity.is_zero_approx():
		if nav_agent.pass_end.is_finite():
			face_body(nav_agent.flat(nav_agent.center - nav_agent.pass_end))
		elif (state == MovementState.APPROACHING_JUMP and is_instance_valid(pending_drop)
				and (pending_drop.get_global_start_position() - global_position).slide(Vector3.UP).length() < nav_agent.radius):
			face_body((pending_drop.get_global_end_position() - global_position).slide(Vector3.UP))
		else:
			face_body(desired_velocity)

	if not is_on_floor():
		velocity += get_gravity() * delta
	else:
		velocity.y = 0.0

	if encounter_role == Role.SUPPORT:
		update_parking_mask(desired_velocity)
	awaiting_avoidance = map_ready and nav_agent.avoidance_enabled
	if awaiting_avoidance:
		nav_agent.velocity = desired_velocity
	else:
		apply_movement(desired_velocity)


func get_target_position() -> Vector3:
	if encounter_role == Role.SEARCH:
		return last_seen_position
	if encounter_role == Role.SUPPORT:
		return support_goal if support_goal.is_finite() else global_position
	if retreating:
		return retreat_goal
	return player_body.global_position


func get_movement_speed() -> float:
	return movement_data.walk_speed


func should_move() -> bool:
	if nav_agent.holding_melee:
		return false
	if encounter_role == Role.SEARCH:
		return true
	if encounter_role == Role.SUPPORT:
		return support_goal.is_finite() and not at_support_goal()
	if state != MovementState.CHASING:
		return true
	if retreating:
		return not at_retreat_goal()
	if ranged_attack:
		return not ranged_in_position
	var in_range := in_stopping_range(get_target_position() - global_position)
	if nav_agent.destination.is_finite():
		return not nav_agent.arrived(in_range)
	return not in_range


func at_retreat_goal() -> bool:
	return (retreat_goal - global_position).slide(Vector3.UP).length() <= 0.14


func at_support_goal() -> bool:
	var offset := get_target_position() - global_position
	return absf(offset.y) < 1.3 and offset.slide(Vector3.UP).length() <= nav_agent.target_desired_distance + 0.05


func can_jump() -> bool:
	return true


func in_stopping_range(to_player: Vector3) -> bool:
	return Vector2(to_player.x, to_player.z).length() <= preferred_melee_distance() and to_player.y >= MIN_TARGET_HEIGHT


func has_target() -> bool:
	return is_instance_valid(player_body) and player_body.is_inside_tree() and not player_body.is_queued_for_deletion()


func stop_living_behavior() -> void:
	super.stop_living_behavior()
	$RagdollStep.queue_free()
	parked_obstacle.avoidance_enabled = false
	awaiting_avoidance = false
	nav_agent.avoidance_enabled = false
	nav_agent.release_position()
	nav_agent.remove_from_group(Approach.GROUP)
	clear_drop()
	body_shape.set_deferred("disabled", true)
	if animation_tree:
		animation_tree.active = false
		animation_tree.set_process(false)
		melee.cancel()


func _exit_tree() -> void:
	if is_instance_valid(nav_agent):
		nav_agent.release_position()
	if is_instance_valid(pending_drop):
		pending_drop.release(self)


func clear_drop(landed := false) -> void:
	if is_instance_valid(pending_drop):
		pending_drop.release(self, nav_agent.radius if landed else 0.0)
	pending_drop = null
	drop_target = Vector3.INF
	drop_goal = Vector3.INF
	approach_left = 0.0
	queue_left = 0.0
	waiting_for_route = false
	retry_left = 0.0
	diverted = false
	state = MovementState.CHASING


func cancel_drop(fallback := false) -> void:
	clear_drop()
	if not has_target():
		return
	if fallback:
		var goal := get_target_position()
		var path := NavigationServer3D.map_get_path(nav_agent.get_navigation_map(), global_position, goal, true, 1)
		var reachable := not path.is_empty() and path[-1].distance_to(goal) < 1.5
		waiting_for_route = not reachable
		retry_left = ROUTE_COMMITMENT if reachable else 1.0
	nav_agent.set_navigation_layer_value(2, can_jump() and not fallback)
	nav_agent.target_position = get_target_position()


func _on_link_reached(details: Dictionary) -> void:
	begin_drop(details.get("owner") as JumpLink)


func begin_drop(link: JumpLink) -> void:
	if is_dead or state != MovementState.CHASING or retry_left > 0.0 or not can_jump():
		return
	if (not is_instance_valid(link) or not link.is_inside_tree() or link.is_queued_for_deletion()
			or not link.enabled or not link.get_navigation_layer_value(2) or not link.is_in_group("ledge_drop")):
		return
	melee.cancel()
	nav_agent.release_position()
	pending_drop = link
	drop_goal = get_target_position()
	approach_left = WAIT_LIMIT
	queue_left = QUEUE_LIMIT
	claim_drop()


func claim_drop() -> void:
	if not pending_drop.try_reserve(self, nav_agent.radius):
		var other := pending_drop.alternative(self, nav_agent.radius)
		if not other or not other.try_reserve(self, nav_agent.radius):
			state = MovementState.WAITING_TO_JUMP
			retry_left = WAIT_INTERVAL
			return
		pending_drop = other
		diverted = true
	var distance := (pending_drop.get_global_start_position() - global_position).slide(Vector3.UP).length()
	approach_left = WAIT_LIMIT + distance / maxf(get_movement_speed(), 0.1)
	state = MovementState.APPROACHING_JUMP


func give_room(entry: Vector3, exit: Vector3, delta: float) -> Vector3:
	var offset := (global_position - entry).slide(Vector3.UP)
	var clearance := nav_agent.radius + maxf(pending_drop.reserved_radius, nav_agent.radius) + 0.25
	var gap := clearance - offset.length()
	if gap <= 0.01:
		return Vector3.ZERO
	var inland := (entry - exit).slide(Vector3.UP).normalized()
	var away := offset + inland * maxf(0.0, -offset.dot(inland))
	if away.is_zero_approx():
		away = inland
	return away.normalized() * minf(gap / delta, get_movement_speed())


func still_on_route(goal: Vector3) -> bool:
	var query := NavigationPathQueryParameters3D.new()
	query.map = nav_agent.get_navigation_map()
	query.navigation_layers = nav_agent.navigation_layers
	query.start_position = global_position
	query.target_position = goal
	var result := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(query, result)
	for id in result.path_owner_ids:
		if is_instance_id_valid(id):
			var link := instance_from_id(id) as JumpLink
			if link:
				return pending_drop.same_crossing(link)
	return false


func approach_drop(delta: float) -> Vector3:
	if (not can_jump() or not is_instance_valid(pending_drop)
			or not pending_drop.is_inside_tree() or pending_drop.is_queued_for_deletion()
			or not pending_drop.enabled or not pending_drop.get_navigation_layer_value(2)):
		cancel_drop()
		return Vector3.ZERO

	var entry := pending_drop.get_global_start_position()
	var exit := pending_drop.get_global_end_position()
	var goal := get_target_position()
	var moved := goal.distance_to(drop_goal)
	if moved > movement_data.repath_distance and (goal.y >= entry.y or moved > 2.0):
		if not still_on_route(goal):
			cancel_drop()
			return Vector3.ZERO
		drop_goal = goal
		if not diverted:
			nav_agent.target_position = goal
	var queued := state == MovementState.WAITING_TO_JUMP and pending_drop.reserved_by != self
	if queued and is_instance_valid(pending_drop.reserved_by):
		queue_left -= delta
		approach_left = WAIT_LIMIT
	else:
		approach_left -= delta
	if approach_left <= 0.0 or (queued and queue_left <= 0.0):
		cancel_drop(true)
		return Vector3.ZERO

	if state == MovementState.WAITING_TO_JUMP:
		retry_left = maxf(0.0, retry_left - delta)
		if queued:
			if retry_left == 0.0:
				claim_drop()
			if state == MovementState.WAITING_TO_JUMP:
				return give_room(entry, exit, delta)
			return Vector3.ZERO
		if retry_left > 0.0:
			return Vector3.ZERO
		state = MovementState.APPROACHING_JUMP
	if pending_drop.reserved_by != self:
		cancel_drop()
		return Vector3.ZERO

	var direction := (entry - global_position).slide(Vector3.UP)
	if direction.length() > LedgeGenerator.TAKEOFF_TOLERANCE:
		if diverted and direction.length() <= nav_agent.target_desired_distance + 0.25:
			diverted = false
			nav_agent.target_position = goal
		elif diverted and not nav_agent.target_position.is_equal_approx(entry):
			# Retarget after link_reached returns; the engine is still reading its path during the signal.
			nav_agent.target_position = entry
		var next_point := nav_agent.get_next_path_position()
		if diverted and not nav_agent.is_navigation_finished():
			direction = (next_point - global_position).slide(Vector3.UP)
		return (direction / delta).limit_length(get_movement_speed())

	var generator := pending_drop.get_parent()
	if not generator.has_method("launch_velocity") or not generator.has_method("floor_for_nav_point"):
		cancel_drop(true)
		return Vector3.ZERO
	var entry_floor: Vector3 = generator.floor_for_nav_point(entry)
	var start: Vector3 = generator.floor_for_nav_point(Vector3(global_position.x, entry.y, global_position.z))
	var end: Vector3 = generator.floor_for_nav_point(exit)
	if (not start.is_finite() or not entry_floor.is_finite() or not end.is_finite()
			or absf(start.y - entry_floor.y) > generator.FLOOR_TOLERANCE):
		cancel_drop(true)
		return Vector3.ZERO
	var facing := (end - start).slide(Vector3.UP).normalized()
	if -global_basis.z.normalized().dot(facing) < 0.99999:
		face_body(facing)
		return Vector3.ZERO
	if not is_on_floor():
		return Vector3.ZERO

	var launch: Vector3 = generator.launch_velocity(body_shape, start, end, -get_gravity().y, delta, true)
	if not launch.is_finite():
		var static_launch: Vector3 = generator.launch_velocity(body_shape, start, end, -get_gravity().y, delta)
		if static_launch.is_finite():
			state = MovementState.WAITING_TO_JUMP
			retry_left = WAIT_INTERVAL
		else:
			cancel_drop(true)
		return Vector3.ZERO

	velocity = launch
	drop_target = end
	state = MovementState.JUMPING
	approach_left = 0.0
	face_body(launch.slide(Vector3.UP))
	return Vector3.ZERO


func move_drop(delta: float) -> void:
	awaiting_avoidance = false
	velocity += get_gravity() * delta
	move_and_slide()
	update_motion(true, delta)
	if is_on_floor():
		clear_drop(true)
		if has_target():
			nav_agent.target_position = get_target_position()


func get_chase_velocity() -> Vector3:
	if nav_agent.destination.is_finite():
		return nav_agent.approach_velocity(get_movement_speed(), get_physics_process_delta_time())
	if nav_agent.target_position.distance_to(get_target_position()) > (0.08 if retreating else movement_data.repath_distance):
		nav_agent.target_position = get_target_position()

	if nav_agent.is_navigation_finished():
		return Vector3.ZERO

	var next_point: Vector3 = nav_agent.get_next_path_position()
	if state != MovementState.CHASING:
		return Vector3.ZERO
	if can_jump() and retry_left == 0.0 and global_position.distance_to(next_point) <= CLAIM_DISTANCE:
		var ids := nav_agent.get_current_navigation_result().path_owner_ids
		var index := nav_agent.get_current_navigation_path_index()
		if index < ids.size() and is_instance_id_valid(ids[index]):
			begin_drop(instance_from_id(ids[index]) as JumpLink)
			if state != MovementState.CHASING:
				return Vector3.ZERO
	var direction: Vector3 = next_point - global_position
	direction.y = 0.0

	if direction.length() < 0.05:
		return Vector3.ZERO

	return direction.normalized() * get_movement_speed()


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if not awaiting_avoidance or not is_physics_processing() or not has_target():
		return

	awaiting_avoidance = false
	if nav_agent.holding_melee or (encounter_role == Role.SUPPORT and at_support_goal()):
		apply_movement(Vector3.ZERO)
		return
	var to_player := get_target_position() - global_position
	if encounter_role == Role.ATTACK and not ranged_attack and not retreating and in_stopping_range(to_player):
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


# Forecast from the same 3D origin used by detects_position().
func retreat_risks_losing_player(motion: Vector3) -> bool:
	if (encounter_role != Role.SUPPORT or state != MovementState.CHASING
			or step_until > 0.0 or not support_goal.is_finite() or not has_target()):
		return false
	var offset := detector.global_position - player_body.global_position
	if offset.dot(motion) <= 0.0:
		return false
	var player_velocity := player_body.get_real_velocity()
	var predicted := offset + (motion - player_velocity) * Coordinator.UPDATE_INTERVAL
	# Keep the same 10% margin as slot planning while the player is moving away.
	var limit := data.detection_range
	if offset.dot(player_velocity) < 0.0:
		limit *= 0.9
	return predicted.length_squared() >= limit * limit and predicted.length_squared() > offset.length_squared()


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
			if state == MovementState.CHASING and floor_repath_left == 0.0:
				floor_repath_left = 0.25
				nav_agent.target_position = get_target_position()
		if retreat_risks_losing_player(horizontal_velocity):
			horizontal_velocity = Vector3.ZERO
			set_support_goal(global_position)
			encounter.request_support_review(self)
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z
	move_and_slide()
	update_motion(false, get_physics_process_delta_time())


# The model turns independently. Only rotate the offset body through clear space.
func can_turn_body(angle: float) -> bool:
	var pose := body_shape.global_transform
	var offset := pose.origin - global_position
	var radius := offset.slide(Vector3.UP).length()
	if is_zero_approx(radius):
		return true
	var samples := maxi(1, ceili(absf(angle) * radius / Approach.PEER_CLEARANCE))
	var excluded: Array[RID] = [get_rid()]
	# Check the end first so a blocked turn usually costs just one query.
	for i in range(samples, 0, -1):
		var turn := angle * float(i) / samples
		pose.origin = global_position + offset.rotated(Vector3.UP, turn)
		pose.basis = body_shape.global_basis.rotated(Vector3.UP, turn)
		if not nav_agent.can_plant_at(pose, excluded):
			return false
	return true


func face_body(direction: Vector3) -> void:
	if direction.is_zero_approx():
		return
	var angle := (-global_basis.z).signed_angle_to(direction, Vector3.UP)
	if is_zero_approx(angle) or not can_turn_body(angle):
		return
	look_at(global_position + direction.normalized(), Vector3.UP)
	animation_tree.preserve_facing()


func update_motion(airborne: bool, delta: float) -> void:
	if airborne:
		animation_tree.update_motion(get_real_velocity(), true, delta)
	else:
		var offset := Vector3.ZERO
		if has_target() and encounter_role != Role.SEARCH:
			offset = player_body.global_position - global_position
		var desired := preferred_melee_distance()
		var long_melee: bool = desired > animation_tree.face_player_distance and offset.length() <= desired + movement_data.distance_tolerance
		var aiming := encounter_role == Role.ATTACK and (ranged_attack != null or long_melee)
		animation_tree.update_motion(get_real_velocity(), false, delta, offset, nav_agent.holding_melee, encounter_role == Role.SUPPORT, aiming or is_instance_valid(step_requester))
