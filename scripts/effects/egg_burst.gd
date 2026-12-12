extends CPUParticles3D

@onready var flash: CPUParticles3D = $Flash
@onready var pop: AudioStreamPlayer3D = $Pop


func play_at(world_position: Vector3) -> void:
	global_position = world_position
	show()
	restart()
	flash.restart()
	pop.play()
