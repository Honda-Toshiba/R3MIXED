extends Node3D
## Draws the same geometry formats and materials used by a connected swing.

const BLOOD := preload("res://scenes/effects/blood_splatter.tscn")

@export var weapon_trail: MeshInstance3D

var _blood: CPUParticles3D
var _triangle: MeshInstance3D


func show_samples() -> bool:
	var world_camera := get_viewport().get_camera_3d()
	if not world_camera or not weapon_trail:
		return false
	var weapon_camera := weapon_trail.get_viewport().get_camera_3d()
	if not weapon_camera:
		return false

	_blood = BLOOD.instantiate() as CPUParticles3D
	add_child(_blood)
	_blood.global_position = world_camera.to_global(Vector3(0, 0, -2))
	_blood.restart()

	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for vertex: Vector3 in [Vector3(-0.1, -0.1, -1), Vector3(0, 0.1, -1), Vector3(0.1, -0.1, -1)]:
		mesh.surface_set_color(Color.WHITE)
		mesh.surface_add_vertex(vertex)
	mesh.surface_end()

	_triangle = MeshInstance3D.new()
	_triangle.mesh = mesh
	_triangle.material_override = weapon_trail.material_override
	_triangle.layers = weapon_trail.layers
	_triangle.cast_shadow = weapon_trail.cast_shadow
	weapon_camera.add_child(_triangle)
	return true


func clear_samples() -> void:
	if is_instance_valid(_blood):
		_blood.queue_free()
	if is_instance_valid(_triangle):
		_triangle.queue_free()
