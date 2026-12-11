class_name MeleeAttackData
extends EnemyAttackData


func configure_reach(cast: ShapeCast3D) -> void:
	if not cast.shape:
		return
	var axis := cast.target_position.normalized()
	if axis.is_zero_approx():
		axis = Vector3.FORWARD
	var scale_along_cast := (cast.global_basis * axis).length()
	if scale_along_cast > 0.0:
		cast.target_position = axis * maxf(0.0, attack_range) / scale_along_cast
