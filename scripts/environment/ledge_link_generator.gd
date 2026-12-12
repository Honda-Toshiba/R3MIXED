@tool
extends Node3D

const JumpLink = preload("res://scripts/environment/enemy_jump_link.gd")
const GROUND := 1
const JUMP_LAYER := 2
const UP := Vector3.UP
const STEP := 0.5
const FLOOR_TOLERANCE := 0.08
const TAKEOFF_TOLERANCE := 0.008

@export var region: NavigationRegion3D
@export var walker_shape: CollisionShape3D
@export_range(0.5, 10.0) var link_spacing := 3.0
@export_range(0.1, 10.0) var min_drop := 0.75
@export_range(0.1, 50.0) var max_drop := 25.0
## Maximum ascent on authored links. Zero keeps the default downhill-only behavior.
@export_range(0.0, 5.0, 0.05) var max_rise := 0.0
@export_range(0.1, 15.0) var jump_speed := 3.5
@export_range(0.1, 20.0) var max_horizontal_speed := 5.0
@export_range(0.0, 0.9) var safety_margin := 0.1
@export_tool_button("Regenerate Links") var rebuild := request_rebuild

var rebuild_requested := false


func _ready() -> void:
	set_physics_process(false)
	if Engine.is_editor_hint() and region:
		region.bake_finished.connect(regenerate)
		region.navigation_mesh_changed.connect(request_rebuild)


func _notification(what: int) -> void:
	if what == NOTIFICATION_EDITOR_PRE_SAVE and rebuild_requested and is_instance_valid(region) and not region.is_baking():
		regenerate()


func request_rebuild() -> void:
	rebuild_requested = true
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(region) or not region.is_baking():
		regenerate()


func regenerate() -> void:
	rebuild_requested = false
	set_physics_process(false)
	if not is_instance_valid(region) or not walker_shape or not walker_shape.shape is CapsuleShape3D:
		push_error("LedgeDrops needs a navigation region and a walking enemy capsule.")
		return
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	if not is_finite(gravity) or gravity <= 0 or min_drop > max_drop or link_spacing <= 0:
		push_error("Invalid ledge drop settings.")
		return
	var mesh := region.navigation_mesh
	var links: Array[NavigationLink3D] = []
	if not mesh or mesh.get_polygon_count() == 0:
		replace_generated_links(links)
		return
	var vertices := mesh.get_vertices()
	var boundary := {}
	var faces := PackedVector3Array()
	for i in mesh.get_polygon_count():
		var polygon := mesh.get_polygon(i)
		if polygon.size() < 3:
			continue
		for j in range(1, polygon.size() - 1):
			faces.append(region.to_global(vertices[polygon[0]]))
			faces.append(region.to_global(vertices[polygon[j]]))
			faces.append(region.to_global(vertices[polygon[j + 1]]))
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

	# Query this bake immediately, including when a save happens inside bake_finished.
	var surface := TriangleMesh.new()
	if not surface.create_from_faces(faces):
		push_error("LedgeDrops could not read triangles from the baked navigation mesh.")
		return
	var long_edges: Array = []
	var short_edges: Array = []
	for edge in boundary:
		if boundary[edge] == null:
			continue
		var a: Vector3 = edge[0]
		var b: Vector3 = edge[1]
		var length := (b - a).slide(UP).length()
		if is_zero_approx(length):
			continue
		if length >= 1.0:
			long_edges.append(edge)
		else:
			short_edges.append(edge)

	for edge in long_edges + short_edges:
		var a: Vector3 = edge[0]
		var b: Vector3 = edge[1]
		var length := a.distance_to(b)
		var outward := (b - a).cross(UP).normalized()
		if outward.dot(boundary[edge] - a) > 0:
			outward = -outward
		var count := ceili(length / link_spacing)
		for i in count:
			var edge_point := a.lerp(b, (i + 0.5) / count)
			var start := nav_point(surface, edge_point - outward * 0.45)
			if not start.is_finite():
				continue
			var end := Vector3.INF
			for angle: float in [0.0, -30.0, 30.0]:
				var direction := outward.rotated(UP, deg_to_rad(angle))
				end = find_landing(surface, start, direction, gravity)
				if end.is_finite():
					break
			if not end.is_finite():
				continue
			var duplicate := false
			for other in links:
				if other.start_position.distance_to(to_local(start)) < 1.0 and other.end_position.distance_to(to_local(end)) < 1.0:
					duplicate = true
					break
				if length < 1.0:
					var other_start := to_global(other.start_position)
					var other_end := to_global(other.end_position)
					if same_nearby_drop(start, end, other_start, other_end):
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

	replace_generated_links(links)


func replace_generated_links(links: Array[NavigationLink3D]) -> void:
	var existing := {}
	var removed: Array[NavigationLink3D] = []
	var next_number := 1
	for child in get_children():
		if child is NavigationLink3D and child.get_meta("generated_drop", false):
			var key := endpoint_key(child)
			if existing.has(key):
				removed.append(child)
			else:
				existing[key] = child
		var number := str(child.name).trim_prefix("Drop")
		if number.is_valid_int():
			next_number = maxi(next_number, number.to_int() + 1)

	var additions: Array[NavigationLink3D] = []
	for link in links:
		var key := endpoint_key(link)
		var old := existing.get(key) as NavigationLink3D
		if old:
			existing.erase(key)
			if (Engine.is_editor_hint() and old.get_script() == link.get_script()
					and old.navigation_layers == link.navigation_layers and old.bidirectional == link.bidirectional
					and old.travel_cost == link.travel_cost):
				link.free()
				continue
			link.name = old.name
			removed.append(old)
		else:
			link.name = "Drop%d" % next_number
			next_number += 1
		additions.append(link)
	removed.append_array(existing.values())
	if removed.is_empty() and additions.is_empty():
		return
	for child in removed:
		remove_child(child)
		child.queue_free()
	for link in additions:
		add_child(link, true)
		link.owner = owner
	if Engine.is_editor_hint():
		var editor := Engine.get_singleton("EditorInterface")
		if editor and owner == editor.get_edited_scene_root():
			editor.mark_scene_as_unsaved()


func endpoint_key(link: NavigationLink3D) -> Array:
	var millimetre := Vector3.ONE * 0.001
	return [link.start_position.snapped(millimetre), link.end_position.snapped(millimetre)]


func nav_point(surface: TriangleMesh, near: Vector3) -> Vector3:
	var band := 2.0 * region.navigation_mesh.cell_height + region.navigation_mesh.cell_size + FLOOR_TOLERANCE
	var hit := surface.intersect_segment(near + UP * band, near - UP * band)
	return hit.get("position", Vector3.INF)


func same_nearby_drop(start: Vector3, end: Vector3, other_start: Vector3, other_end: Vector3) -> bool:
	if absf(start.y - other_start.y) > FLOOR_TOLERANCE:
		return false
	if absf(end.y - other_end.y) > FLOOR_TOLERANCE:
		return false

	var direction := (end - start).slide(UP).normalized()
	var other_direction := (other_end - other_start).slide(UP).normalized()
	return (
		direction.dot(other_direction) >= cos(deg_to_rad(45.0))
		and start.slide(UP).distance_to(other_start.slide(UP)) < link_spacing
		and end.slide(UP).distance_to(other_end.slide(UP)) < link_spacing
	)


func walkable_angle() -> float:
	var body := walker_shape.get_parent() as CharacterBody3D
	return minf(body.floor_max_angle, deg_to_rad(region.navigation_mesh.agent_max_slope))


func ground_hit(point: Vector3, above: float, below: float) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(point + UP * above, point - UP * below, GROUND)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < cos(walkable_angle()) - 0.0001:
		return {}
	return hit


func ground_at(point: Vector3, depth: float) -> Vector3:
	return ground_hit(point, 0.15, depth).get("position", Vector3.INF)


func floor_for_nav_point(point: Vector3) -> Vector3:
	var mesh := region.navigation_mesh
	var above := mesh.cell_size * tan(walkable_angle()) + FLOOR_TOLERANCE
	return ground_hit(point, above, 2.0 * mesh.cell_height + above).get("position", Vector3.INF)


func find_landing(surface: TriangleMesh, start: Vector3, outward: Vector3, gravity: float) -> Vector3:
	var floor_start := floor_for_nav_point(start)
	if not floor_start.is_finite():
		return Vector3.INF
	var delta := 1.0 / Engine.physics_ticks_per_second
	var reach := max_horizontal_speed * (1.0 - safety_margin) * flight_time(max_drop, gravity, delta)
	var best := Vector3.INF
	var best_floor_y := -INF
	var previous_floor := floor_start
	var step_height := region.navigation_mesh.agent_max_climb + STEP * tan(walkable_angle())
	var crossed_edge := false
	var distance := STEP
	while distance <= reach:
		var sample := floor_start + outward * distance
		distance += STEP
		if not crossed_edge:
			var next_floor := ground_hit(Vector3(sample.x, previous_floor.y, sample.z), step_height, step_height)
			if not next_floor.is_empty():
				previous_floor = next_floor.position
				continue
			crossed_edge = true
		var floor_end := ground_at(sample, max_drop + 0.1)
		if not floor_end.is_finite() or floor_start.y - floor_end.y < min_drop:
			continue
		var end := nav_point(surface, floor_end)
		if not end.is_finite():
			continue
		var landing := floor_for_nav_point(end)
		if not landing.is_finite() or absf(landing.y - floor_end.y) > FLOOR_TOLERANCE:
			continue
		if best.is_finite() and landing.y <= best_floor_y + FLOOR_TOLERANCE:
			continue
		if launch_velocity(walker_shape, floor_start, landing, gravity, delta, false, 2.0 * TAKEOFF_TOLERANCE).is_finite():
			best = end
			best_floor_y = landing.y
	return best


func flight_time(drop: float, gravity: float, delta: float) -> float:
	# Gravity is applied before each move, so y(n) = n*dt*v - g*dt^2*n*(n+1)/2.
	var speed := jump_speed - 0.5 * gravity * delta
	return (speed + sqrt(speed * speed + 2.0 * gravity * drop)) / gravity


func launch_velocity(collider: CollisionShape3D, start: Vector3, end: Vector3, gravity: float, delta: float, live := false, entry_allowance := 0.0) -> Vector3:
	if not start.is_finite() or not end.is_finite() or not is_finite(gravity) or not is_finite(delta):
		return Vector3.INF
	var drop := start.y - end.y
	var allowed_rise := max_rise > 0.0 and drop < 0.0 and -drop <= max_rise
	if gravity <= 0 or delta <= 0 or (drop < min_drop and not allowed_rise) or drop > max_drop or not collider.shape is CapsuleShape3D:
		return Vector3.INF
	var direction := (end - start).slide(UP)
	if direction.is_zero_approx():
		return Vector3.INF
	var body := collider.get_parent() as CharacterBody3D
	var turn := Basis.looking_at(direction, UP) * body.global_basis.orthonormalized().inverse()
	var offset := turn * (collider.global_position - body.global_position)
	var capsule := collider.shape as CapsuleShape3D
	var scale3 := collider.global_basis.get_scale().abs()
	var radius := capsule.radius * maxf(scale3.x, scale3.z)
	var half_height := capsule.height * scale3.y * 0.5
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = body.collision_mask if live else GROUND
	query.exclude = [body.get_rid()]
	query.transform = Transform3D(turn * collider.global_basis, Vector3.ZERO)
	var center := supported_center(query, start, offset, radius, half_height, body.safe_margin)
	var finish := supported_center(query, end, offset, radius, half_height, body.safe_margin)
	if not center.is_finite() or not finish.is_finite():
		return Vector3.INF
	if live:
		var actual_y := body.global_position.y + offset.y
		if actual_y < center.y - FLOOR_TOLERANCE:
			return Vector3.INF
		center.y = maxf(center.y, actual_y)
	var supported_drop := center.y - finish.y
	var vertical_speed := jump_speed - 0.5 * gravity * delta
	if supported_drop <= 0.0 and (not allowed_rise or vertical_speed <= 0.0
			or -supported_drop > max_rise or vertical_speed * vertical_speed + 2.0 * gravity * supported_drop <= 0.0):
		return Vector3.INF
	var duration := flight_time(center.y - finish.y, gravity, delta)
	var horizontal := direction / duration
	if horizontal.length() > max_horizontal_speed * (1.0 - safety_margin):
		return Vector3.INF
	var space := get_world_3d().direct_space_state
	query.transform.origin = finish + UP * 0.01
	if not space.intersect_shape(query, 1).is_empty():
		return Vector3.INF
	query.transform.origin = center
	if not space.intersect_shape(query, 1).is_empty() and not landing_contact(query, center, ground_hit(start, 0.15, FLOOR_TOLERANCE)):
		return Vector3.INF
	var velocity := horizontal + UP * jump_speed
	var landing_hit := ground_hit(end, 0.15, FLOOR_TOLERANCE)
	for clearance: float in [0.0, FLOOR_TOLERANCE + entry_allowance]:
		if not clears_arc(query, center, finish, velocity, gravity, delta, duration, landing_hit, clearance):
			return Vector3.INF
	if entry_allowance > 0.0:
		for i in 8:
			var shift := Vector3.RIGHT.rotated(UP, i * TAU / 8.0) * TAKEOFF_TOLERANCE
			var foot := ground_at(start + shift, FLOOR_TOLERANCE)
			if not foot.is_finite() or absf(foot.y - start.y) > FLOOR_TOLERANCE:
				return Vector3.INF
			if not supported_center(query, foot, offset, radius, half_height, body.safe_margin).is_finite():
				return Vector3.INF
	return velocity


func clears_arc(query: PhysicsShapeQueryParameters3D, center: Vector3, finish: Vector3, velocity: Vector3,
		gravity: float, delta: float, duration: float, landing_hit: Dictionary, clearance: float) -> bool:
	var space := get_world_3d().direct_space_state
	var previous := center
	query.transform.origin = center
	query.motion = Vector3.ZERO
	for tick in range(1, ceili(duration / delta) + 1):
		var t := minf(tick * delta, duration)
		var fraction := t / duration
		# A second sweep reserves vertical clearance over lips between the two supported ends.
		var padding := clearance * 4.0 * fraction * (1.0 - fraction)
		var pos := center + velocity * t - UP * (0.5 * gravity * t * (t + delta) + padding)
		query.motion = pos - previous
		var sweep := space.cast_motion(query)
		if sweep.is_empty():
			return false
		if sweep[0] < 1.0:
			var contact := previous + query.motion * sweep[1]
			return contact.distance_to(finish) <= 0.025 and landing_contact(query, contact, landing_hit)
		query.transform.origin = pos
		query.motion = Vector3.ZERO
		if not space.intersect_shape(query, 1).is_empty():
			return pos.distance_to(finish) <= 0.025 and landing_contact(query, pos, landing_hit)
		previous = pos
	return true


# A sweep can touch the destination in the last few millimetres. Check the
# actual floor collider and its normal before counting this as a landing.
func landing_contact(query: PhysicsShapeQueryParameters3D, at: Vector3, floor_hit: Dictionary) -> bool:
	if floor_hit.is_empty():
		return false
	query.transform.origin = at - UP * 0.005
	query.motion = Vector3.ZERO
	var space := get_world_3d().direct_space_state
	for hit in space.intersect_shape(query, 4):
		if hit.rid != floor_hit.rid:
			return false
	var rest := space.get_rest_info(query)
	return not rest.is_empty() and rest.rid == floor_hit.rid and rest.normal.y >= cos(walkable_angle()) - 0.0001


# Find the resting height with the actual upright capsule. Every rim sample
# must also have walkable support near the local tangent plane.
func supported_center(query: PhysicsShapeQueryParameters3D, foot: Vector3, offset: Vector3, radius: float, half_height: float, margin: float) -> Vector3:
	var support := ground_hit(foot, 0.15, FLOOR_TOLERANCE)
	if support.is_empty():
		return Vector3.INF
	var normal: Vector3 = support.normal
	var axis := foot + offset.slide(UP)
	axis.y -= normal.dot(offset.slide(UP)) / normal.y
	var tolerance := region.navigation_mesh.agent_max_climb + FLOOR_TOLERANCE
	var planar := true
	for i in 8:
		var radial := Vector3.RIGHT.rotated(UP, i * TAU / 8.0) * radius
		var rim := axis + radial - UP * normal.dot(radial) / normal.y
		var hit := ground_hit(rim, tolerance, tolerance)
		if hit.is_empty():
			return Vector3.INF
		if absf(hit.position.y - rim.y) > 0.002 or normal.dot(hit.normal) < 0.9999:
			planar = false

	var guess := axis + UP * (half_height + radius * (1.0 / normal.y - 1.0))
	if planar:
		return guess + UP * margin
	# On curved or stepped support find the lowest clear capsule pose with
	# the same overlap query used by the arc. The upper bound must be clear.
	var space := get_world_3d().direct_space_state
	query.motion = Vector3.ZERO
	var low := guess.y - tolerance
	var high := guess.y + tolerance
	query.transform.origin = Vector3(guess.x, high, guess.z)
	if not space.intersect_shape(query, 1).is_empty():
		return Vector3.INF
	query.transform.origin.y = low
	if space.intersect_shape(query, 1).is_empty():
		return Vector3.INF
	for i in 12:
		var middle := (low + high) * 0.5
		query.transform.origin.y = middle
		if space.intersect_shape(query, 1).is_empty():
			high = middle
		else:
			low = middle
	return Vector3(guess.x, high + margin, guess.z)
