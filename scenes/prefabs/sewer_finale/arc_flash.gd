extends MeshInstance3D

static var bolt_mesh: ImmediateMesh

func _ready() -> void:
	if not bolt_mesh:
		bolt_mesh = _build_bolts()
	mesh = bolt_mesh
	rotation.y = randf() * TAU
	var tween := create_tween()
	tween.tween_interval(0.08)
	tween.tween_callback(hide)
	tween.tween_interval(0.045)
	tween.tween_callback(show)
	tween.tween_property(self, "scale", Vector3.ONE * 1.35, 0.10)
	tween.tween_callback(queue_free)

static func _build_bolts() -> ImmediateMesh:
	var arcs := ImmediateMesh.new()
	arcs.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for branch in 8:
		var angle := branch * TAU / 8.0
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var width := outward.cross(Vector3.UP) * 0.042
		var start := Vector3.UP * randf_range(0.8, 1.4)
		for segment in 5:
			var tip := start + outward * randf_range(0.13, 0.34) + Vector3.UP * randf_range(-0.42, 0.42)
			for vertex: Vector3 in [start-width,start+width,tip+width,start-width,tip+width,tip-width]:
				arcs.surface_add_vertex(vertex)
			start = tip
	arcs.surface_end()
	return arcs
