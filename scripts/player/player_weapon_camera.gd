extends Camera3D

@export var player_camera: Camera3D

func _enter_tree() -> void:
	RenderingServer.frame_pre_draw.connect(_sync_camera)

func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_sync_camera)

func _process(_delta: float) -> void:
	_sync_camera()

func _sync_camera() -> void:
	# Sync again before rendering, after the shoulder-motion tween advances.
	global_transform = player_camera.global_transform
	h_offset = player_camera.h_offset
	v_offset = player_camera.v_offset
