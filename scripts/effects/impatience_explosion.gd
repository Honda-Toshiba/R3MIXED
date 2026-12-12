extends Node3D

@onready var flash: MeshInstance3D = $Flash
@onready var shockwave: MeshInstance3D = $Shockwave
@onready var light: OmniLight3D = $FlashLight

func _ready() -> void:
	for particles: CPUParticles3D in [$Fireburst, $Sparks, $Smoke]:
		particles.restart()
	var tween := create_tween().set_parallel()
	tween.tween_property(flash, "scale", Vector3.ONE * 1.8, 0.1).from(Vector3.ONE * 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(flash.material_override, "albedo_color:a", 0.0, 0.22).set_delay(0.06)
	tween.tween_property(shockwave, "scale", Vector3.ONE * 3.2, 0.35).from(Vector3.ONE * 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(shockwave.material_override, "albedo_color:a", 0.0, 0.25).set_delay(0.1)
	tween.tween_property(light, "light_energy", 0.0, 0.22).from(3.0)
	# Keep the smoke and sparks alive after the flash, then remove the whole effect.
	tween.tween_callback(queue_free).set_delay(1.2)
