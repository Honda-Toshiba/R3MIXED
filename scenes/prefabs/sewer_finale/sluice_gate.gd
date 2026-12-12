extends AnimatableBody3D

@export var lift_height := 10.5
var _closed_y: float
var _motion: Tween

func _ready() -> void:
	_closed_y = position.y

func set_open(open: bool, immediate := false) -> void:
	if _motion:
		_motion.kill()
	var target := _closed_y + (lift_height if open else 0.0)
	if immediate:
		position.y = target
		return
	_motion = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_property(self, "position:y", target, 1.0)
