extends EnemyProjectile

const GRAVITY := Vector3.DOWN * 9.8

@onready var shell: MeshInstance3D = $Shell
var launch_velocity := Vector3.ZERO
var flight_time := 0.0


func launch(origin: Vector3, aim: Vector3, travel: float, metres_per_second: float,
		hit_damage: int, excluded: Array[RID]) -> void:
	super.launch(origin, aim, travel, metres_per_second, hit_damage, excluded)
	if is_queued_for_deletion():
		return
	# Reach the aimed position after the same travel time as a straight shot.
	var time_to_target := origin.distance_to(aim) / speed
	launch_velocity = direction * speed - GRAVITY * (0.5 * time_to_target)


func travel_motion(step: float) -> Vector3:
	var delta := step / speed
	var midpoint_velocity := launch_velocity + GRAVITY * (flight_time + 0.5 * delta)
	flight_time += delta
	shell.rotation.x = flight_time * 5.0
	return midpoint_velocity * delta
