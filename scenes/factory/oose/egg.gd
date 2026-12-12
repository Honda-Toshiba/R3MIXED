extends Node3D

const WARNING := 1.15
const FALL := 0.63
const RADIUS := 1.45
const CEILING_HEIGHT := 11.5
var elapsed := 0.0
var target: PlayerMovement

func _ready() -> void:
	cancel()

func mark(point: Vector3, player: PlayerMovement) -> void:
	global_position = point
	target = player
	elapsed = 0.0
	$Shell.position.y = CEILING_HEIGHT
	$Shell.hide()
	$Marker.show()
	show()
	set_physics_process(true)

func _physics_process(delta: float) -> void:
	elapsed += delta
	$Marker.scale = Vector3.ONE * (1.0 + 0.055 * sin(elapsed * 12.0))
	if elapsed < WARNING:
		return
	var t := minf((elapsed - WARNING) / FALL, 1.0)
	$Shell.show()
	$Shell.position.y = lerpf(CEILING_HEIGHT, 0.3, t * t)
	if t < 1.0:
		return
	var offset := target.collider.global_position - global_position
	if offset.slide(Vector3.UP).length() <= RADIUS + target.capsule.radius and offset.y - target.capsule.height * 0.5 < 1.35:
		target.get_node("player_manager").take_enemy_damage(7)
	$Crack.play()
	cancel()

func cancel() -> void:
	hide()
	set_physics_process(false)
	target = null
