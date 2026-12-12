extends RigidBody3D

func hit_wreck(origin: Vector3, forward: Vector3, swing: float) -> void:
	var across := forward.cross(Vector3.UP).normalized() * signf(swing)
	var impulse := (forward + across * 0.45 + Vector3.UP * 0.35).normalized() * mass * 3.7
	var point := (origin - global_position).limit_length(2.4)
	apply_impulse(impulse, point)

func push_wreck(wish_velocity: Vector3, normal: Vector3, point: Vector3, delta: float) -> void:
	if normal.y > 0.65:
		if wish_velocity.length_squared() > 1.0:
			apply_impulse(Vector3.DOWN * mass * 2.0 * delta, point - global_position)
		return
	var into := -normal.slide(Vector3.UP).normalized()
	var effort := wish_velocity.dot(into)
	if effort < 0.1:
		return
	# Sliding into a wall reduces the walker to its first acceleration step.
	# Give sustained contact enough force to overcome static floor friction.
	var desired_speed := clampf(effort, 2.0, 3.8)
	var deficit := maxf(0.0, desired_speed - linear_velocity.dot(into))
	apply_impulse(into * deficit * mass * 9.0 * delta, point - global_position)
