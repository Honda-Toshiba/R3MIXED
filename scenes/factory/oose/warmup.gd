extends Node3D

func show_samples() -> bool:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return false
	global_transform = camera.global_transform.translated_local(Vector3(0, -0.3, -3))
	show()
	$Feathers.show()
	$Feathers.set_instance_shader_parameter(&"progress", 0.4)
	$Rain.show()
	$Ring.global_transform = global_transform.rotated_local(Vector3.RIGHT, 1.35)
	$Ring.show()
	return true

func clear_samples() -> void:
	$Ring.hide()
	hide()
