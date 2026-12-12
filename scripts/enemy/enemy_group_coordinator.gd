extends Node

const SWITCH_MARGIN := 2.0
const SWITCH_DELAY := 0.6
const UPDATE_INTERVAL := 0.25
const QUERY_BUDGET := 3

class Squad:
	var members: Array[Enemy] = []
	var kind: StringName
	var limit: int
	var killed_members := 0
	var attacking := false
	var returning := false
	var anchor := Vector3.INF
	var anchor_player := Vector3.INF
	var anchor_revision := -1
	var anchor_distance := -1.0
	var retry_after := 0.0
	var pending_retreats: Dictionary[Enemy, Vector3] = {}
	var next_passage := 0.0

	func has_space() -> bool:
		return members.size() + killed_members < limit

	func accepts(enemy: Enemy) -> bool:
		return kind == enemy.data.id and limit == maxi(1, enemy.data.preferred_group_size) and has_space()

# Each enemy resource ID has its own fight for the same player.
class AttackTurn:
	var squads: Array[Squad] = []
	var owner: Squad
	var challenger: Squad
	var challenger_since := 0.0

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
var independent_pursuers: Dictionary[Enemy, bool] = {}
var routes: Dictionary[Enemy, Route] = {}
# The detection areas supply this small set even when a supporting walker is asleep.
var nearby: Dictionary[Enemy, bool] = {}
var player: CharacterBody3D
var turns: Dictionary[StringName, AttackTurn] = {}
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
	if enemy.data.chase_independently:
		independent_pursuers[enemy] = true
		if in_range:
			enemy.set_encounter_role(Enemy.Role.ATTACK, player)
		else:
			begin_search(enemy)
		return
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
	var kind := enemy.data.id
	var turn := turns.get(kind) as AttackTurn
	if not turn:
		turn = AttackTurn.new()
		turns[kind] = turn
	var squad := turn.owner
	if not squad or not squad.accepts(enemy):
		squad = null
		for available in recruiting:
			if available.accepts(enemy):
				squad = available
				break
	if not squad:
		squad = Squad.new()
		squad.kind = kind
		squad.limit = maxi(1, enemy.data.preferred_group_size)
		turn.squads.append(squad)
		alerted.append(squad)
		recruiting.append(squad)
	squad.members.append(enemy)
	membership[enemy] = squad
	if not squad.has_space():
		recruiting.erase(squad)
	return squad


func is_pursuing(enemy: Enemy) -> bool:
	return membership.has(enemy) or independent_pursuers.has(enemy)


func left_range(enemy: Enemy, body: Node3D) -> void:
	if body == player:
		nearby.erase(enemy)
		if is_pursuing(enemy) and enemy.encounter_role != Enemy.Role.SEARCH:
			begin_search(enemy)


func begin_search(enemy: Enemy) -> void:
	enemy.set_encounter_role(Enemy.Role.SEARCH, player)
	if not enemy.can_pursue():
		# It cannot walk any closer. Resolve the hit that reported the sighting first.
		finish_search.call_deferred(enemy)
	next_review = 0.0


func finish_search(enemy: Variant) -> void:
	if not is_instance_valid(enemy) or not is_pursuing(enemy) or enemy.encounter_role != Enemy.Role.SEARCH:
		return
	# Re-entry and arrival can occur on the same physics tick.
	if is_instance_valid(player) and enemy.detects_position(player.global_position):
		detect(enemy, player)
	else:
		forget(enemy)


func forget(enemy: Enemy) -> void:
	independent_pursuers.erase(enemy)
	leave_squad(enemy)
	enemy.set_encounter_role(Enemy.Role.DORMANT, null)


func remove(enemy: Enemy) -> void:
	nearby.erase(enemy)
	independent_pursuers.erase(enemy)
	leave_squad(enemy)


func leave_squad(enemy: Enemy) -> void:
	var squad := membership.get(enemy) as Squad
	if not squad:
		return
	membership.erase(enemy)
	routes.erase(enemy)
	squad.members.erase(enemy)
	squad.pending_retreats.erase(enemy)
	if enemy.is_dead:
		squad.killed_members += 1
	if squad.members.is_empty():
		alerted.erase(squad)
		recruiting.erase(squad)
		var turn := turns[squad.kind]
		turn.squads.erase(squad)
		if turn.owner == squad:
			turn.owner = null
		if turn.challenger == squad:
			turn.challenger = null
		if turn.squads.is_empty():
			turns.erase(squad.kind)
	elif squad.has_space() and not recruiting.has(squad):
		recruiting.append(squad)
	next_review = 0.0


func _player_left() -> void:
	player = null
	turns.clear()
	for enemy in membership.keys() + independent_pursuers.keys():
		enemy.set_encounter_role(Enemy.Role.DORMANT, null)
	membership.clear()
	independent_pursuers.clear()
	nearby.clear()
	routes.clear()
	recruiting.clear()
	alerted.clear()


func _physics_process(delta: float) -> void:
	simulation_time += delta
	if not is_instance_valid(player) or (nearby.is_empty() and membership.is_empty() and independent_pursuers.is_empty()):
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
			if is_pursuing(enemy) and enemy.encounter_role != Enemy.Role.SEARCH:
				begin_search(enemy)
			# Also retire spawn-time observations that left before the first area sync.
			if not enemy.detector.overlaps_body(player):
				nearby.erase(enemy)
	if busy or alerted.is_empty() or simulation_time < next_review:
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


func map_revision() -> int:
	return NavigationServer3D.map_get_iteration_id(nav_map) if nav_map.is_valid() else 0


func review() -> void:
	var target := player
	for turn: AttackTurn in turns.values():
		if player != target or not is_instance_valid(target):
			return
		if not turn.squads.is_empty():
			await review_turn(turn, target.global_position, map_revision())
	if player != target or not is_instance_valid(target) or map_revision() == 0:
		return
	for squad: Squad in alerted.duplicate():
		if player != target or not is_instance_valid(target):
			return
		var turn := turns.get(squad.kind) as AttackTurn
		if turn and not squad.attacking and squad != turn.challenger and not squad.members.is_empty():
			await place_support(squad, target.global_position)


func review_turn(turn: AttackTurn, goal: Vector3, revision: int) -> void:
	if turn.squads.size() == 1:
		if turn.owner != turn.squads[0] and turn.squads[0].members.any(func(member: Enemy):
			return member.encounter_role != Enemy.Role.SEARCH and member.can_engage() and (
					(member.can_pursue() and revision > 0) or member.has_clear_shot(player))):
			change_owner(turn.squads[0])
		return
	var best: Squad
	var shortest := INF
	var candidates := turn.squads.duplicate()
	if turn.owner:
		candidates.erase(turn.owner)
		candidates.push_front(turn.owner)
	for squad: Squad in candidates:
		for entry: Variant in squad.members.duplicate():
			if not tracking(entry, squad) or not entry.can_engage():
				continue
			var enemy: Enemy = entry
			# A route including its endpoint offsets is at least this long.
			var distance := enemy.global_position.distance_to(goal)
			if distance >= shortest:
				continue
			if not enemy.has_clear_shot(player):
				if not enemy.can_pursue() or revision == 0:
					continue
				var route := await player_route(enemy, goal)
				if not tracking(enemy, squad):
					continue
				distance = route.length
			if distance < shortest:
				best = squad
				shortest = distance
		if squad == turn.owner and best == turn.owner:
			shortest -= SWITCH_MARGIN
	if not is_instance_valid(player) or turn.squads.is_empty() or turns.get(turn.squads[0].kind) != turn:
		return
	if revision != map_revision() or player.global_position.distance_squared_to(goal) > 2.25:
		# A long, budgeted review may finish after the player moved on.
		turn.challenger = null
		next_review = 0.0
		return
	if best and best in turn.squads and best != turn.owner:
		if turn.challenger != best:
			turn.challenger = best
			turn.challenger_since = simulation_time
		if not turn.owner or simulation_time - turn.challenger_since >= SWITCH_DELAY:
			change_owner(best)
		else:
			# Do not walk away from the player on a stale support order during the delay.
			best.anchor_revision = -1
			best.retry_after = 0.0
			for member in best.members:
				if member.encounter_role == Enemy.Role.SUPPORT and member.can_pursue() and member.is_on_floor():
					member.set_support_goal(member.global_position)
	else:
		turn.challenger = null


func change_owner(next: Squad) -> void:
	var turn := turns[next.kind]
	for squad in alerted:
		squad.anchor_revision = -1
		squad.retry_after = 0.0
		squad.pending_retreats.clear()
	if turn.owner:
		turn.owner.attacking = false
		turn.owner.returning = true
		turn.owner.anchor = Vector3.INF
		for enemy in turn.owner.members:
			if enemy.encounter_role != Enemy.Role.SEARCH:
				enemy.set_encounter_role(Enemy.Role.SUPPORT, player)
	turn.owner = next
	turn.owner.attacking = true
	turn.owner.returning = false
	turn.challenger = null
	for enemy in next.members:
		if enemy.encounter_role != Enemy.Role.SEARCH:
			enemy.set_encounter_role(Enemy.Role.ATTACK, player)


func point_before_goal(points: PackedVector3Array, distance: float, fallback: Vector3) -> Vector3:
	for i in range(points.size()-1, 0, -1):
		var length := points[i].distance_to(points[i-1])
		if length > 0.0 and length >= distance:
			return points[i].lerp(points[i-1], distance / length)
		distance -= length
	# Endpoint offsets in Route.length are outside the path and cannot fit a slot.
	return fallback


# Replan on the next normal review, within the shared path budget.
func request_support_review(member: Enemy) -> void:
	var squad := membership.get(member) as Squad
	if squad and not squad.attacking and member.encounter_role == Enemy.Role.SUPPORT:
		squad.anchor_revision = -1
		squad.retry_after = 0.0


func place_support(squad: Squad, goal: Vector3) -> void:
	if squad.members.is_empty() or simulation_time < squad.retry_after:
		return
	var members := squad.members.filter(func(member: Enemy): return member.encounter_role == Enemy.Role.SUPPORT and member.can_pursue())
	if members.is_empty():
		return
	var leader: Enemy = members[0]
	var distance := clampf(leader.data.waiting_distance, 0.0, leader.data.detection_range * 0.9)
	var revision := NavigationServer3D.map_get_iteration_id(nav_map)
	if (squad.anchor_revision == revision and is_equal_approx(squad.anchor_distance, distance)
			and squad.anchor_player.distance_squared_to(goal) < 2.25 and squad.anchor.is_finite()
			and members.all(func(member: Enemy): return member.support_goal.is_finite())):
		if squad.returning and not squad.pending_retreats.is_empty():
			await resolve_retreats(squad, goal, revision, true)
		return
	squad.pending_retreats.clear()
	if not leader.can_engage():
		return
	var route := await player_route(leader, goal)
	if not tracking(leader, squad) or squad.attacking:
		return
	if not is_finite(route.length):
		return
	var away := (leader.global_position - goal).slide(Vector3.UP).normalized()
	if away.is_zero_approx():
		away = Vector3.BACK
	var anchor := point_before_goal(route.points, distance, goal + away * distance)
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
			if other != squad and not other.attacking and other.anchor.distance_squared_to(alternate) < 14.0:
				occupied = true
				break
		if not occupied:
			anchor = alternate
			break
	# Only a displaced group needs to leave the fight in lateral order.
	# Keep the original queue when the full row would not fit on the navmesh.
	var middle := floori((members.size() - 1) * 0.5)
	var use_row := squad.returning and members.size() > 1
	if use_row:
		if not members.all(func(member): return tracking(member, squad)):
			return
		var step := leader.encounter_spacing()
		for edge in [-middle, members.size() - 1 - middle]:
			var end := anchor + side * float(edge) * step
			if NavigationServer3D.map_get_closest_point(nav_map, end).distance_to(end) > step * 0.45:
				use_row = false
				break
	if use_row:
		members.sort_custom(func(a: Enemy, b: Enemy): return side.dot(a.global_position) < side.dot(b.global_position))
	for index in members.size():
		var lateral := ceili(index * 0.5) * (1 if index % 2 == 1 else -1)
		var slot_index := middle + lateral if use_row else index
		if not tracking(members[slot_index], squad) or squad.attacking:
			continue
		var member: Enemy = members[slot_index]
		var spacing := member.encounter_spacing()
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
		if not tracking(member, squad) or squad.attacking:
			continue
		if (is_finite(path.length) and path_in_range(path.points, goal, member.data.detection_range)
				and clear_of_attackers(path.points, member)):
			member.set_support_goal(projected)
		else:
			member.set_support_goal(member.global_position)
			if squad.returning:
				squad.pending_retreats[member] = projected
			else:
				blocked = true
	squad.anchor = anchor
	squad.anchor_player = goal
	squad.anchor_distance = distance
	squad.anchor_revision = -1 if blocked else revision
	squad.retry_after = simulation_time + 1.0 if blocked else 0.0
	if not squad.pending_retreats.is_empty():
		await resolve_retreats(squad, goal, revision, false)


# Reserve normal slots first. Only rejected members need another path search.
func resolve_retreats(squad: Squad, goal: Vector3, revision: int, retry: bool) -> void:
	for entry: Variant in squad.pending_retreats.keys():
		if not tracking(entry, squad) or not squad.pending_retreats.has(entry):
			squad.pending_retreats.erase(entry)
			continue
		var member: Enemy = entry
		var slot: Vector3 = squad.pending_retreats[member]
		var away := (member.global_position - goal).slide(Vector3.UP).normalized()
		if away.is_zero_approx():
			away = (squad.anchor - goal).slide(Vector3.UP).normalized()
		var spacing := member.encounter_spacing()
		var side := away.cross(Vector3.UP) * spacing
		var radius := member.data.detection_range * 0.9
		var distance := clampf(member.data.waiting_distance, 0.0, radius)
		var direct := goal + away * distance
		var back := direct + away * spacing
		var options: Array[Vector3] = [slot + side, slot - side, direct,
				direct + side, direct - side, back, back + side, back - side]
		if retry:
			options.push_front(slot)
		var best := Vector3.INF
		var shortest := INF
		var checked: Array[Vector3] = []
		for point in options:
			var dest := NavigationServer3D.map_get_closest_point(nav_map, point)
			if (dest.distance_to(point) > 1.0 or dest.distance_to(goal) > radius
					or (dest - goal).dot(away) <= 0.0
					or (dest - goal).slide(Vector3.UP).length() < distance - 0.1
					or dest.distance_to(member.global_position) >= shortest
					or checked.has(dest) or not retreat_space_free(member, dest)):
				continue
			checked.append(dest)
			var path := await path_between(member.global_position, dest, member.encounter_navigation_layers())
			if (not tracking(member, squad) or squad.attacking or not is_instance_valid(player)
					or map_revision() != revision or player.global_position.distance_squared_to(goal) >= 2.25):
				return
			if (path.length < shortest and path_in_range(path.points, goal, member.data.detection_range)
					and stays_on_side(path.points, goal, away)
					and clear_of_attackers(path.points, member)):
				best = dest
				shortest = path.length
				if retry and point == slot:
					break
		if best.is_finite() and retreat_space_free(member, best):
			member.set_support_goal(best)
			squad.pending_retreats.erase(member)
	squad.retry_after = 0.0 if squad.pending_retreats.is_empty() else simulation_time + 1.0


func stays_on_side(points: PackedVector3Array, goal: Vector3, away: Vector3) -> bool:
	for point in points:
		if (point - goal).dot(away) < -0.05:
			return false
	return true


func retreat_space_free(member: Enemy, dest: Vector3) -> bool:
	for squad in alerted:
		if squad.attacking:
			continue
		for other in squad.members:
			if other == member or other.encounter_role != Enemy.Role.SUPPORT:
				continue
			var gap := (member.encounter_spacing() + other.encounter_spacing()) * 0.5 - 0.05
			if (dest.distance_squared_to(other.global_position) < gap * gap
					or dest.distance_squared_to(other.support_goal) < gap * gap):
				return false
	return true


func path_in_range(points: PackedVector3Array, goal: Vector3, radius: float) -> bool:
	for point in points:
		if point.distance_squared_to(goal) > radius * radius:
			return false
	return true


func clear_of_attackers(points: PackedVector3Array, member: Enemy) -> bool:
	for turn: AttackTurn in turns.values():
		if not turn.owner:
			continue
		for attacker in turn.owner.members:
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
