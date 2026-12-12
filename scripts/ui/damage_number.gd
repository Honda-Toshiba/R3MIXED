extends Label

const CRIT_COLOR := Color(1.0, 0.12, 0.10, 1.0)
const HEAL_COLOR := Color(0.2, 1.0, 0.35, 1.0)

@export_range(0.1, 2.0) var lifetime: float = 0.9
@export var gravity: float = 780.0
@export_range(0.01, 0.2) var pop_duration: float = 0.08
@export_range(1.0, 2.0) var peak_scale: float = 1.35
@export_range(0.1, 1.0) var end_scale: float = 0.45

var _origin: Vector2
var _velocity: Vector2
var _elapsed: float = 0.0

@onready var _normal_color := get_theme_color("font_color")

func _ready() -> void:
	set_process(false)

func launch(amount: int, screen_center: Vector2, critical: bool = false) -> void:
	launch_text(str(amount), screen_center, critical)

func launch_healing(amount: int, screen_center: Vector2) -> void:
	launch_text("+" + str(amount), screen_center)
	add_theme_color_override("font_color", HEAL_COLOR)

func launch_text(message: String, screen_center: Vector2, critical: bool = false) -> void:
	text = message
	add_theme_color_override("font_color", CRIT_COLOR if critical else _normal_color)
	reset_size()
	pivot_offset = size * 0.5
	scale = Vector2.ONE * 0.65
	_origin = screen_center - size * 0.5
	position = _origin
	var direction := -1.0 if randf() < 0.5 else 1.0
	_velocity = Vector2(direction * randf_range(110.0, 240.0), randf_range(-330.0, -240.0))
	_elapsed = 0.0
	modulate.a = 1.0
	set_process(true)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= lifetime:
		queue_free()
		return
	# Evaluate a parabola directly, keeping the arc consistent at any frame rate.
	position = _origin + _velocity * _elapsed + Vector2(0.0, 0.5 * gravity * _elapsed * _elapsed)
	var pop_time := minf(pop_duration, lifetime * 0.25)
	var current_scale: float
	if _elapsed < pop_time:
		var progress := _elapsed / pop_time
		current_scale = lerpf(0.65, peak_scale, 1.0 - pow(1.0 - progress, 3.0))
	else:
		current_scale = lerpf(peak_scale, end_scale, smoothstep(pop_time, lifetime, _elapsed))
	scale = Vector2.ONE * current_scale
	modulate.a = 1.0 - smoothstep(lifetime * 0.5, lifetime, _elapsed)
