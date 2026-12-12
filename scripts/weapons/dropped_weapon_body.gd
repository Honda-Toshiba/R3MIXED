extends RigidBody3D

var previous_center := Vector3.INF
var crossing := PhysicsRayQueryParameters3D.new()

func _ready() -> void:
	previous_center = global_position
	crossing.collision_mask = Enemy.GROUND_MASK

# Thin rotating parts can miss a thin floor even with continuous detection.
# Sleeping bodies do no work. Rising or stationary drops need no ground ray.
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var pose := state.transform
	if previous_center.is_finite() and pose.origin.y < previous_center.y - 0.0001:
		crossing.from = previous_center
		crossing.to = pose.origin
		var hit := state.get_space_state().intersect_ray(crossing)
		if not hit.is_empty() and hit.normal.y > 0.25:
			var normal: Vector3 = hit.normal
			var depth := 0.0
			for node in get_children():
				var collider := node as CollisionShape3D
				if not collider or not collider.shape is BoxShape3D:
					continue
				var size: Vector3 = collider.shape.size
				var box := AABB(-size * 0.5, size)
				for i in 8:
					var corner := pose * (collider.transform * box.get_endpoint(i))
					depth = maxf(depth, normal.dot(Vector3(hit.position) - corner))
			pose.origin += normal * (depth + 0.015)
			state.transform = pose
			state.linear_velocity = state.linear_velocity.slide(normal)
			state.angular_velocity *= 0.5
	previous_center = pose.origin
