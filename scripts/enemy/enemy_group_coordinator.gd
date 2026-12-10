extends Node

const JOIN_DISTANCE := 12.0
const SWITCH_MARGIN := 2.0
const SWITCH_DELAY := 0.6
const UPDATE_INTERVAL := 0.25
const SUPPORT_DISTANCE := 8.5
const QUERY_BUDGET := 3

class Squad:
	var members: Array[Enemy] = []
	var kind: StringName
	var home: Vector3
	var limit: int
	var alerted := false
	var attacking := false
	var anchor := Vector3.INF
	var anchor_player := Vector3.INF
	var anchor_revision := -1
	var retry_after := 0.0

class Spawn:
	var enemy: Enemy
	var position: Vector3
	var kind: StringName
	var limit: int
	var alerted := false

class Route:
	var start: Vector3
	var goal: Vector3
	var revision: int
	var layers: int
	var points: PackedVector3Array
	var length := INF

var open_cells: Dictionary[Vector2i, Array] = {}
var queued: Dictionary[Enemy, Spawn] = {}
var alerted: Array[Squad] = []
var membership: Dictionary[Enemy, Squad] = {}
var routes: Dictionary[Enemy, Route] = {}
var pending: Array[Spawn] = []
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


func register(enemy: Enemy) -> void:
	var spawn := Spawn.new()
	spawn.enemy = enemy
	spawn.position = enemy.global_position
	spawn.kind = enemy.data.id
	spawn.limit = maxi(1, enemy.data.preferred_group_size)
	pending.append(spawn)
	queued[enemy] = spawn
	set_physics_process(true)
	nav_map = enemy.get_world_3d().navigation_map
	next_review = 0.0


func detect(enemy: Enemy, body: CharacterBody3D) -> void:
	if not is_instance_valid(body) or not body.is_in_group("player") or enemy.is_dead:
		return
	if player != body:
		player = body
		body.tree_exiting.connect(_player_left, CONNECT_ONE_SHOT)
	set_physics_process(true)
	var squad := membership.get(enemy) as Squad
	if squad:
		wake(squad)
	elif queued.has(enemy):
		queued[enemy].alerted = true
	next_review = 0.0


func _player_left() -> void:
	player = null
	owner_squad = null
	challenger = null
	for spawn in pending:
		spawn.alerted = false
	routes.clear()
	for squad in alerted:
		squad.alerted = false
		squad.attacking = false
		squad.anchor = Vector3.INF
		for member in squad.members:
			member.set_encounter_role(Enemy.Role.DORMANT, null)
	alerted.clear()


func cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / JOIN_DISTANCE), floori(point.z / JOIN_DISTANCE))


func neighbors(point: Vector3) -> Array:
	var result := []
	var origin := cell(point)
	for x in range(-1, 2):
		for z in range(-1, 2):
			for squad: Squad in open_cells.get(origin + Vector2i(x, z), []):
				if squad.members.size() < squad.limit:
					result.append(squad)
	return result


func remove(enemy: Enemy) -> void:
	var spawn := queued.get(enemy) as Spawn
	if spawn:
		queued.erase(enemy)
		if enemy.is_dead and spawn.alerted:
			# Retain its place in the spawn batch so a lethal first hit wakes the right group.
			spawn.enemy = null
		else:
			pending.erase(spawn)
	routes.erase(enemy)
	var squad := membership.get(enemy) as Squad
	if not squad:
		return
	membership.erase(enemy)
	squad.members.erase(enemy)
	if squad.members.is_empty():
		discard(squad)
	next_review = 0.0


func discard(squad: Squad) -> void:
	var key := cell(squad.home)
	open_cells[key].erase(squad)
	if open_cells[key].is_empty():
		open_cells.erase(key)
	alerted.erase(squad)
	if owner_squad == squad:
		owner_squad = null
	if challenger == squad:
		challenger = null


func wake(squad: Squad) -> void:
	if squad.alerted:
		return
	squad.alerted = true
	alerted.append(squad)
	for member in squad.members:
		member.set_encounter_role(Enemy.Role.SUPPORT, player)


func _physics_process(delta: float) -> void:
	simulation_time += delta
	if busy or (pending.is_empty() and simulation_time < next_review):
		return
	if pending.is_empty() and alerted.is_empty():
		set_physics_process(false)
		return
	if not nav_map.is_valid():
		return
	var ready_map := NavigationServer3D.map_get_iteration_id(nav_map) > 0
	if not pending.is_empty() and ready_map:
		ready_map = NavigationServer3D.map_get_closest_point_owner(nav_map, pending[0].position).is_valid()
	next_review = simulation_time + UPDATE_INTERVAL
	busy = true
	var batch := pending.duplicate()
	var empty_groups: Array[Squad] = []
	for spawn: Spawn in batch:
		if not pending.has(spawn):
			continue
		if not ready_map and is_instance_valid(spawn.enemy) and spawn.enemy.can_engage():
			if simulation_time < 1.0 or not NavigationServer3D.map_get_regions(nav_map).is_empty():
				continue
		var squad := await assign(spawn, ready_map)
		if squad and squad.members.is_empty():
			empty_groups.append(squad)
	for squad in empty_groups:
		if squad.members.is_empty() and squad in open_cells.get(cell(squad.home), []):
			discard(squad)
	if is_instance_valid(player) and not alerted.is_empty():
		await review()
	busy = false


# All extra path queries (formation, handoffs and support) share this per-tick budget.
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


func assign(spawn: Spawn, ready_map: bool) -> Squad:
	var best: Squad
	var distance := JOIN_DISTANCE
	if ready_map and spawn.limit > 1:
		for squad: Squad in neighbors(spawn.position):
			if squad.kind != spawn.kind or squad.limit != spawn.limit:
				continue
			var leader := squad.home if squad.members.is_empty() else squad.members[0].global_position
			if spawn.position.distance_to(leader) > distance:
				continue
			# A one-way drop doesn't join two floors into a spawn group.
			var path := await path_between(spawn.position, leader, 1)
			if not pending.has(spawn):
				return null
			if path.length <= distance and squad in open_cells.get(cell(squad.home), []):
				best = squad
				distance = path.length
	if not best:
		best = Squad.new()
		best.kind = spawn.kind
		best.limit = spawn.limit
		best.home = spawn.position
		var key := cell(spawn.position)
		if not open_cells.has(key):
			open_cells[key] = []
		open_cells[key].append(best)
	pending.erase(spawn)
	if is_instance_valid(spawn.enemy):
		queued.erase(spawn.enemy)
		best.members.append(spawn.enemy)
		membership[spawn.enemy] = best
	if spawn.alerted and is_instance_valid(player):
		wake(best)
	if best.alerted and is_instance_valid(spawn.enemy):
		spawn.enemy.set_encounter_role(Enemy.Role.ATTACK if best.attacking else Enemy.Role.SUPPORT, player)
	return best


func player_route(enemy: Enemy, goal: Vector3) -> Route:
	var here := enemy.global_position
	var layers := enemy.encounter_navigation_layers()
	var old := routes.get(enemy) as Route
	if old and old.layers == layers and old.revision == NavigationServer3D.map_get_iteration_id(nav_map):
		if old.start.distance_squared_to(here) < 0.36 and old.goal.distance_squared_to(goal) < 0.36:
			return old
	var result := await path_between(here, goal, layers)
	if is_instance_valid(enemy) and membership.has(enemy):
		routes[enemy] = result
	return result


func review() -> void:
	if alerted.size() == 1 and alerted[0].members.any(func(member: Enemy): return member.can_engage()):
		if owner_squad != alerted[0]:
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
		for enemy: Enemy in squad.members.duplicate():
			if not is_instance_valid(enemy) or not membership.has(enemy) or not enemy.can_engage():
				continue
			# A route including its endpoint offsets is at least this long.
			if enemy.global_position.distance_to(goal) >= shortest:
				continue
			var route := await player_route(enemy, goal)
			if not is_instance_valid(enemy) or not membership.has(enemy):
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
			enemy.set_encounter_role(Enemy.Role.SUPPORT, player)
	owner_squad = next
	owner_squad.attacking = true
	challenger = null
	for enemy in next.members:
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
	var revision := NavigationServer3D.map_get_iteration_id(nav_map)
	if squad.anchor_revision == revision and squad.anchor_player.distance_squared_to(goal) < 2.25:
		if squad.anchor.is_finite():
			if squad.members.all(func(member: Enemy): return member.support_goal.is_finite()):
				return
	var leader := squad.members[0]
	if not leader.can_engage():
		return
	var route := await player_route(leader, goal)
	if not is_instance_valid(leader) or not membership.has(leader) or squad == owner_squad or not squad.alerted:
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
	var members := squad.members.duplicate()
	for index in members.size():
		var member: Enemy = members[index]
		if not is_instance_valid(member) or not membership.has(member):
			continue
		var spacing := member.encounter_spacing()
		var lateral := 0.0 if index == 0 else ceilf(index / 2.0) * (1 if index % 2 == 1 else -1)
		var slot := anchor + side * lateral * spacing
		var projected := NavigationServer3D.map_get_closest_point(nav_map, slot)
		# On narrow floors form a loose queue on the approach side.
		if projected.distance_to(slot) > spacing * 0.45:
			slot = anchor + away * index * spacing
			projected = NavigationServer3D.map_get_closest_point(nav_map, slot)
		var path := await path_between(member.global_position, projected, member.encounter_navigation_layers())
		if not is_instance_valid(member) or not membership.has(member) or squad == owner_squad or not squad.alerted:
			continue
		if is_finite(path.length) and clear_of_attackers(path.points, member):
			member.set_support_goal(projected)
		else:
			member.set_support_goal(member.global_position)
			blocked = true
	squad.anchor = anchor
	squad.anchor_player = goal
	squad.anchor_revision = -1 if blocked else revision
	squad.retry_after = simulation_time + 1.0 if blocked else 0.0


func clear_of_attackers(points: PackedVector3Array, member: Enemy) -> bool:
	if not owner_squad:
		return true
	for attacker in owner_squad.members:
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
