@tool
class_name EnemyJumpLink
extends NavigationLink3D

const NEIGHBOR_RANGE := 6.0

var reserved_by: CharacterBody3D
var reserved_radius := 0.0
var landed_body: CharacterBody3D
var landed_radius := 0.0


func available_for(body: CharacterBody3D, radius: float) -> bool:
	if not enabled or not is_inside_tree() or is_queued_for_deletion() or not get_navigation_layer_value(2):
		return false
	if is_instance_valid(reserved_by) and reserved_by != body:
		if (reserved_by.is_inside_tree() and not reserved_by.is_queued_for_deletion()
				and reserved_by.is_physics_processing() and reserved_by.can_process()):
			return false
	if (is_instance_valid(landed_body) and landed_body != body and landed_body.is_inside_tree()
			and not (landed_body is Enemy and landed_body.is_dead)):
		var offset := landed_body.global_position - get_global_end_position()
		if absf(offset.y) < 2.0 and offset.slide(Vector3.UP).length() < radius + landed_radius:
			return false
	return true


func try_reserve(body: CharacterBody3D, radius: float) -> bool:
	if not available_for(body, radius):
		return false
	reserved_by = body
	reserved_radius = radius
	landed_body = null
	return true


func release(body: CharacterBody3D, radius := 0.0) -> void:
	if reserved_by != body:
		return
	reserved_by = null
	reserved_radius = 0.0
	if radius > 0.0:
		landed_body = body
		landed_radius = radius


func same_crossing(other: EnemyJumpLink) -> bool:
	if other == self:
		return true
	if other.get_navigation_map() != get_navigation_map() or not other.get_navigation_layer_value(2):
		return false
	var start := get_global_start_position()
	var end := get_global_end_position()
	var a := other.get_global_start_position()
	var b := other.get_global_end_position()
	if absf(a.y - start.y) > 0.15 or absf(b.y - end.y) > 0.15:
		return false
	var forward := (end - start).slide(Vector3.UP).normalized()
	if forward.dot((b - a).slide(Vector3.UP).normalized()) < 0.9:
		return false
	return short_walk(start, a) and short_walk(b, end)


func alternative(body: CharacterBody3D, radius: float) -> EnemyJumpLink:
	var best: EnemyJumpLink
	var best_distance := NEIGHBOR_RANGE
	for child in get_parent().get_children():
		var other := child as EnemyJumpLink
		if not other or other == self or not other.available_for(body, radius):
			continue
		var distance := body.global_position.distance_to(other.get_global_start_position())
		if distance < best_distance and same_crossing(other):
			best = other
			best_distance = distance
	return best


func short_walk(from: Vector3, to: Vector3) -> bool:
	if from.distance_to(to) > NEIGHBOR_RANGE:
		return false
	var path := NavigationServer3D.map_get_path(get_navigation_map(), from, to, true, 1)
	if path.is_empty() or path[0].distance_to(from) > 0.2 or path[-1].distance_to(to) > 0.2:
		return false
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length <= NEIGHBOR_RANGE + 0.5
