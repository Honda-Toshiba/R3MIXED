extends Node

const CRACK_TEXTURE := preload("res://assets/textures/effects/tex_landing_cracks.svg")
const CRACK_SIZE := Vector3(2.8, 0.16, 2.8)
const SURFACE_SEARCH_DISTANCE := 0.15
const GROUND := 1

@onready var player: PlayerMovement = get_parent()

func _on_player_landed(impact_speed: float) -> void:
	if impact_speed < player.heavy_landing_speed:
		return

	for slide_index in range(player.get_slide_collision_count()):
		var collision := player.get_slide_collision(slide_index)
		for contact_index in range(collision.get_collision_count()):
			if collision.get_angle(contact_index, player.up_direction) > player.floor_max_angle + 0.01:
				continue
			var collider := collision.get_collider(contact_index) as CollisionObject3D
			if collider == null or not collider.is_visible_in_tree() or (collider.collision_layer & GROUND) == 0:
				continue

			var position := collision.get_position(contact_index)
			var normal := collision.get_normal(contact_index)
			var surfaces := collider.find_children("*", "MeshInstance3D", true, false)
			if collider.get_parent() is MeshInstance3D:
				surfaces.push_front(collider.get_parent())
			for surface in surfaces:
				if _place_on_surface(surface as MeshInstance3D, position, normal):
					return

func _place_on_surface(surface: MeshInstance3D, contact_point: Vector3, contact_normal: Vector3) -> bool:
	if (surface.mesh == null or not surface.is_visible_in_tree() or surface.transparency >= 1.0
			or surface.global_basis.determinant() == 0.0
			or surface.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY):
		return false

	var camera := player.get_viewport().get_camera_3d()
	if camera != null and (surface.layers & camera.cull_mask) == 0:
		return false

	var triangles := surface.mesh.generate_triangle_mesh()
	if triangles == null:
		return false

	# Confirm that the physics contact has rendered triangles nearby.
	var offset := contact_normal * SURFACE_SEARCH_DISTANCE
	var hit := triangles.intersect_segment(
		surface.to_local(contact_point + offset), surface.to_local(contact_point - offset)
	)
	if hit.is_empty():
		return false

	var local_normal: Vector3 = hit.normal
	var surface_normal := (surface.global_basis.inverse().transposed() * local_normal).normalized()
	if surface_normal.dot(contact_normal) < 0.75:
		return false

	var tangent := Vector3.FORWARD.cross(surface_normal).normalized()
	var orientation := Basis(tangent, surface_normal, tangent.cross(surface_normal))
	var crack := Decal.new()
	crack.name = "LandingCrack"
	crack.texture_albedo = CRACK_TEXTURE
	crack.size = CRACK_SIZE
	crack.normal_fade = 0.75
	crack.upper_fade = 0.0
	crack.lower_fade = 0.0
	crack.cull_mask = surface.layers
	surface.add_child(crack)
	crack.global_transform = Transform3D(orientation, surface.to_global(hit.position))

	var fade := crack.create_tween()
	fade.tween_interval(0.6)
	fade.tween_property(crack, "modulate:a", 0.0, 1.2)
	fade.tween_callback(crack.queue_free)
	return true
