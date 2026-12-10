extends ShapeCast3D

@export var forearm: PhysicalBone3D
@export var attack_audio: AudioStreamPlayer3D
@export var contact := 22.0 / 60.0
@export var recovery := 0.85
@export var hand_angle := deg_to_rad(28.0)

@onready var walker: WalkingEnemy = get_parent().get_parent()
@onready var anim = get_node_or_null("../AnimationTree")

var ignored_body: CharacterBody3D

var victim: Player
var cooldown := 0.0
var elapsed := 0.0
var pending_hit := false


func reaches(body: CharacterBody3D) -> bool:
	force_shapecast_update()
	return get_collision_count() == 1 and get_collider(0) == body


func restore_collision() -> void:
	if is_instance_valid(ignored_body) and is_instance_valid(forearm):
		ignored_body.remove_collision_exception_with(forearm)
	ignored_body = null


func _exit_tree() -> void:
	restore_collision()


func cancel() -> void:
	restore_collision()
	if anim.state == &"Punch":
		anim.change_state(&"Idle")
	rotation.y = 0.0
	victim = null
	pending_hit = false
	elapsed = 0.0


func update_attack(delta: float, grounded: bool, stopped: bool) -> bool:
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
				cancel()
				return false
		return true

	if not stopped or not is_zero_approx(cooldown) or anim.state == &"Jump":
		return false
	if anim.playback.get_current_node() != anim.state or anim.playback.get_fading_from_node() != &"":
		return false
	if walker.nav_agent.destination.is_finite() and walker.nav_agent.outer:
		return false
	var player := body.get_node_or_null("player_manager") as Player
	if not player or player.is_queued_for_deletion() or player.health <= 0:
		return false
	var offset := body.global_position - walker.global_position
	if not walker.in_stopping_range(offset) or not reaches(body) or not player.try_begin_melee():
		return false

	if is_instance_valid(forearm) and forearm not in body.get_collision_exceptions():
		body.add_collision_exception_with(forearm)
		ignored_body = body
	victim = player
	cooldown = stats.attack_interval
	pending_hit = true
	rotation.y = -hand_angle
	anim.target_yaw = atan2(-offset.x, -offset.z) + hand_angle
	anim.change_state(&"Punch")
	if attack_audio != null:
		attack_audio.play()
	return true
