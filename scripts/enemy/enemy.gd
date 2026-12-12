class_name Enemy
extends CharacterBody3D

@export var data: EnemyData
@export var ragdoll: PhysicalBoneSimulator3D

@export_group("Ragdoll Contact")
@export_range(0.0, 8.0, 0.1, "suffix:m/s") var step_speed := 1.8
@export_range(0.0, 8.0, 0.1, "suffix:m/s") var swing_speed := 2.2

const GROUND_MASK := 1
const RAGDOLL_LAYER := 1 << 6
const BODY_FOLLOW := 0.5

var step_cooldown: SceneTreeTimer
var swing_cooldown: SceneTreeTimer

var health: int
var is_dead := false

const Coordinator = preload("res://scripts/enemy/enemy_group_coordinator.gd")
const FodderMarker = preload("res://scripts/effects/fodder_marker.gd")
enum Role { DORMANT, SUPPORT, ATTACK }

var _fodder_marker: FodderMarker
var encounter: Coordinator
var encounter_role := Role.DORMANT
var support_goal := Vector3.INF
@onready var detector: Area3D = $DetectionArea


func _ready() -> void:
	health = data.max_health
	var sphere: SphereShape3D = detector.get_node("CollisionShape3D").shape
	detector.set_disable_scale(true)
	sphere.radius = data.detection_range
	detector.body_entered.connect(_on_detection)
	# A level owns its coordinator, including when a level is instanced in a test.
	var level: Node = self
	while level.get_parent() and not level.get_parent() is Viewport:
		level = level.get_parent()
	if level == self:
		level = get_viewport()
	encounter = level.get_meta(&"enemy_group_coordinator", null) if level.has_meta(&"enemy_group_coordinator") else null
	if not encounter:
		encounter = Coordinator.new()
		encounter.name = "EnemyGroupCoordinator"
		level.set_meta(&"enemy_group_coordinator", encounter)
		level.add_child.call_deferred(encounter)
	encounter.register(self)
	# Overlap signals arrive on physics sync. Seed an already-inside spawn once.
	var initial_player := find_target()
	if initial_player and global_position.distance_squared_to(initial_player.global_position) <= data.detection_range ** 2:
		alert_to_player(initial_player)
	tree_exiting.connect(_leave_encounter)


func _on_detection(body: Node3D) -> void:
	if body is CharacterBody3D and body.is_in_group("player"):
		alert_to_player(body)


func alert_to_player(body: CharacterBody3D) -> void:
	if is_instance_valid(encounter) and not is_dead:
		encounter.detect(self, body)


func set_encounter_role(role: Role, _player: CharacterBody3D) -> void:
	encounter_role = role
	support_goal = Vector3.INF
	detector.set_deferred("monitoring", role == Role.DORMANT)


func set_support_goal(goal: Vector3) -> void:
	support_goal = goal


func can_engage() -> bool:
	return false


func encounter_navigation_layers() -> int:
	return 1


func encounter_spacing() -> float:
	return 1.5


func _leave_encounter() -> void:
	if is_instance_valid(encounter):
		encounter.remove(self)

func find_target() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("player") as CharacterBody3D

# Health and Death

func apply_fodder_mark(duration: float = 30.0) -> void:
	if is_dead or health <= 0 or is_queued_for_deletion() or not is_inside_tree() or duration <= 0.0:
		return
	if not is_instance_valid(_fodder_marker) or _fodder_marker.is_queued_for_deletion():
		_fodder_marker = FodderMarker.new()
		_fodder_marker.position = Vector3(0.0, 1.35, 0.0)
		var collider := get_node_or_null("CollisionShape3D") as CollisionShape3D
		if collider != null and collider.shape != null:
			var bounds := collider.transform * collider.shape.get_debug_mesh().get_aabb()
			_fodder_marker.position = Vector3(0.0, bounds.end.y + 0.35, 0.0)
		add_child(_fodder_marker)
	_fodder_marker.refresh(duration)

func has_fodder_mark() -> bool:
	return is_instance_valid(_fodder_marker) and _fodder_marker.is_active()

func clear_fodder_mark() -> void:
	if is_instance_valid(_fodder_marker):
		_fodder_marker.clear()
	_fodder_marker = null

func get_incoming_weapon_damage_multiplier(weapon: Weapon) -> float:
	if has_fodder_mark() and weapon != null and weapon.head != null and weapon.head.id != &"head_namsa":
		return 2.0
	return 1.0

func take_damage(value: int) -> void:
	if is_dead:
		return
	health -= value
	if health <= 0:
		die()

func die() -> void:
	if is_dead:
		return
	is_dead = true
	clear_fodder_mark()
	# Quests count kills by enemy type, e.g. "killed:enemytype_zombie_goon".
	QuestManager.report_event(StringName("killed:" + String(data.id)))
	_leave_encounter()
	detector.set_deferred("monitoring", false)
	health = 0
	stop_living_behavior()
	drop_weapon()
	if ragdoll == null:
		queue_free()
		return
	collision_layer = 0
	collision_mask = 0
	start_ragdoll.call_deferred(velocity)

func stop_living_behavior() -> void:
	set_physics_process(false)
	set_process_unhandled_input(false)

func start_ragdoll(inherited_velocity: Vector3) -> void:
	ragdoll.physical_bones_start_simulation()
	for child in ragdoll.get_children():
		var bone := child as PhysicalBone3D
		if bone:
			bone.collision_layer = RAGDOLL_LAYER
			bone.collision_mask = GROUND_MASK
			bone.linear_velocity = inherited_velocity

static func from_collider(node: Node) -> Enemy:
	while node != null and not node is Enemy:
		node = node.get_parent()
	return node as Enemy

# Several bones can overlap the same foot or weapon. Choose one per body.
func collect_ragdoll_contact(contacts: Dictionary[Enemy, PhysicalBone3D], collider: Node3D, origin: Vector3) -> void:
	var bone := collider as PhysicalBone3D
	if not is_dead or not bone or bone.get_parent() != ragdoll or not bone.is_simulating_physics():
		return
	var point := bone_center(bone)
	var nearest := contacts.get(self) as PhysicalBone3D
	if nearest and origin.distance_squared_to(bone_center(nearest)) <= origin.distance_squared_to(point):
		return
	var ray := PhysicsRayQueryParameters3D.create(origin, point, GROUND_MASK)
	ray.hit_from_inside = true
	if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		contacts[self] = bone

# Each physical bone has one collider. Its center can be offset from the joint.
func bone_center(bone: PhysicalBone3D) -> Vector3:
	var owner_id := bone.shape_find_owner(0)
	return bone.to_global(bone.shape_owner_get_transform(owner_id).origin)

func react_to_step(bone: PhysicalBone3D, motion: Vector3, foot_position: Vector3) -> void:
	if step_cooldown and step_cooldown.time_left > 0.0:
		return
	var direction := motion.slide(Vector3.UP)
	if direction.length_squared() < 0.04:
		direction = (bone_center(bone) - foot_position).slide(Vector3.UP)
	if direction.is_zero_approx():
		direction = -global_basis.z.slide(Vector3.UP)
	var speed := minf(motion.length() * 0.8, step_speed)
	nudge_ragdoll(bone, direction.normalized() + Vector3.UP * 0.08, speed)
	step_cooldown = get_tree().create_timer(0.35, false, true)

func react_to_swing(bone: PhysicalBone3D, direction: Vector3) -> void:
	if swing_cooldown and swing_cooldown.time_left > 0.0:
		return
	nudge_ragdoll(bone, direction, swing_speed)
	swing_cooldown = get_tree().create_timer(0.16, false, true)

func nudge_ragdoll(contact: PhysicalBone3D, direction: Vector3, speed: float) -> void:
	var strength := data.ragdoll_strength
	if strength <= 0.0:
		return
	var extra_lift := 0.1 * maxf(strength - 1.0, 0.0)
	var axis := (direction.normalized() + Vector3.UP * extra_lift).normalized()
	var contact_speed := speed * strength
	for child in ragdoll.get_children():
		var bone := child as PhysicalBone3D
		if not bone or not bone.is_simulating_physics():
			continue
		var target := contact_speed if bone == contact else contact_speed * BODY_FOLLOW
		var added_speed := clampf(target - bone.linear_velocity.dot(axis), 0.0, target)
		if added_speed > 0.0:
			bone.apply_central_impulse(axis * added_speed * bone.mass)

func drop_weapon() -> Weapon:
	var weapon = Weapon.create_drop(data.head_pool, data.tail_pool, data.odds_head, data.odds_tail)
	var model = Weapon.build_model(weapon)
	get_tree().current_scene.add_child(model)
	
	model.global_position = global_position
	model.rotation = Vector3(
		randf_range(0.0, TAU),
		randf_range(0.0, TAU),
		randf_range(0.0, TAU)
	)
	launch_random(model)
	
	return weapon

# For testing
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_E:
			drop_weapon()

# Helpers

const LAUNCH_FORCE := 8.0

func launch_random(body: RigidBody3D) -> void:
	var dir := Vector3(
		randf_range(-1.0, 1.0),
		randf_range(0.3, 1.0),    # bias upward so it pops out of the ground
		randf_range(-1.0, 1.0)
	).normalized()
	body.apply_central_impulse(dir * LAUNCH_FORCE)
