extends CanvasLayer

@onready var anchor: Node3D = $"../John/Billboard/LookTarget"

@onready var panel: TextureRect = $Panel
@onready var label: Label = $Panel/Text

func prompt(words: String) -> void:
	label.text = words
	var text_height := label.get_minimum_size().y
	# The white interior occupies 54% of the plate height along its sloping centre.
	panel.size.y = maxf(145.0, ceilf((text_height + 16.0) / 0.54))
	label.size.y = text_height
	label.pivot_offset = label.size * 0.5
	label.position.y = 0.46 * panel.size.y - text_height * 0.5
	label.rotation = atan(-0.00047 * panel.size.y)
	show()

func _process(_delta: float) -> void:
	if not visible:
		return
	var camera := get_viewport().get_camera_3d()
	var point := anchor.global_position + Vector3.UP * 0.38
	panel.visible = camera != null and not camera.is_position_behind(point)
	if not panel.visible:
		return
	var screen := get_viewport().get_visible_rect().size
	var factor := minf(clampf(screen.y / 960.0, 0.55, 1.25), minf(screen.x / panel.size.x, screen.y / panel.size.y))
	panel.scale = Vector2.ONE * factor
	var extent: Vector2 = panel.size * factor
	var above := camera.unproject_position(point) - Vector2(extent.x / 2, extent.y)
	panel.position = above.clamp(Vector2.ZERO, (screen - extent).max(Vector2.ZERO))
