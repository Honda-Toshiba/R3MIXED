@tool
extends Node3D

const JumpLink = preload("res://scripts/environment/enemy_jump_link.gd")
const GROUND := 1
const JUMP_LAYER := 2
const UP := Vector3.UP
const STEP := 0.5
const FLOOR_TOLERANCE := 0.08

@export var region: NavigationRegion3D
@export var walker_shape: CollisionShape3D
@export_range(0.5, 10.0) var link_spacing := 3.0
@export_range(0.1, 10.0) var min_drop := 0.75
@export_range(0.1, 50.0) var max_drop := 25.0
@export_range(0.1, 15.0) var jump_speed := 3.5
@export_range(0.1, 20.0) var max_horizontal_speed := 5.0
@export_range(0.0, 0.9) var safety_margin := 0.1
@export_tool_button("Regenerate Links") var rebuild := request_rebuild

var pending := false


func _ready() -> void:
	if Engine.is_editor_hint() and region:
		region.bake_finished.connect(request_rebuild)


func request_rebuild() -> void:
	if pending:
		return
	pending = true
	# Wait for the baked region to synchronize with the navigation server.
	await get_tree().physics_frame
	await get_tree().physics_frame
	pending = false
	regenerate()


func regenerate() -> void:
	if not region or not region.navigation_mesh or not walker_shape or not walker_shape.shape is CapsuleShape3D:
		push_error("LedgeDrops needs a baked region and a walking enemy capsule.")
		return
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	if not is_finite(gravity) or gravity <= 0 or min_drop > max_drop or link_spacing <= 0:
		push_error("Invalid ledge drop settings.")
		return
	var mesh := region.navigation_mesh
	var map := region.get_navigation_map()
	if mesh.get_polygon_count() == 0 or not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
		push_warning("LedgeDrops kept its previous links. Wait for a baked, synchronized navigation map.")
		return
	var vertices := mesh.get_vertices()
	var boundary := {}
	for i in mesh.get_polygon_count():
		var polygon := mesh.get_polygon(i)
		var center := Vector3.ZERO
		for index in polygon:
			center += region.to_global(vertices[index])
		center /= polygon.size()
		for j in polygon.size():
			var a := region.to_global(vertices[polygon[j - 1]])
			var b := region.to_global(vertices[polygon[j]])
			var key := [a, b] if a < b else [b, a]
			# A shared edge is internal to the mesh.
			boundary[key] = null if boundary.has(key) else center

	var links: Array[NavigationLink3D] = []
	for edge in boundary:
		if boundary[edge] == null:
			continue
		var a: Vector3 = edge[0]
		var b: Vector3 = edge[1]
		var length := a.distance_to(b)
		if length < 1.0 or absf(a.y - b.y) > FLOOR_TOLERANCE:
			continue
		var outward := (b - a).cross(UP).normalized()
		if outward.dot(boundary[edge] - a) > 0:
			outward = -outward
		var count := ceili(length / link_spacing)
		for i in count:
			var start := a.lerp(b, (i + 0.5) / count) - outward * 0.45
			var end := find_landing(start, outward, gravity)
			if not end.is_finite():
				continue
			var duplicate := false
			for other in links:
				if other.start_position.distance_to(to_local(start)) < 1.0 and other.end_position.distance_to(to_local(end)) < 1.0:
					duplicate = true
					break
			if duplicate:
				continue
			var link := JumpLink.new()
			link.name = "Drop%d" % (links.size() + 1)
			link.start_position = to_local(start)
			link.end_position = to_local(end)
			link.bidirectional = false
			link.navigation_layers = JUMP_LAYER
			link.travel_cost = 0.55 if start.y - end.y > 2.0 else 1.0
			link.add_to_group("ledge_drop", true)
			link.set_meta("generated_drop", true)
			links.append(link)

	for child in get_children():
		if child.get_meta("generated_drop", false):
			remove_child(child)
			child.queue_free()
	for link in links:
		add_child(link, true)
		link.owner = owner


func ground_at(point: Vector3, depth: float) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(point + UP * 0.15, point - UP * depth, GROUND)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < 0.99:
		return Vector3.INF
	return hit.position


func find_landing(start: Vector3, outward: Vector3, gravity: float) -> Vector3:
	var floor_start := ground_at(start, 1.0)
	if not floor_start.is_finite():
		return Vector3.INF
	var offset := start.y - floor_start.y
	var reach := max_horizontal_speed * (1.0 - safety_margin) * flight_time(max_drop, gravity, 1.0 / Engine.physics_ticks_per_second)
	var best := Vector3.INF
	var distance := 2.0
	while distance <= reach:
		var sample := floor_start + outward * distance
		distance += STEP
		var floor_end := ground_at(sample, max_drop + 0.1)
		if not floor_end.is_finite() or floor_start.y - floor_end.y < min_drop:
			continue
		var end := NavigationServer3D.region_get_closest_point(region.get_rid(), floor_end + UP * offset)
		if end.distance_to(floor_end + UP * offset) > 0.15 or (best.is_finite() and end.y <= best.y + FLOOR_TOLERANCE):
			continue
		# Mesh projection can move a point near a corner. Test the exact saved endpoint.
		var landing := ground_at(end, 1.0)
		if not landing.is_finite() or absf(end.y - landing.y - offset) > FLOOR_TOLERANCE:
			continue
		if launch_velocity(walker_shape, floor_start, landing, gravity, 1.0 / Engine.physics_ticks_per_second).is_finite():
			best = end
	return best


func flight_time(drop: float, gravity: float, delta: float) -> float:
	# Gravity is applied before each move, so y(n) = n*dt*v - g*dt^2*n*(n+1)/2.
	var speed := jump_speed - 0.5 * gravity * delta
	return (speed + sqrt(speed * speed + 2.0 * gravity * drop)) / gravity


func launch_velocity(collider: CollisionShape3D, start: Vector3, end: Vector3, gravity: float, delta: float, live := false) -> Vector3:
	if not start.is_finite() or not end.is_finite() or not is_finite(gravity) or not is_finite(delta):
		return Vector3.INF
	var drop := start.y - end.y
	if gravity <= 0 or delta <= 0 or drop < min_drop or drop > max_drop or not collider.shape is CapsuleShape3D:
		return Vector3.INF
	var duration := flight_time(drop, gravity, delta)
	var horizontal := (end - start).slide(UP) / duration
	if horizontal.is_zero_approx() or horizontal.length() > max_horizontal_speed * (1.0 - safety_margin):
		return Vector3.INF
	var body := collider.get_parent() as CharacterBody3D
	var turn := Basis.looking_at(horizontal, UP) * body.global_basis.orthonormalized().inverse()
	var offset := turn * (collider.global_position - body.global_position)
	var capsule := collider.shape as CapsuleShape3D
	var scale3 := collider.global_basis.get_scale().abs()
	var radius := capsule.radius * maxf(scale3.x, scale3.z)
	# Require solid footing around the offset capsule as well as at the root.
	for point in [start, end]:
		for i in 8:
			var rim: Vector3 = point + offset.slide(UP) + Vector3.RIGHT.rotated(UP, i * TAU / 8.0) * radius
			if ground_at(rim, 0.2).distance_to(rim) > FLOOR_TOLERANCE:
				return Vector3.INF

	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = body.collision_mask if live else GROUND
	query.exclude = [body.get_rid()]
	var space := get_world_3d().direct_space_state
	var center := start + offset.slide(UP) + UP * (capsule.height * scale3.y * 0.5 + 0.01)
	query.transform = Transform3D(turn * collider.global_basis, center)
	if not space.intersect_shape(query, 1).is_empty():
		return Vector3.INF
	var velocity := horizontal + UP * jump_speed
	var previous := center
	for tick in range(1, ceili(duration / delta) + 1):
		var t := minf(tick * delta, duration)
		var pos := center + velocity * t - UP * (0.5 * gravity * t * (t + delta))
		query.motion = pos - previous
		var sweep := space.cast_motion(query)
		if sweep.is_empty() or sweep[0] < 1.0:
			return Vector3.INF
		query.transform = Transform3D(query.transform.basis, pos)
		query.motion = Vector3.ZERO
		if not space.intersect_shape(query, 1).is_empty():
			return Vector3.INF
		previous = pos
	return velocity
