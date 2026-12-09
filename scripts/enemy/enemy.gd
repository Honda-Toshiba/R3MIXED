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

func _ready() -> void:
	health = data.max_health

func find_target() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("player") as CharacterBody3D

# Health and Death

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
