extends Node3D

const CREW := preload("res://scenes/prefabs/sewer_finale/crew.tscn")
const FLASH := preload("res://scenes/prefabs/sewer_finale/arc_flash.tscn")

func show_samples() -> bool:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return false
	global_transform = camera.global_transform.translated_local(Vector3(0, -0.9, -3.0))
	# Draw the actual skinned model and its material overrides without registering an enemy.
	var crew := CREW.instantiate()
	var model := crew.get_node("Root Scene/SkeletonModel")
	model.get_parent().remove_child(model)
	crew.free()
	add_child(model)
	add_child(FLASH.instantiate())
	return true

func clear_samples() -> void:
	for sample in get_children():
		sample.queue_free()
