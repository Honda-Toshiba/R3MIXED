extends Sprite3D

const ICON := preload("res://assets/textures/ui/abilities/tex_ui_hud_abl_fodder_marker.png")

var _lifetime: Timer
var _target: Node3D
var _height_above_target: float

func _init() -> void:
	name = "FodderMarker"
	texture = ICON
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fixed_size = false
	pixel_size = 0.0018
	no_depth_test = true
	shaded = false
	render_priority = 127
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_disable_scale(true)
	_lifetime = Timer.new()
	_lifetime.name = "Lifetime"
	_lifetime.one_shot = true
	_lifetime.timeout.connect(clear)
	add_child(_lifetime)

func _ready() -> void:
	add_to_group(&"fodder_markers")
	_target = get_parent() as Node3D
	_height_above_target = position.y * _target.global_basis.get_scale().y
	# Follow the enemy's position without inheriting its turns or animation sway.
	top_level = true
	global_basis = Basis.IDENTITY
	_follow_target()

func _process(_delta: float) -> void:
	_follow_target()

func _follow_target() -> void:
	global_position = _target.global_position + Vector3.UP * _height_above_target

func refresh(duration: float) -> void:
	_lifetime.start(duration)

func is_active() -> bool:
	return not is_queued_for_deletion() and _lifetime.time_left > 0.0

func clear() -> void:
	hide()
	_lifetime.stop()
	queue_free()
