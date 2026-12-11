class_name WalkerApproach
extends NavigationAgent3D

const GROUP := &"walker_approaches"
const GROUND := 1
const WALKER_BODY := 1 << 5
const PEER_CLEARANCE := 0.04
const INSET := 0.09
const ARRIVAL := 0.12

@export_group("Player Approach")
@export_range(0.0, 20.0, 0.25, "or_greater", "suffix:m") var approach_distance := 7.0
@export_range(0.05, 1.0, 0.05, "suffix:s") var refresh_interval := 0.2

@onready var walker: CharacterBody3D = get_parent()
@onready var collider: CollisionShape3D = walker.get_node("CollisionShape3D")

var focus: CharacterBody3D
var destination := Vector3.INF
var center := Vector3.INF
var waypoint := Vector3.INF
var axis := Vector3.ZERO
var outer := false
var turn := 0.0
var refresh_left := 0.0
var holding_melee := false
var left_melee_spot := false
var moving_priority := 0.5
var hold_created_slot := false


func _ready() -> void:
	add_to_group(GROUP)


func set_melee_hold(active: bool) -> void:
	if active == holding_melee:
		return
	holding_melee = active
	left_melee_spot = not active
	if active:
		outer = false
		moving_priority = avoidance_priority
		avoidance_priority = 1.0
		hold_created_slot = not destination.is_finite()
		if focus and center.is_finite():
			destination = Vector3(walker.global_position.x, center.y, walker.global_position.z)
			waypoint = destination
			if axis.is_zero_approx():
				axis = flat(destination - center).normalized()
	else:
		avoidance_priority = moving_priority
		if hold_created_slot:
			destination = Vector3.INF
			waypoint = Vector3.INF
			turn = 0.0
		refresh_left = 0.0


func release_position() -> void:
	set_melee_hold(false)
	left_melee_spot = false
	focus = null
	destination = Vector3.INF
	center = Vector3.INF
	waypoint = Vector3.INF
	axis = Vector3.ZERO
	outer = false
	turn = 0.0
	refresh_left = 0.0


func flat(offset: Vector3) -> Vector3:
	return offset.slide(Vector3.UP)


func update_position(target: CharacterBody3D, goal: Vector3, stop: float, delta: float) -> void:
	var origin := walker.global_position
	if holding_melee and (not focus or focus == target):
		if not destination.is_finite():
			return
		if approach_distance > 0.0 and stop > INSET + radius and flat(origin - destination).length() <= ARRIVAL:
			return
		release_position()
	if (approach_distance <= 0.0 or stop <= INSET + radius
			or flat(origin - goal).length() > approach_distance
			or absf(origin.y - goal.y) > 2.0):
		release_position()
		return
	if focus != target:
		release_position()
	refresh_left -= delta
	if refresh_left > 0.0:
		return
	refresh_left = refresh_interval

	var space := walker.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(goal + Vector3.UP * 0.1, goal - Vector3.UP * 2.0, GROUND)
	var floor_hit := space.intersect_ray(ray)
	if floor_hit.is_empty() or floor_hit.normal.y < 0.98 or absf(floor_hit.position.y - origin.y) > 0.45:
		release_position()
		return

	focus = target
	var previous := destination - center if destination.is_finite() else Vector3.ZERO
	center = floor_hit.position + Vector3.UP * path_height_offset
	var peers: Array[WalkerApproach] = []
	var actor := walker as WalkingEnemy
	# Melee walkers from different attacking types can reserve the same ring.
	for attack_turn in actor.encounter.turns.values():
		if not attack_turn.owner:
			continue
		for member in attack_turn.owner.members:
			var other := member.get_node_or_null("NavigationAgent3D") as WalkerApproach
			if not other or other == self or other.focus != target or other.get_navigation_map() != get_navigation_map():
				continue
			if not other.walker.is_physics_processing() or not other.walker.can_process() or other.walker.is_queued_for_deletion():
				continue
			peers.append(other)
			if axis.is_zero_approx() and not other.axis.is_zero_approx():
				axis = other.axis
	if peers.is_empty() and not destination.is_finite():
		return
	if axis.is_zero_approx():
		axis = flat(origin - center).normalized()
		if axis.is_zero_approx():
			axis = Vector3.RIGHT

	var chosen := choose_position(stop - INSET, previous, peers, true)
	var had_inner := destination.is_finite() and not outer
	outer = not chosen.is_finite()
	if outer and had_inner and flat(origin - center).length() <= stop + radius:
		var here := Vector3(origin.x, center.y, origin.z)
		if clear_of_reservations(here, peers) and usable(here) and can_plant_here():
			destination = here
			waypoint = here
			turn = 0.0
			return
	if outer:
		chosen = choose_position(stop + 2.0 * radius + 0.25, previous, peers)
	if not chosen.is_finite():
		destination = Vector3.INF
		waypoint = Vector3.INF
		turn = 0.0
		return
	if flat(chosen - center - previous).length() > 0.25:
		turn = 0.0
	destination = chosen
	waypoint = approach_point(stop)


func choose_position(distance: float, previous: Vector3, peers: Array[WalkerApproach], inner := false) -> Vector3:
	if distance + ARRIVAL > approach_distance:
		return Vector3.INF
	if inner and left_melee_spot:
		var from_center := flat(walker.global_position - center)
		var nearby := center + from_center.normalized() * distance
		if (not from_center.is_zero_approx() and absf(from_center.length() - distance) <= radius
				and clear_of_reservations(nearby, peers) and usable(nearby)):
			return nearby
	var count := clampi(floori(PI / asin(clampf((radius + 0.02) / distance, 0.001, 1.0))), 1, 16)
	# A planted goon can stand between the usual ring positions. Look for an
	# open angle there while keeping the same clearance between reservations.
	if inner:
		for peer in peers:
			if peer.holding_melee:
				count *= 4
				break
	var best := Vector3.INF
	var best_cost := INF
	for i in count:
		var offset := axis.rotated(Vector3.UP, TAU * i / count) * distance
		var point := center + offset
		var cost := flat(point - walker.global_position).length_squared()
		if flat(offset - previous).length() < 0.05:
			cost = -1.0
		if cost >= best_cost:
			continue
		if clear_of_reservations(point, peers) and usable(point):
			best = point
			best_cost = cost
	return best


func clear_of_reservations(point: Vector3, peers: Array[WalkerApproach]) -> bool:
	for peer in peers:
		var peer_center: Vector3
		var peer_radius := peer.radius
		if peer.holding_melee:
			peer_center = peer.walker.global_position
			var capsule := peer.collider.shape as CapsuleShape3D
			if capsule and not peer.collider.disabled:
				peer_center = peer.collider.global_position
				var scale3 := peer.collider.global_basis.get_scale().abs()
				peer_radius = capsule.radius * maxf(scale3.x, scale3.z)
		elif peer.destination.is_finite():
			peer_center = center + (peer.destination - peer.center)
		else:
			continue
		if flat(point - peer_center).length() < radius + peer_radius + PEER_CLEARANCE:
			return false
	return true


func can_plant_here() -> bool:
	var check := PhysicsShapeQueryParameters3D.new()
	check.shape = collider.shape
	check.transform = collider.global_transform
	check.collision_mask = WALKER_BODY
	check.exclude = [walker.get_rid()]
	check.margin = PEER_CLEARANCE
	return walker.get_world_3d().direct_space_state.intersect_shape(check, 1).is_empty()


func usable(point: Vector3) -> bool:
	var map := get_navigation_map()
	var projected := NavigationServer3D.map_get_closest_point(map, point)
	if projected.distance_to(point) > 0.25:
		return false
	var space := walker.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(center, point, GROUND)
	if not space.intersect_ray(ray).is_empty():
		return false
	ray.from = point + Vector3.UP * 0.15
	ray.to = point - Vector3.UP * (path_height_offset + 0.3)
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < 0.98:
		return false
	var check := PhysicsShapeQueryParameters3D.new()
	check.shape = collider.shape
	check.collision_mask = GROUND
	var pose := collider.global_transform
	var offset := collider.global_position - walker.global_position
	check.margin = flat(offset).length()
	pose.origin = hit.position + Vector3.UP * (offset.y + check.margin + 0.08)
	check.transform = pose
	if not space.intersect_shape(check, 1).is_empty():
		return false
	var path := NavigationServer3D.map_get_path(map, walker.global_position, point, true, GROUND)
	if path.is_empty() or path[-1].distance_to(point) > 0.25:
		return false
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length <= walker.global_position.distance_to(point) + 1.0


func approach_point(stop: float) -> Vector3:
	var from := flat(walker.global_position - center).normalized()
	var to := flat(destination - center).normalized()
	var angle := from.signed_angle_to(to, Vector3.UP)
	var step := deg_to_rad(18.0 if outer else 35.0)
	var ring := flat(destination - center).length() if outer else stop
	var passing_distance := minf(ring + 2.0 * radius + 0.5, approach_distance - 0.1)
	if from.is_zero_approx() or absf(angle) <= step:
		turn = 0.0
		return destination
	if turn == 0.0:
		turn = signf(angle)
	for side in [turn, -turn]:
		var point := center + from.rotated(Vector3.UP, step * side) * passing_distance
		if usable(point):
			turn = side
			return point
	return destination


func arrived(in_range: bool) -> bool:
	return (outer or in_range) and flat(destination - walker.global_position).length() <= ARRIVAL


func approach_velocity(speed: float, delta: float) -> Vector3:
	var offset := flat(waypoint - walker.global_position)
	if offset.length() <= ARRIVAL and waypoint != destination:
		refresh_left = 0.0
	return (offset / delta).limit_length(speed)


# Only active attackers ask for a retreat. Prefer the direct step away, then try
# sideways alternatives if a wall or the edge of the walkable floor cuts it short.
func retreat_destination(target: Vector3, preferred_radius: float) -> Vector3:
	var start := walker.global_position
	var away := flat(start - target)
	var distance := away.length()
	var step := preferred_radius - distance
	if step <= 0.05:
		return start
	away = away.normalized() if distance > 0.01 else walker.global_basis.z.normalized()
	var map := get_navigation_map()
	var best := start
	var best_distance := distance + 0.08
	for angle: float in [0.0, PI / 4.0, -PI / 4.0, PI / 2.0, -PI / 2.0]:
		var request := start + away.rotated(Vector3.UP, angle) * step
		var point := NavigationServer3D.map_get_closest_point(map, request + Vector3.UP * path_height_offset)
		var separation := flat(point - target).length()
		if separation <= best_distance or separation > preferred_radius + radius:
			continue
		if ground_path_clear(start, point, target, distance - 0.15):
			best = point
			best_distance = separation
			if separation >= preferred_radius - 0.15:
				break
	return best


# Pick a clear angle on the firing ring without crossing a drop or cutting through the player.
func firing_position(target: CharacterBody3D, distance: float, previous: Vector3) -> Vector3:
	var actor := walker as WalkingEnemy
	var start := walker.global_position
	var center_point := target.global_position
	var away := flat(start - center_point)
	var separation := away.length()
	var tolerance := actor.movement_data.distance_tolerance
	var muzzle_offset := actor.muzzle.global_position - start
	var map := get_navigation_map()
	var elevation := Vector3.UP * path_height_offset
	if previous.is_finite() and flat(previous - start).length() > ARRIVAL:
		var previous_radius := flat(previous - center_point).length()
		if absf(previous_radius - distance) <= tolerance and actor.muzzle.clear_shot(
				actor, target, actor.ranged_attack, previous - elevation + muzzle_offset):
			return previous

	away = away.normalized() if separation > 0.01 else walker.global_basis.z.normalized()
	var path_checks := 0
	for degrees: float in [20.0, -20.0, 35.0, -35.0, 50.0, -50.0]:
		var angle := deg_to_rad(degrees)
		var request := center_point + away.rotated(Vector3.UP, angle) * distance
		request.y = start.y + path_height_offset
		var point := NavigationServer3D.map_get_closest_point(map, request)
		if point.distance_to(request) > radius or absf(flat(point - center_point).length() - distance) > tolerance:
			continue
		var origin := point - elevation + muzzle_offset.rotated(Vector3.UP, angle)
		if not actor.muzzle.clear_shot(actor, target, actor.ranged_attack, origin):
			continue
		if ground_path_clear(start, point, center_point, minf(separation, distance) * 0.85):
			return point
		path_checks += 1
		if path_checks >= 2:
			break

	# Terrain may require a route around cover or down a ledge. Allies only require space.
	var ray := PhysicsRayQueryParameters3D.create(actor.muzzle.global_position, actor.muzzle.aim_point(target), GROUND)
	ray.hit_from_inside = true
	if not walker.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return Vector3.INF
	if separation < distance - tolerance:
		return retreat_destination(center_point, distance)
	return start


func ground_path_clear(start: Vector3, point: Vector3, target: Vector3, minimum: float) -> bool:
	# Layer 1 excludes the one-way drop links. Reject partial paths and inward detours.
	var path := NavigationServer3D.map_get_path(get_navigation_map(), start, point, true, GROUND)
	if path.is_empty() or path[-1].distance_to(point) > 0.25:
		return false
	for i in range(1, path.size()):
		var from := flat(path[i - 1] - target)
		var to := flat(path[i] - target)
		if from.is_equal_approx(to):
			continue
		if Geometry3D.get_closest_point_to_segment(Vector3.ZERO, from, to).length() < minimum:
			return false
	return true
