extends Node3D
## The root sits at the water surface. Height is the distance to the nozzle mouth.
@export_range(1.0, 18.0, 0.01, "suffix:m") var fall_height := 9.0
@export_range(0.1, 5.0, 0.1, "suffix:s") var first_drop_delay := 0.8

const GRAVITY := 9.8
const ACTIVE_DISTANCE := 29.0
var random := RandomNumberGenerator.new()
@onready var drop: GPUParticles3D = $Drop
@onready var splash: GPUParticles3D = $Splash
@onready var rings: GPUParticles3D = $Rings
@onready var plip: AudioStreamPlayer3D = $Plip
@onready var release_timer: Timer = $ReleaseTimer
@onready var impact_timer: Timer = $ImpactTimer

func _ready() -> void:
    $Nozzle.position.y = fall_height
    drop.position.y = fall_height
    drop.lifetime = sqrt(2.0 * fall_height / GRAVITY)
    drop.visibility_aabb = AABB(Vector3(-0.25, -fall_height - 0.15, -0.25), Vector3(0.5, fall_height + 0.4, 0.5))
    release_timer.timeout.connect(_release_drop)
    impact_timer.timeout.connect(_hit_water)
    release_timer.start(first_drop_delay)

func _within_range() -> bool:
    var camera := get_viewport().get_camera_3d()
    return camera != null and global_position.distance_squared_to(camera.global_position) < ACTIVE_DISTANCE * ACTIVE_DISTANCE

func _release_drop() -> void:
    if _within_range():
        drop.restart()
        impact_timer.start(drop.lifetime)
    else:
        release_timer.start(2.0)

func _hit_water() -> void:
    if _within_range():
        splash.restart()
        rings.restart()
        plip.pitch_scale = random.randf_range(0.88, 1.13)
        plip.play()
    release_timer.start(random.randf_range(1.15, 3.65))
