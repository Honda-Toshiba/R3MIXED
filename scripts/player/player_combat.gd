extends Node

signal weapon_swung()
signal damage_dealt(amount: int, critical: bool)
signal enemy_hit(enemy: Enemy, amount: int, critical: bool)

const BLOOD_SPLATTER := preload("res://scenes/effects/blood_splatter.tscn")
const IMPATIENCE_EXPLOSION := preload("res://scenes/effects/impatience_explosion.tscn")
const WeaponSwingSmear = preload("res://scripts/effects/weapon_swing_smear.gd")
const CameraShake = preload("res://scripts/player/player_camera_shake.gd")

@export var player: Player
@export var hitbox: Area3D
@export var strike_shape: CollisionShape3D
@export var camera: Camera3D
@export var enemy_card: EnemyCard
@onready var enemy_card_timer: Timer = $enemy_card_timer
@export var anim_tree: AnimationTree
@export var weapon_smear: WeaponSwingSmear
@onready var anim_state: AnimationNodeStateMachinePlayback = anim_tree.get("parameters/playback")
var can_attack: bool = true
var _was_attacking: bool = false
var _attack_speed: float = -1.0

func _ready() -> void:
	enemy_card_timer.timeout.connect(_on_timer_timeout)
	player.slot_changed.connect(_update_attack_speed)
	player.inventory.weapons_changed.connect(_update_attack_speed)
	_update_attack_speed()


# Main combat functionality

func attack(swing_direction: float = 1.0) -> void:
	if player.is_dead or player.get_current_weapon() == null:
		return
	weapon_swung.emit()
	if camera is CameraShake:
		camera.shake_attack(swing_direction, player.get_attack_speed_multiplier())
	var damaged_enemies: Array[Enemy] = []

	for body in hitbox.get_overlapping_bodies():
		if body.has_method(&"hit_wreck"):
			body.hit_wreck(camera.global_position, -camera.global_basis.z, swing_direction)
			continue
		var enemy := find_enemy(body)

		if enemy == null or enemy.is_dead or enemy in damaged_enemies:
			continue

		damaged_enemies.append(enemy)
		damage_enemy(enemy, player.get_current_weapon().damage)

	if not strike_shape or strike_shape.disabled or not strike_shape.shape:
		return
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = strike_shape.shape
	query.transform = strike_shape.global_transform
	query.collision_mask = Enemy.RAGDOLL_LAYER
	var origin := camera.global_position
	var forward := (-camera.global_basis.z).slide(Vector3.UP)
	var across := camera.global_basis.x.slide(Vector3.UP) * signf(swing_direction)
	var direction := forward + across * 0.65 + Vector3.UP * 0.12

	# Resolve the strike's captured pose even when the player aims and clicks in one tick.
	await get_tree().physics_frame
	var corpses: Dictionary[Enemy, PhysicalBone3D] = {}
	var space := camera.get_world_3d().direct_space_state
	for hit in space.intersect_shape(query, 128):
		var bone := hit.collider as PhysicalBone3D
		var corpse := find_enemy(bone)
		if corpse and corpse not in damaged_enemies:
			corpse.collect_ragdoll_contact(corpses, bone, origin)
	for corpse in corpses:
		corpse.react_to_swing(corpses[corpse], direction)

func damage_enemy(enemy: Enemy, value: int) -> void:
	if enemy.health <= 0 or enemy.is_queued_for_deletion():
		return
	var critical := value > 0 and player.roll_crit()
	var scaled_damage := value * Playtest.damage_multiplier * player.get_weapon_damage_multiplier()
	scaled_damage *= enemy.get_incoming_weapon_damage_multiplier(player.get_current_weapon())
	if critical:
		scaled_damage *= player.get_crit_damage_multiplier()
	var damage := roundi(scaled_damage)
	_apply_enemy_damage(enemy, damage, critical)

func detonate_fodder_marks(damage: int) -> void:
	var targets: Array[Enemy] = []
	for marker in get_tree().get_nodes_in_group(&"fodder_markers"):
		var enemy := marker.get_parent() as Enemy
		if marker.is_active() and enemy != null and not enemy.is_dead and enemy.health > 0 and not enemy.is_queued_for_deletion() and enemy not in targets:
			targets.append(enemy)
	# Consume all marks first so their normal 2x hit bonus cannot multiply the blast.
	for enemy in targets:
		enemy.clear_fodder_mark()
	for enemy in targets:
		_spawn_impatience_explosion(enemy)
		_apply_enemy_damage(enemy, damage * Playtest.damage_multiplier, false)

func _spawn_impatience_explosion(enemy: Enemy) -> void:
	if not is_instance_valid(enemy) or enemy.is_dead or enemy.health <= 0 or enemy.is_queued_for_deletion():
		return
	var hit_position := enemy.global_position
	var collider := enemy.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collider != null:
		hit_position = collider.global_position
	var explosion := IMPATIENCE_EXPLOSION.instantiate() as Node3D
	# The level owns the burst so a killing hit cannot remove it with the enemy.
	get_tree().current_scene.add_child(explosion)
	explosion.global_transform = Transform3D(Basis.IDENTITY, hit_position)

func _apply_enemy_damage(enemy: Enemy, damage: int, critical: bool) -> void:
	if not is_instance_valid(enemy) or enemy.is_dead or enemy.health <= 0 or enemy.is_queued_for_deletion():
		return
	if damage > 0:
		enemy.alert_to_player(player.get_parent() as CharacterBody3D)
		_spawn_blood_splatter(enemy)
		var effective_damage := enemy.incoming_damage(damage)
		damage_dealt.emit(effective_damage, critical)
		enemy_hit.emit(enemy, effective_damage, critical)
	var previous_hp := enemy.health
	enemy.take_damage(damage)
	RunStats.record_strike(previous_hp - maxi(enemy.health, 0), enemy.is_dead)

func _spawn_blood_splatter(enemy: Enemy) -> void:
	var hit_position := enemy.global_position
	var collider := enemy.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collider != null:
		hit_position = collider.global_position

	# Spray through the enemy, away from the player, with a small upward kick.
	var away_direction := hit_position - camera.global_position
	away_direction.y = 0.0
	if away_direction.is_zero_approx():
		away_direction = -camera.global_basis.z
		away_direction.y = 0.0
	if away_direction.is_zero_approx():
		away_direction = Vector3.FORWARD
	away_direction = away_direction.normalized()

	var blood := BLOOD_SPLATTER.instantiate() as CPUParticles3D
	# Keep the burst alive if this hit kills or moves the enemy.
	get_tree().current_scene.add_child(blood)
	blood.global_transform = Transform3D(Basis.IDENTITY, hit_position + away_direction * 0.2)
	blood.direction = (away_direction + Vector3.UP * 0.22).normalized()
	blood.restart()

func allow_attack() -> void:
	can_attack = true

func start_weapon_smear() -> void:
	if player.get_current_weapon() != null and is_instance_valid(weapon_smear):
		weapon_smear.start_swing()

func stop_weapon_smear() -> void:
	if is_instance_valid(weapon_smear):
		weapon_smear.stop_swing()

func _process(_delta: float) -> void:
	_update_attack_speed()
	# Also stop emission if an attack animation is interrupted.
	var attacking := anim_state.get_current_node() in [&"anim_player_arms_attack_1", &"anim_player_arms_attack_2"]
	if not attacking:
		stop_weapon_smear()
		if _was_attacking and camera is CameraShake:
			camera.stop_attack_motion()
	_was_attacking = attacking

func _update_attack_speed(_slot: int = -1) -> void:
	var speed := player.get_attack_speed_multiplier()
	if is_equal_approx(speed, _attack_speed):
		return
	_attack_speed = speed
	anim_tree.set("parameters/anim_player_arms_attack_1/Speed/scale", speed)
	anim_tree.set("parameters/anim_player_arms_attack_2/Speed/scale", speed)

# HUD Elements

	# Cast ray to detect if looking at enemy
func _physics_process(_delta: float) -> void:
	var hit := look_raycast()

	if hit.is_empty():
		return
	var enemy := find_enemy(hit.collider)

	if enemy == null or enemy.is_in_group(&"boss"):
		return

	enemy_card.show_card(enemy)
	enemy_card_timer.start()

# Return the enemy node the player is looking at
func find_enemy(node: Node) -> Enemy:
	return Enemy.from_collider(node)


const ray_length: float = 40.0

func look_raycast() -> Dictionary:
	var from := camera.global_position
	var to := from + (-camera.global_transform.basis.z) * ray_length

	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.collision_mask = 1 << (5 - 1)         # only layer 5

	var space := camera.get_world_3d().direct_space_state
	return space.intersect_ray(query)

func _on_timer_timeout() -> void:
	enemy_card.hide_card()


# Input handling

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("attack"):
		if not can_attack:
			return
		_update_attack_speed()
		var second_swing := anim_state.get_current_node() == &"anim_player_arms_attack_1"
		if second_swing:
			anim_state.travel(&"anim_player_arms_attack_2")
		else:
			anim_state.travel(&"anim_player_arms_attack_1")
		can_attack = false
		attack(-1.0 if second_swing else 1.0)
