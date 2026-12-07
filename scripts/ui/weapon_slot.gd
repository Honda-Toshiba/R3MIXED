extends Control

@export_range(0, 2) var slot_index: int = 0
@export var retracted_distance: float = 120.0

@onready var background: TextureRect = $SlotTexture
@onready var preview: TextureRect = $WeaponPreview
@onready var slot_number: Label = $SlotNumber
@onready var viewport: SubViewport = $PreviewViewport
@onready var preview_root: Node3D = $PreviewViewport/PreviewRoot
@onready var preview_camera: Camera3D = $PreviewViewport/Camera3D

var _weapon: Weapon
var _preview_model: Node3D
var _selection_tween: Tween
var _selection_initialized: bool = false
var _selected: bool = false

func _ready() -> void:
	slot_number.text = str(slot_index + 1)
	preview.texture = viewport.get_texture()

func set_selected(selected: bool, animate: bool = true) -> void:
	if _selection_initialized and _selected == selected:
		return
	_selection_initialized = true
	_selected = selected
	if _selection_tween != null:
		_selection_tween.kill()
	var target_x := 0.0 if selected else -retracted_distance
	var target_alpha := 1.0 if selected else 0.65
	if not animate:
		position.x = target_x
		modulate.a = target_alpha
		return
	_selection_tween = create_tween().set_parallel(true)
	_selection_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_selection_tween.tween_property(self, "position:x", target_x, 0.18)
	_selection_tween.tween_property(self, "modulate:a", target_alpha, 0.18)

func set_weapon(weapon: Weapon) -> void:
	background.self_modulate = weapon.get_color() if weapon != null else Color(0.5, 0.55, 0.6, 0.75)
	if _weapon == weapon:
		return
	_weapon = weapon
	if is_instance_valid(_preview_model):
		preview_root.remove_child(_preview_model)
		_preview_model.queue_free()
		_preview_model = null
	preview.visible = false
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if weapon == null:
		return

	# Assemble the same two parts as the held weapon, then copy only geometry.
	# Abilities, collision, and other gameplay scripts never enter the preview.
	var assembled := Weapon.build_viewmodel(weapon)
	if assembled == null:
		return
	var orientation := _get_preview_orientation(assembled)
	_preview_model = Node3D.new()
	_copy_meshes(assembled, Transform3D.IDENTITY, _preview_model)
	assembled.free()
	preview_root.add_child(_preview_model)
	if _preview_model.get_child_count() == 0:
		return
	_frame_preview(orientation)
	preview.visible = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _copy_meshes(source: Node3D, parent_transform: Transform3D, destination: Node3D) -> void:
	if not source.visible:
		return
	var pose := parent_transform * source.transform
	if source is MeshInstance3D and source.mesh != null:
		var copy := MeshInstance3D.new()
		copy.mesh = source.mesh
		copy.transform = pose
		copy.material_override = source.material_override
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in range(source.get_surface_override_material_count()):
			copy.set_surface_override_material(surface, source.get_surface_override_material(surface))
		destination.add_child(copy)
	for child in source.get_children():
		if child is Node3D:
			_copy_meshes(child, pose, destination)

func _get_preview_bounds(basis: Basis) -> AABB:
	var bounds: AABB
	var first := true
	for node in _preview_model.get_children():
		var geometry := node as MeshInstance3D
		var part_bounds: AABB = (Transform3D(basis, Vector3.ZERO) * geometry.transform) * geometry.get_aabb()
		bounds = part_bounds if first else bounds.merge(part_bounds)
		first = false
	return bounds

func _get_preview_orientation(assembled: Node3D) -> Basis:
	# The attachment frame defines weapon up/forward regardless of part lengths.
	# Always show its Y/Z side profile, instead of rotating the longest box axis
	# horizontally (which can point a gun barrel at the camera).
	var attachment_basis := Basis.IDENTITY
	var head := assembled.get_child(0) as Node3D
	var link := head.get_node_or_null("link_head") as Node3D
	if link != null:
		attachment_basis = (head.transform * link.transform).basis.orthonormalized()
	var side_view := Basis(Vector3.UP, PI * 0.5)
	var presentation_tilt := Basis.from_euler(Vector3(-0.12, 0.25, -0.18))
	return presentation_tilt * side_view * attachment_basis.inverse()

func _frame_preview(orientation: Basis) -> void:
	var bounds := _get_preview_bounds(orientation)
	_preview_model.transform = Transform3D(orientation, -bounds.get_center())
	var aspect := float(viewport.size.x) / viewport.size.y
	preview_camera.size = maxf(maxf(bounds.size.y, bounds.size.x / aspect) * 1.2, 0.1)
	preview_camera.position = Vector3(0, 0, maxf(bounds.size.length() * 2.0, 2.0))
	preview_camera.far = preview_camera.position.z + bounds.size.length() * 2.0 + 1.0
