class_name EnemyProjectile
extends CharacterBody3D

var direction := Vector3.ZERO
var remaining_range := 0.0
var speed := 0.0
var damage := 0


func launch(origin: Vector3, aim: Vector3, travel: float, metres_per_second: float, hit_damage: int, excluded: Array[RID]) -> void:
	top_level = true
	global_position = origin
	direction = (aim - origin).normalized()
	remaining_range = travel
	speed = metres_per_second
	damage = hit_damage
	for rid in excluded:
		PhysicsServer3D.body_add_collision_exception(get_rid(), rid)
	if direction.is_zero_approx() or speed <= 0.0 or remaining_range <= 0.0:
		queue_free()
		return
	look_at(origin + direction, Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP)


func travel_motion(step: float) -> Vector3:
	return direction * step


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	var step := minf(remaining_range, speed * delta)
	var collision := move_and_collide(travel_motion(step), false, 0.001, true)
	if collision:
		var body := collision.get_collider() as CharacterBody3D
		if body and body.is_in_group(&"player"):
			var player := body.get_node_or_null("player_manager") as Player
			if player:
				player.take_enemy_damage(damage)
		queue_free()
		return
	remaining_range -= step
	if remaining_range <= 0.0:
		queue_free()
