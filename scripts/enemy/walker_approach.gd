class_name WalkerApproach
extends NavigationAgent3D

const GROUP := &"walker_approaches"
const GROUND := 1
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


func _ready() -> void:
	add_to_group(GROUP)


func release_position() -> void:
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
	for node in get_tree().get_nodes_in_group(GROUP):
		var other := node as WalkerApproach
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

	var chosen := choose_position(stop - INSET, previous, peers)
	outer = not chosen.is_finite()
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


func choose_position(distance: float, previous: Vector3, peers: Array[WalkerApproach]) -> Vector3:
	if distance + ARRIVAL > approach_distance:
		return Vector3.INF
	var count := clampi(floori(PI / asin(clampf((radius + 0.02) / distance, 0.001, 1.0))), 1, 16)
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
		var free := true
		for peer in peers:
			if not peer.destination.is_finite():
				continue
			var occupied := peer.destination - peer.center
			if flat(offset - occupied).length() < radius + peer.radius + 0.04:
				free = false
				break
		if free and usable(point):
			best = point
			best_cost = cost
	return best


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
