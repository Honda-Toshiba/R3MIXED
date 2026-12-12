extends ShapeCast3D

@export var forearm: PhysicalBone3D
@export var attack_audio: AudioStreamPlayer3D
@export var contact := 22.0 / 60.0
@export var recovery := 0.85
@export var hand_angle := deg_to_rad(28.0)

@onready var walker: WalkingEnemy = get_parent().get_parent()
@onready var hold_reach: ShapeCast3D = walker.get_node("HoldReach")
@onready var anim = get_node_or_null("../AnimationTree")

var ignored_body: CharacterBody3D

var victim: Player
var cooldown := 0.0
var elapsed := 0.0
var pending_hit := false
var held_body: CharacterBody3D
var last_clear_offset := Vector2.ZERO
var missed_reach_time := 0.0


# Body origins can be farther apart than the cast length when the two shapes touch.
func maximum_stop_distance(body: CharacterBody3D, reach: float) -> float:
	var radius := 0.0
	var sphere := shape as SphereShape3D
	if sphere:
		var scale3 := global_basis.get_scale().abs()
		radius = sphere.radius * minf(scale3.x, scale3.z)
	var collider := body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collider and collider.is_inside_tree() and collider.shape is CapsuleShape3D:
		var scale3 := collider.global_basis.get_scale().abs()
		radius += (collider.shape as CapsuleShape3D).radius * minf(scale3.x, scale3.z)
	return maxf(0.0, reach + radius - WalkerApproach.INSET)


func reaches(body: CharacterBody3D) -> bool:
	force_shapecast_update()
	return get_collision_count() == 1 and get_collider(0) == body


func restore_collision() -> void:
	if is_instance_valid(ignored_body) and is_instance_valid(forearm):
		ignored_body.remove_collision_exception_with(forearm)
	ignored_body = null


func _exit_tree() -> void:
	restore_collision()


func keep_position(body: CharacterBody3D, offset: Vector3, delta: float) -> bool:
	var horizontal := Vector2(offset.x, offset.z).length()
	var dimensions := Vector2(horizontal, offset.y)
	if not hold_reach.shape:
		return reaches(body)
	var direction := body.global_position - hold_reach.global_position
	direction.y = 0.0
	if not direction.is_zero_approx():
		hold_reach.global_rotation.y = atan2(-direction.x, -direction.z)
	hold_reach.force_shapecast_update()
	if hold_reach.get_collision_count() > 0:
		if hold_reach.get_collision_count() != 1 or hold_reach.get_collider(0) != body:
			return false
		last_clear_offset = dimensions
		missed_reach_time = 0.0
		return true

	missed_reach_time += delta
	var stats := walker.movement_data
	if (missed_reach_time >= stats.hold_grace or horizontal > last_clear_offset.x + stats.hold_slack
			or absf(offset.y - last_clear_offset.y) > stats.hold_slack):
		return false
	var ray := PhysicsRayQueryParameters3D.create(hold_reach.global_position,
			hold_reach.global_position + direction, WalkerApproach.GROUND)
	return walker.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func cancel(next: StringName = &"Idle") -> void:
	restore_collision()
	if anim.state in [&"Punch", &"CombatReady"]:
		anim.change_state(next)
	rotation.y = 0.0
	victim = null
	pending_hit = false
	elapsed = 0.0


# True while this walker should plant its feet for melee.
func update_attack(delta: float, grounded: bool, allow_new_swing := true) -> bool:
	cooldown = maxf(0.0, cooldown - delta)
	var body := walker.player_body
	var stats := walker.movement_data
	if (not grounded or walker.health <= 0 or walker.is_queued_for_deletion()
			or stats.attack_damage <= 0 or not anim.active or not body.can_process()):
		cancel()
		return false

	if anim.state == &"Punch":
		elapsed += delta
		if (not is_instance_valid(victim) or victim.get_parent() != body
				or victim.is_queued_for_deletion() or (pending_hit and victim.health <= 0)
				or elapsed > 1.15):
			cancel()
			return false
		if anim.playback.get_current_node() == &"Punch":
			var time: float = anim.playback.get_current_play_position()
			if pending_hit and time >= contact:
				pending_hit = false
				if time <= contact + 0.1 and reaches(body):
					victim.take_melee_damage(stats.attack_damage)
			if time >= recovery:
				cancel(anim.ready_pose)
		if anim.state == &"Punch":
			return true

	if not allow_new_swing:
		return false
	if anim.state not in [&"Idle", &"Walk", &"CombatReady"]:
		return false
	var player := body.get_node_or_null("player_manager") as Player
	if not player or player.is_queued_for_deletion() or player.health <= 0:
		cancel()
		return false
	var offset := body.global_position - walker.global_position
	if offset.y < WalkingEnemy.MIN_TARGET_HEIGHT:
		return false
	var hand_reaches := reaches(body)
	if walker.nav_agent.holding_melee and held_body == body:
		if not keep_position(body, offset, delta):
			return false
	else:
		if not hand_reaches or not walker.nav_agent.can_plant_here():
			return false
		held_body = body
		last_clear_offset = Vector2(Vector2(offset.x, offset.z).length(), offset.y)
		missed_reach_time = 0.0
	if not hand_reaches or not is_zero_approx(cooldown):
		return true
	var current: StringName = anim.playback.get_current_node()
	var fading: StringName = anim.playback.get_fading_from_node()
	if current not in [&"Idle", &"Walk", &"CombatReady"] or fading not in [&"", &"Idle", &"Walk", &"CombatReady"]:
		return true
	if not player.try_begin_melee():
		return true

	if is_instance_valid(forearm) and forearm not in body.get_collision_exceptions():
		body.add_collision_exception_with(forearm)
		ignored_body = body
	victim = player
	cooldown = stats.attack_interval
	pending_hit = true
	rotation.y = -hand_angle
	anim.target_yaw = atan2(-offset.x, -offset.z) + hand_angle
	anim.change_state(&"Punch")
	if fading != &"":
		anim.playback.next()
	if attack_audio != null:
		attack_audio.play()
	return true
