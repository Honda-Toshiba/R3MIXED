extends MeshInstance3D

@export var weapon_mount: Node3D
@export_range(0.02, 0.3) var trail_lifetime: float = 0.12
@export var trail_color: Color = Color(0.85, 0.93, 1.0, 0.5)

const MAX_SAMPLES: int = 24
const MIN_SAMPLE_DISTANCE_SQUARED: float = 0.000025

class TrailSample:
	var inner: Vector3
	var outer: Vector3
	var age: float = 0.0

var _trail_mesh := ImmediateMesh.new()
var _samples: Array[TrailSample] = []
var _weapon: Node3D
var _span_start: Vector3
var _span_end: Vector3
var _emitting: bool = false

func _enter_tree() -> void:
	# Read the hand's pose after animation and bone attachments have updated.
	RenderingServer.frame_pre_draw.connect(_update_trail)

func _ready() -> void:
	mesh = _trail_mesh
	visible = false

func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_update_trail)
	_clear_trail()

func start_swing() -> void:
	_clear_trail()
	if not is_instance_valid(weapon_mount) or weapon_mount.get_child_count() == 0:
		return
	_weapon = weapon_mount.get_child(0) as Node3D
	if _weapon == null or not _find_weapon_span():
		return
	_emitting = true

func stop_swing() -> void:
	# Existing samples fade out after the active part of the swing.
	_emitting = false

func _process(delta: float) -> void:
	for sample in _samples:
		sample.age += delta
	while not _samples.is_empty() and _samples[0].age >= trail_lifetime:
		_samples.pop_front()

func _find_weapon_span() -> bool:
	var bounds: AABB
	var has_bounds := false
	var geometry := _weapon.find_children("*", "MeshInstance3D", true, false)
	if _weapon is MeshInstance3D:
		geometry.append(_weapon)
	var to_mount := weapon_mount.global_transform.affine_inverse()
	for node in geometry:
		var part_mesh := node as MeshInstance3D
		if part_mesh.mesh == null or not part_mesh.is_visible_in_tree():
			continue
		var part_bounds: AABB = (to_mount * part_mesh.global_transform) * part_mesh.get_aabb()
		bounds = bounds.merge(part_bounds) if has_bounds else part_bounds
		has_bounds = true
	if not has_bounds or bounds.size.is_zero_approx():
		return false

	# Fit the ribbon to the assembled weapon, including differently sized parts.
	var axis := bounds.size.max_axis_index()
	_span_start = bounds.get_center()
	_span_end = _span_start
	_span_start[axis] = bounds.position[axis] + bounds.size[axis] * 0.08
	_span_end[axis] = bounds.end[axis] - bounds.size[axis] * 0.08
	return true

func _update_trail() -> void:
	if not can_process():
		return
	if not _emitting and _samples.is_empty() and not visible:
		return
	if not is_instance_valid(_weapon) or _weapon.get_parent() != weapon_mount:
		_clear_trail()
		return

	if _emitting:
		# Store poses relative to the weapon camera, so looking and walking don't
		# stretch the smear across the world or leave it behind the player.
		var pose := global_transform.affine_inverse() * weapon_mount.global_transform
		var inner := pose * _span_start
		var outer := pose * _span_end
		var moved := _samples.is_empty()
		if not moved:
			var previous: TrailSample = _samples.back()
			moved = maxf(inner.distance_squared_to(previous.inner), outer.distance_squared_to(previous.outer)) > MIN_SAMPLE_DISTANCE_SQUARED
		if moved:
			var sample := TrailSample.new()
			sample.inner = inner
			sample.outer = outer
			_samples.append(sample)
			if _samples.size() > MAX_SAMPLES:
				_samples.pop_front()
	_rebuild_mesh()

func _rebuild_mesh() -> void:
	_trail_mesh.clear_surfaces()
	visible = _samples.size() >= 2
	if not visible:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(1, _samples.size()):
		var previous := _samples[index - 1]
		var current := _samples[index]
		# A bright center and transparent edges make a soft smear without textures.
		for half in range(2):
			var edge := half * 0.5
			var next_edge := edge + 0.5
			_add_vertex(previous, edge)
			_add_vertex(current, edge)
			_add_vertex(previous, next_edge)
			_add_vertex(current, edge)
			_add_vertex(current, next_edge)
			_add_vertex(previous, next_edge)
	_trail_mesh.surface_end()

func _add_vertex(sample: TrailSample, across: float) -> void:
	var color := trail_color
	var remaining := clampf(1.0 - sample.age / trail_lifetime, 0.0, 1.0)
	color.a *= remaining * remaining * (1.0 - absf(across * 2.0 - 1.0))
	_trail_mesh.surface_set_color(color)
	_trail_mesh.surface_add_vertex(sample.inner.lerp(sample.outer, across))

func _clear_trail() -> void:
	_emitting = false
	_samples.clear()
	_trail_mesh.clear_surfaces()
	visible = false
