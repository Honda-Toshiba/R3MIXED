extends Camera3D

@export_range(0.0, 20.0) var shoulder_roll_degrees: float = 8.0
@export_range(0.0, 15.0) var torso_twist_degrees: float = 5.0
@export_range(0.0, 15.0) var forward_dip_degrees: float = 4.5
@export_range(0.0, 0.3) var sideways_sway: float = 0.12
@export_range(0.0, 0.2) var forward_lean: float = 0.08
@export_range(0.0, 0.2) var downward_dip: float = 0.055

@onready var swing_camera: Camera3D = $SwingCamera

var _rest_transform: Transform3D
var _swing_tween: Tween
var _recovering: bool = false

func _ready() -> void:
	_rest_transform = swing_camera.transform
	swing_camera.cull_mask = cull_mask
	swing_camera.fov = fov
	swing_camera.near = near
	swing_camera.far = far
	swing_camera.keep_aspect = keep_aspect
	swing_camera.environment = environment
	swing_camera.attributes = attributes
	swing_camera.make_current()

func shake_attack(direction: float = 1.0, speed_multiplier: float = 1.0) -> void:
	_cancel_tween()
	_recovering = false
	var sign_direction := -1.0 if direction < 0.0 else 1.0
	var second_swing := direction < 0.0
	var windup_time := 0.13 if second_swing else 0.08
	var strike_time := 0.10 if second_swing else 0.06
	var recovery_time := 0.44 if second_swing else 0.36
	var follow_position := Vector3(sign_direction * sideways_sway, -downward_dip, -forward_lean)
	var follow_rotation := Vector3(
		deg_to_rad(-forward_dip_degrees),
		deg_to_rad(sign_direction * torso_twist_degrees),
		deg_to_rad(sign_direction * shoulder_roll_degrees)
	)

	# Load the shoulder, drive through the swing, then spring back and settle.
	# A combo starts from the current pose instead of snapping back to neutral.
	_swing_tween = create_tween()
	_swing_tween.set_speed_scale(maxf(speed_multiplier, 0.01))
	_add_pose(-follow_position * 0.35, -follow_rotation * 0.35, windup_time, Tween.EASE_OUT)
	_add_pose(follow_position, follow_rotation, strike_time, Tween.EASE_IN)
	_add_pose(-follow_position * 0.10, -follow_rotation * 0.10, recovery_time * 0.6, Tween.EASE_OUT)
	_add_pose(Vector3.ZERO, Vector3.ZERO, recovery_time * 0.4, Tween.EASE_IN_OUT)
	_swing_tween.finished.connect(_finish_motion)

func _add_pose(offset: Vector3, angles: Vector3, duration: float, easing: Tween.EaseType) -> void:
	var target_position := _rest_transform.origin + offset
	var target_rotation := _rest_transform.basis.get_euler() + angles
	_swing_tween.tween_property(swing_camera, "position", target_position, duration).set_trans(Tween.TRANS_CUBIC).set_ease(easing)
	_swing_tween.parallel().tween_property(swing_camera, "rotation", target_rotation, duration).set_trans(Tween.TRANS_CUBIC).set_ease(easing)

func stop_attack_motion() -> void:
	if _recovering or _swing_tween == null or not _swing_tween.is_running():
		return
	_cancel_tween()
	_recovering = true
	_swing_tween = create_tween()
	_add_pose(Vector3.ZERO, Vector3.ZERO, 0.12, Tween.EASE_OUT)
	_swing_tween.finished.connect(_finish_motion)

func _finish_motion() -> void:
	swing_camera.transform = _rest_transform
	_recovering = false
	_swing_tween = null

func _cancel_tween() -> void:
	if _swing_tween != null:
		_swing_tween.kill()
		_swing_tween = null

func _exit_tree() -> void:
	_cancel_tween()
	if is_instance_valid(swing_camera):
		swing_camera.transform = _rest_transform
