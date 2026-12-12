extends Node3D

func fire(color: Color, strength: float) -> void:
	scale = Vector3.ONE * strength
	var material: StandardMaterial3D = $Ring.material_override
	material.albedo_color = color
	material.emission = color
	$Spray.color = color
	$Spray.restart()
	$Spray.emitting = true
	var tween := create_tween().set_parallel()
	tween.tween_property($Ring, "scale", Vector3(3.4, 0.55, 3.4), 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.48)
	tween.chain().tween_interval(0.5)
	tween.chain().tween_callback(queue_free)
