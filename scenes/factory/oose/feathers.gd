extends MultiMeshInstance3D

@export var duration := 1.8
var elapsed := 0.0

func _ready() -> void:
	if not multimesh.has_meta(&"initialized"):
		for i in multimesh.instance_count:
			multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		multimesh.set_meta(&"initialized", true)
	hide()
	set_process(false)

func burst() -> void:
	elapsed = 0.0
	set_instance_shader_parameter(&"progress", 0.0)
	show()
	set_process(true)

func _process(delta: float) -> void:
	elapsed += delta
	set_instance_shader_parameter(&"progress", minf(elapsed / duration, 1.0))
	if elapsed >= duration:
		hide()
		set_process(false)
