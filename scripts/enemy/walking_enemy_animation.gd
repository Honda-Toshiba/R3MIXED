extends AnimationTree

@export_group("Visual Turning")
@export_range(0.0, 1080.0, 1.0, "suffix:°/s") var turn_speed := 360.0
@export_range(0.0, 3.0, 0.01, "suffix:m/s") var facing_threshold := 0.15

@export_range(0.0, 10.0, 0.1, "suffix:m") var face_player_distance := 3.0

@export_group("Locomotion")
@export_range(0.0, 3.0, 0.01, "suffix:m/s") var walk_start := 0.25
@export_range(0.0, 3.0, 0.01, "suffix:m/s") var walk_stop := 0.1
@export_range(0.0, 1.0, 0.01, "suffix:s") var idle_delay := 0.15

@onready var model: Node3D = get_parent()
@onready var body: CharacterBody3D = model.get_parent()
@onready var playback: AnimationNodeStateMachinePlayback = get("parameters/playback")

@onready var ready_pose: StringName = &"CombatReady" if tree_root.has_node(&"CombatReady") else &"Idle"

var state: StringName = &"Idle"
var idle_time := 0.0
var facing_player := false
var yaw: float
var target_yaw: float


func _ready() -> void:
	yaw = model.global_rotation.y
	target_yaw = yaw


func _process(delta: float) -> void:
	yaw = rotate_toward(yaw, target_yaw, deg_to_rad(turn_speed) * delta)
	preserve_facing()


# Counter the body's immediate turn without changing the collision capsule.
func preserve_facing() -> void:
	model.rotation.y = yaw - body.global_rotation.y


func update_motion(movement: Vector3, jumping: bool, delta: float, to_player := Vector3.ZERO, holding := false, supporting := false, aiming := false) -> void:
	if state == &"Punch" and not jumping:
		return
	var speed := Vector2(movement.x, movement.z).length()
	var distance := Vector2(to_player.x, to_player.z).length()
	# Keep the arms facing the player when avoidance makes the walker sidestep.
	var limit := face_player_distance + (0.35 if facing_player else 0.0)
	var watching := supporting and speed <= minf(walk_stop, walk_start)
	facing_player = not jumping and distance > 0.1 and (aiming or watching or (face_player_distance > 0.0 and distance <= limit))
	if facing_player:
		target_yaw = atan2(-to_player.x, -to_player.z)
	elif speed > facing_threshold:
		target_yaw = atan2(-movement.x, -movement.z)

	var rest_pose: StringName = ready_pose if supporting or aiming else &"Idle"
	if jumping:
		idle_time = 0.0
		change_state(&"Jump")
	elif holding or (state == &"CombatReady" and facing_player and speed < walk_start):
		idle_time = 0.0
		change_state(ready_pose)
	elif speed > 0.0 and speed >= walk_start:
		idle_time = 0.0
		change_state(&"Walk")
	elif state == &"Walk":
		if speed > minf(walk_stop, walk_start):
			idle_time = 0.0
			return
		idle_time += delta
		if idle_time >= idle_delay:
			change_state(rest_pose)
	else:
		change_state(rest_pose)


func change_state(next: StringName) -> void:
	if state != next:
		state = next
		playback.travel(next)
		if next == &"CombatReady" and playback.get_current_node() != next and playback.get_fading_from_node() != &"":
			playback.next()
