extends Node

const SWITCH_MARGIN := 2.0
const SWITCH_DELAY := 0.6
const UPDATE_INTERVAL := 0.25
const SUPPORT_DISTANCE := 8.5
const QUERY_BUDGET := 3

class Squad:
	var members: Array[Enemy] = []
	var kind: StringName
	var limit: int
	var killed_members := 0
	var attacking := false
	var anchor := Vector3.INF
	var anchor_player := Vector3.INF
	var anchor_revision := -1
	var retry_after := 0.0

	func has_space() -> bool:
		return members.size() + killed_members < limit

	func accepts(enemy: Enemy) -> bool:
		return kind == enemy.data.id and limit == maxi(1, enemy.data.preferred_group_size) and has_space()

class Route:
	var start: Vector3
	var goal: Vector3
	var revision: int
	var layers: int
	var points: PackedVector3Array
	var length := INF

var recruiting: Array[Squad] = []
var alerted: Array[Squad] = []
var membership: Dictionary[Enemy, Squad] = {}
var routes: Dictionary[Enemy, Route] = {}
# The detection areas supply this small set even when a supporting walker is asleep.
var nearby: Dictionary[Enemy, bool] = {}
var player: CharacterBody3D
var owner_squad: Squad
var challenger: Squad
var challenger_since := 0.0
var simulation_time := 0.0
var next_review := 0.0
var busy := false
var budget_frame := -1
var used_queries := 0
var nav_map: RID


func detect(enemy: Enemy, body: CharacterBody3D, from_hit := false) -> void:
	if enemy.is_dead or not is_instance_valid(body) or not body.is_in_group("player"):
		return
	if player != body:
		if is_instance_valid(player):
			player.tree_exiting.disconnect(_player_left)
			_player_left()
		player = body
		nav_map = body.get_world_3d().navigation_map
		body.tree_exiting.connect(_player_left, CONNECT_ONE_SHOT)
	set_physics_process(true)
	var point := body.global_position
	var in_range := enemy.detects_position(point)
	# The player's capsule can overlap the sphere before its origin enters the radius.
	if in_range or not from_hit:
		nearby[enemy] = true
	if in_range or from_hit:
		observe(enemy, point, in_range)


func observe(enemy: Enemy, point: Vector3, in_range: bool) -> void:
	enemy.last_seen_position = point
	var squad := membership.get(enemy) as Squad
	if not squad:
		squad = recruit(enemy)
		next_review = 0.0
	if not in_range:
		# A distant hit reveals the attacker's position at the instant of impact.
		begin_search(enemy)
	elif enemy.encounter_role in [Enemy.Role.DORMANT, Enemy.Role.SEARCH]:
		enemy.set_encounter_role(Enemy.Role.ATTACK if squad.attacking else Enemy.Role.SUPPORT, player)
		next_review = 0.0


func recruit(enemy: Enemy) -> Squad:
	var squad := owner_squad
	if not squad or not squad.accepts(enemy):
		squad = null
		for available in recruiting:
			if available.accepts(enemy):
				squad = available
				break
	if not squad:
		squad = Squad.new()
		squad.kind = enemy.data.id
		squad.limit = maxi(1, enemy.data.preferred_group_size)
		alerted.append(squad)
		recruiting.append(squad)
	squad.members.append(enemy)
	membership[enemy] = squad
	if not squad.has_space():
		recruiting.erase(squad)
	return squad


func left_range(enemy: Enemy, body: Node3D) -> void:
	if body == player:
		nearby.erase(enemy)
		if membership.has(enemy) and enemy.encounter_role != Enemy.Role.SEARCH:
			begin_search(enemy)


func begin_search(enemy: Enemy) -> void:
	enemy.set_encounter_role(Enemy.Role.SEARCH, player)
	if not enemy.can_engage():
		# It cannot walk any closer. Resolve the hit that reported the sighting first.
		finish_search.call_deferred(enemy)
	next_review = 0.0


func finish_search(enemy: Variant) -> void:
	if not is_instance_valid(enemy) or not membership.has(enemy) or enemy.encounter_role != Enemy.Role.SEARCH:
		return
	# Re-entry and arrival can occur on the same physics tick.
	if is_instance_valid(player) and enemy.detects_position(player.global_position):
		detect(enemy, player)
	else:
		forget(enemy)


func forget(enemy: Enemy) -> void:
	leave_squad(enemy)
	enemy.set_encounter_role(Enemy.Role.DORMANT, null)


func remove(enemy: Enemy) -> void:
	nearby.erase(enemy)
	leave_squad(enemy)


func leave_squad(enemy: Enemy) -> void:
	var squad := membership.get(enemy) as Squad
	if not squad:
		return
	membership.erase(enemy)
	routes.erase(enemy)
	squad.members.erase(enemy)
	if enemy.is_dead:
		squad.killed_members += 1
	if squad.members.is_empty():
		alerted.erase(squad)
		recruiting.erase(squad)
		if owner_squad == squad:
			owner_squad = null
		if challenger == squad:
			challenger = null
	elif squad.has_space() and not recruiting.has(squad):
		recruiting.append(squad)
	next_review = 0.0


func _player_left() -> void:
	player = null
	challenger = null
	owner_squad = null
	for enemy in membership:
		enemy.set_encounter_role(Enemy.Role.DORMANT, null)
	membership.clear()
	nearby.clear()
	routes.clear()
	recruiting.clear()
	alerted.clear()


func _physics_process(delta: float) -> void:
	simulation_time += delta
	if not is_instance_valid(player) or (nearby.is_empty() and membership.is_empty()):
		set_physics_process(false)
		return
	var point := player.global_position
	for enemy: Enemy in nearby.keys():
		if enemy.detects_position(point):
			if enemy.encounter_role in [Enemy.Role.DORMANT, Enemy.Role.SEARCH]:
				observe(enemy, point, true)
			else:
				enemy.last_seen_position = point
		else:
			if membership.has(enemy) and enemy.encounter_role != Enemy.Role.SEARCH:
				begin_search(enemy)
			# Also retire spawn-time observations that left before the first area sync.
			if not enemy.detector.overlaps_body(player):
				nearby.erase(enemy)
	if busy or alerted.is_empty() or simulation_time < next_review:
		return
	if not nav_map.is_valid() or NavigationServer3D.map_get_iteration_id(nav_map) == 0:
		return
	next_review = simulation_time + UPDATE_INTERVAL
	busy = true
	await review()
	busy = false


# Handoffs and support destinations share this per-tick path-query budget.
func path_between(start: Vector3, goal: Vector3, layers: int) -> Route:
	while budget_frame == Engine.get_physics_frames() and used_queries >= QUERY_BUDGET:
		await get_tree().physics_frame
	if budget_frame != Engine.get_physics_frames():
		budget_frame = Engine.get_physics_frames()
		used_queries = 0
	used_queries += 1
	var route := Route.new()
	route.start = start
	route.goal = goal
	route.layers = layers
	route.revision = NavigationServer3D.map_get_iteration_id(nav_map)
	route.points = NavigationServer3D.map_get_path(nav_map, start, goal, true, layers)
	if route.points.is_empty():
		return route
	var first := start.distance_to(route.points[0])
	var last := goal.distance_to(route.points[-1])
	# map_get_path can return a partial path ending across a thin wall or gap.
	var projected_goal := NavigationServer3D.map_get_closest_point(nav_map, goal)
	if first > 1.5 or last > 1.5 or route.points[-1].distance_squared_to(projected_goal) > 0.04:
		return route
	route.length = first + last
	for i in range(1, route.points.size()):
		route.length += route.points[i-1].distance_to(route.points[i])
	return route


func player_route(enemy: Enemy, goal: Vector3) -> Route:
	var here := enemy.global_position
	var layers := enemy.encounter_navigation_layers()
	var old := routes.get(enemy) as Route
	if old and old.layers == layers and old.revision == NavigationServer3D.map_get_iteration_id(nav_map):
		if old.start.distance_squared_to(here) < 0.36 and old.goal.distance_squared_to(goal) < 0.36:
			return old
	var squad := membership.get(enemy) as Squad
	var result := await path_between(here, goal, layers)
	if tracking(enemy, squad):
		routes[enemy] = result
	return result


# A budgeted path query may resume after a member was freed or joined a new group.
func tracking(enemy: Variant, squad: Squad) -> bool:
	return is_instance_valid(enemy) and squad != null and membership.get(enemy) == squad and enemy.encounter_role != Enemy.Role.SEARCH


func review() -> void:
	if alerted.size() == 1:
		if owner_squad != alerted[0] and alerted[0].members.any(func(member: Enemy): return member.can_engage() and member.encounter_role != Enemy.Role.SEARCH):
			change_owner(alerted[0])
		return
	var goal := player.global_position
	var revision := NavigationServer3D.map_get_iteration_id(nav_map)
	var best: Squad
	var shortest := INF
	var candidates := alerted.duplicate()
	if owner_squad:
		candidates.erase(owner_squad)
		candidates.push_front(owner_squad)
	for squad: Squad in candidates:
		for entry: Variant in squad.members.duplicate():
			if not tracking(entry, squad) or not entry.can_engage():
				continue
			var enemy: Enemy = entry
			# A route including its endpoint offsets is at least this long.
			if enemy.global_position.distance_to(goal) >= shortest:
				continue
			var route := await player_route(enemy, goal)
			if not tracking(enemy, squad):
				continue
			if route.length < shortest:
				best = squad
				shortest = route.length
		if squad == owner_squad and best == owner_squad:
			shortest -= SWITCH_MARGIN
	if not is_instance_valid(player):
		return
	if revision != NavigationServer3D.map_get_iteration_id(nav_map) or player.global_position.distance_squared_to(goal) > 2.25:
		# A long, budgeted review may finish after the player moved on.
		challenger = null
		next_review = 0.0
		return
	if best and best in alerted and best != owner_squad:
		if challenger != best:
			challenger = best
			challenger_since = simulation_time
		if not owner_squad or simulation_time - challenger_since >= SWITCH_DELAY:
			change_owner(best)
	else:
		challenger = null
	for squad: Squad in alerted.duplicate():
		if squad != owner_squad and squad != challenger:
			await place_support(squad, goal)


func change_owner(next: Squad) -> void:
	for squad in alerted:
		squad.anchor_revision = -1
		squad.retry_after = 0.0
	if owner_squad:
		owner_squad.attacking = false
		owner_squad.anchor = Vector3.INF
		for enemy in owner_squad.members:
			if enemy.encounter_role != Enemy.Role.SEARCH:
				enemy.set_encounter_role(Enemy.Role.SUPPORT, player)
	owner_squad = next
	owner_squad.attacking = true
	challenger = null
	for enemy in next.members:
		if enemy.encounter_role != Enemy.Role.SEARCH:
			enemy.set_encounter_role(Enemy.Role.ATTACK, player)


func point_before_goal(points: PackedVector3Array, distance: float) -> Vector3:
	for i in range(points.size()-1, 0, -1):
		var length := points[i].distance_to(points[i-1])
		if length > distance:
			return points[i].lerp(points[i-1], distance / length)
		distance -= length
	return points[0]


func place_support(squad: Squad, goal: Vector3) -> void:
	if squad.members.is_empty() or simulation_time < squad.retry_after:
		return
	var members := squad.members.filter(func(member: Enemy): return member.encounter_role == Enemy.Role.SUPPORT)
	if members.is_empty():
		return
	var revision := NavigationServer3D.map_get_iteration_id(nav_map)
	if squad.anchor_revision == revision and squad.anchor_player.distance_squared_to(goal) < 2.25:
		if squad.anchor.is_finite():
			if members.all(func(member: Enemy): return member.support_goal.is_finite()):
				return
	var leader: Enemy = members[0]
	if not leader.can_engage():
		return
	var route := await player_route(leader, goal)
	if not tracking(leader, squad) or squad == owner_squad:
		return
	if not is_finite(route.length):
		return
	var away := (leader.global_position - goal).slide(Vector3.UP).normalized()
	if away.is_zero_approx():
		away = Vector3.BACK
	var anchor := point_before_goal(route.points, SUPPORT_DISTANCE) if route.length >= SUPPORT_DISTANCE else goal + away * SUPPORT_DISTANCE
	anchor = NavigationServer3D.map_get_closest_point(nav_map, anchor)
	var side := away.cross(Vector3.UP)
	var blocked := false
	# Seek a neighboring waiting spot when several groups approach from the same side.
	for offset: Vector3 in [Vector3.ZERO, side * 4.0, -side * 4.0, away * 3.0]:
		var alternate := NavigationServer3D.map_get_closest_point(nav_map, anchor + offset)
		if alternate.distance_to(anchor + offset) > 1.0:
			continue
		var occupied := false
		for other in alerted:
			if other != squad and other != owner_squad and other.anchor.distance_squared_to(alternate) < 14.0:
				occupied = true
				break
		if not occupied:
			anchor = alternate
			break
	for index in members.size():
		if not tracking(members[index], squad) or squad == owner_squad:
			continue
		var member: Enemy = members[index]
		var spacing := member.encounter_spacing()
		var lateral := 0.0 if index == 0 else ceilf(index / 2.0) * (1 if index % 2 == 1 else -1)
		var slot := anchor + side * lateral * spacing
		var projected := NavigationServer3D.map_get_closest_point(nav_map, slot)
		# On narrow floors form a loose queue on the approach side.
		if projected.distance_to(slot) > spacing * 0.45:
			slot = anchor + away * index * spacing
			projected = NavigationServer3D.map_get_closest_point(nav_map, slot)
		# A waiting order should not itself send a goon out of detection range.
		var radius := member.data.detection_range * 0.9
		if projected.distance_squared_to(goal) > radius * radius:
			projected = NavigationServer3D.map_get_closest_point(nav_map, goal + (projected - goal).limit_length(radius))
		var path := await path_between(member.global_position, projected, member.encounter_navigation_layers())
		if not tracking(member, squad) or squad == owner_squad:
			continue
		if (is_finite(path.length) and path_in_range(path.points, goal, member.data.detection_range)
				and clear_of_attackers(path.points, member)):
			member.set_support_goal(projected)
		else:
			member.set_support_goal(member.global_position)
			blocked = true
	squad.anchor = anchor
	squad.anchor_player = goal
	squad.anchor_revision = -1 if blocked else revision
	squad.retry_after = simulation_time + 1.0 if blocked else 0.0


func path_in_range(points: PackedVector3Array, goal: Vector3, radius: float) -> bool:
	for point in points:
		if point.distance_squared_to(goal) > radius * radius:
			return false
	return true


func clear_of_attackers(points: PackedVector3Array, member: Enemy) -> bool:
	if not owner_squad:
		return true
	for attacker in owner_squad.members:
		if attacker.encounter_role == Enemy.Role.SEARCH:
			continue
		var here := attacker.global_position
		var clearance := maxf(1.5, (member.encounter_spacing() + attacker.encounter_spacing()) * 0.5)
		for i in range(1, points.size()):
			if points[i-1].is_equal_approx(points[i]):
				continue
			var closest := Geometry3D.get_closest_point_to_segment(here, points[i-1], points[i])
			# Members leaving melee may start inside the clearance radius.
			if closest.distance_to(here) + 0.05 < minf(clearance, member.global_position.distance_to(here)):
				return false
	return true
