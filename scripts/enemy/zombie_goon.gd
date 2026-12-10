class_name ZombieGoon
extends WalkingEnemy


func _ready() -> void:
	if ragdoll == null:
		ragdoll = $"Root Scene/RootNode/CharacterArmature/Skeleton3D/PhysicalBoneSimulator3D"
	super._ready()


func start_ragdoll(inherited_velocity: Vector3) -> void:
	var skeleton := ragdoll.get_skeleton()
	attach_ragdoll_foot(skeleton, &"Foot.L", &"LowerLeg.L")
	attach_ragdoll_foot(skeleton, &"Foot.R", &"LowerLeg.R")
	super.start_ragdoll(inherited_velocity)


# The animated feet are children of Root. Keep each foot with its falling lower leg.
func attach_ragdoll_foot(skeleton: Skeleton3D, foot_name: StringName, leg_name: StringName) -> void:
	var foot := skeleton.find_bone(foot_name)
	var leg := skeleton.find_bone(leg_name)
	if foot < 0 or leg < 0:
		return
	var offset := skeleton.get_bone_global_pose(leg).affine_inverse() * skeleton.get_bone_global_pose(foot)
	ragdoll.modification_processed.connect(func() -> void:
		skeleton.set_bone_global_pose(foot, skeleton.get_bone_global_pose(leg) * offset)
	)
