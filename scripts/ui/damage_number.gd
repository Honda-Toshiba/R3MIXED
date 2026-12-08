extends Label

@export_range(0.1, 2.0) var lifetime: float = 0.9
@export var gravity: float = 780.0

var _origin: Vector2
var _velocity: Vector2
var _elapsed: float = 0.0

func _ready() -> void:
	set_process(false)

func launch(amount: int, screen_center: Vector2) -> void:
	text = str(amount)
	reset_size()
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
	modulate.a = 1.0 - smoothstep(lifetime * 0.5, lifetime, _elapsed)
