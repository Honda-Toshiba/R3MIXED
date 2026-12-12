extends MeshInstance3D

@export var reach := 18.0
@export var speed := 9.0
@export var warning := 0.6
@export var clearance := 0.52
@export var damage := 8
@export var start_radius := 2.8
const EDGE := 0.035
var player: PlayerMovement
var radius := 0.0
var delay := 0.0
var previous_distance := 0.0
var spent := false

func _ready() -> void:
	top_level = true
	cancel()

func begin(center: Vector3, body: PlayerMovement) -> void:
	player = body
	global_position = center + Vector3.UP * 0.10
	radius = start_radius
	delay = warning
	spent = false
	previous_distance = _distance()
	scale = Vector3(radius, 1, radius)
	show()
	set_physics_process(true)

func _distance() -> float:
	return (player.global_position - global_position).slide(Vector3.UP).length()

func _physics_process(delta: float) -> void:
	var distance := _distance()
	if delay > 0.0:
		delay -= delta
	else:
		var last := radius
		radius = minf(reach, radius + speed * delta)
		scale = Vector3(radius, 1, radius)
		var body_radius := player.capsule.radius
		var crossed := minf(previous_distance - last * (1.0 + EDGE), distance - radius * (1.0 + EDGE)) <= body_radius
		var within := maxf(previous_distance - last * (1.0 - EDGE), distance - radius * (1.0 - EDGE)) >= -body_radius
		var feet := player.collider.global_position.y - player.capsule.height * 0.5
		if not spent and crossed and within and feet < global_position.y + clearance:
			spent = true
			var stats: Player = player.get_node("player_manager")
			stats.take_enemy_damage(damage)
		if radius >= reach:
			cancel()
	previous_distance = distance

func cancel() -> void:
	hide()
	set_physics_process(false)
