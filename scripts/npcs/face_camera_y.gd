extends Node3D
## Turns this node around the Y axis so its front (+Z) faces the active camera,
## like the FacePlayer script on the NPC sprites in Ebebebebe 3. Only yaw is
## used so the sprite stays upright when the player is far above it.


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var to_camera := camera.global_position - global_position
	to_camera.y = 0.0
	if to_camera.length_squared() < 0.0001:
		return
	global_rotation.y = atan2(to_camera.x, to_camera.z)
