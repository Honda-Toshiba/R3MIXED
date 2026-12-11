class_name EnemyRangedAttack
extends Marker3D

const SHOT_MASK := 1 | 2 | 16
const BLOCKED_RETRY := 0.2

var next_shot_time := 0.0
var shooter_bodies: Array[RID] = []


func aim_point(target: CharacterBody3D) -> Vector3:
	var collider := target.get_node_or_null("CollisionShape3D") as CollisionShape3D
	return collider.global_position if collider else target.global_position


func clear_shot(source: Enemy, target: CharacterBody3D, attack: RangedAttackData,
		origin: Vector3 = global_position) -> bool:
	if not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion() or not target.can_process():
		return false
	if not attack or not attack.projectile_scene or attack.projectile_speed <= 0.0:
		return false
	var victim := target.get_node_or_null("player_manager") as Player
	if not victim or victim.health <= 0:
		return false
	var point := aim_point(target)
	if origin.distance_squared_to(point) > attack.attack_range * attack.attack_range:
		return false
	if shooter_bodies.is_empty():
		shooter_bodies.append(source.get_rid())
		if source.ragdoll:
			for child in source.ragdoll.get_children():
				if child is PhysicalBone3D:
					shooter_bodies.append(child.get_rid())
	var ray := PhysicsRayQueryParameters3D.create(origin, point, SHOT_MASK, shooter_bodies)
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.get("collider") == target


func update_attack(source: Enemy, target: CharacterBody3D, attack: RangedAttackData, allowed: bool) -> void:
	var now := source.encounter.simulation_time
	if not allowed or now < next_shot_time or source.data.attack_damage <= 0:
		return
	if not clear_shot(source, target, attack):
		next_shot_time = now + BLOCKED_RETRY
		return
	next_shot_time = now + maxf(0.1, source.data.attack_interval)
	var instance := attack.projectile_scene.instantiate()
	var projectile := instance as EnemyProjectile
	if not projectile:
		instance.free()
		push_error("The ranged projectile scene requires an EnemyProjectile root.")
		return
	source.encounter.get_parent().add_child(projectile)
	projectile.launch(global_position, aim_point(target), attack.attack_range, attack.projectile_speed, source.data.attack_damage, shooter_bodies)
