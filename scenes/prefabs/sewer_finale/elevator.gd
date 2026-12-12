extends Enemy

signal health_updated(current: int)
signal phase_changed(caption: String, weak: bool)
signal destroyed

@export var jump_damage := 18
@export var impact_radius := 2.95
@export var weak_multiplier := 2
@export var weak_seconds := 4.75
@export var summon_recovery := 9.0
@export var summon_threshold := 6
@export var wave_size := 6
const CREW_INTERVAL := 0.08
const SKELETON := preload("res://scenes/prefabs/sewer_finale/crew.tscn")
const CREW := preload("res://data/enemies/elevator_minion.tres")
const FX := preload("res://scenes/prefabs/sewer_finale/impact.tscn")
const AMBER := Color(1.0, 0.43, 0.09)
const AQUA := Color(0.22, 1.0, 0.91)
enum Phase { INTRO, REST, WINDUP, FLIGHT, CALL, WEAK, DEAD }

var phase := Phase.INTRO
var clock := 0.0
var next_jump := true
var target: PlayerMovement
var launch: Vector3
var landing: Vector3
var crew: Array[Enemy] = []
var last_spawn_frame := -1
var spawn_points: Array[Vector3] = []
@onready var arena: Node3D = get_parent()
@onready var cab: ShaderMaterial = $Hull/Cab.material_override
@onready var face: ShaderMaterial = $Hull/Face.material_override
@onready var reticle: MeshInstance3D = $LandingRing

func _ready() -> void:
	health = data.max_health
	reticle.top_level = true
	hide()
	set_physics_process(false)

func start(body: PlayerMovement) -> void:
	target = body
	show()
	collision_layer = 16
	phase = Phase.REST
	clock = 1.1
	health_updated.emit(health)
	phase_changed.emit("PRESSURIZING", false)
	set_physics_process(true)

func incoming_damage(value: int) -> int:
	return value * weak_multiplier if phase == Phase.WEAK else value

func take_damage(value: int) -> void:
	if phase in [Phase.INTRO, Phase.DEAD]:
		return
	super.take_damage(value)
	health_updated.emit(health)

func die() -> void:
	if is_dead:
		return
	is_dead = true
	clear_fodder_mark()
	drop_weapon()
	if phase == Phase.FLIGHT:
		target.remove_collision_exception_with(self)
	health = 0
	phase = Phase.DEAD
	collision_layer = 0
	reticle.hide()

	set_physics_process(false)
	spawn_points.clear()
	$Shockwave.cancel()
	died.emit()
	destroyed.emit()
	_dismiss_crew()

func _dismiss_crew() -> void:
	for minion in crew:
		if is_instance_valid(minion) and not minion.is_dead:
			minion.die()
			await get_tree().process_frame

func explode() -> void:
	$Fragments.emitting = true
	$BurstLight.show()
	var flash := create_tween()
	flash.tween_property($BurstLight, "light_energy", 0.0, 0.35)
	flash.tween_callback($BurstLight.hide)
	_burst(global_position + Vector3.UP * 2, AMBER, 2.2)
	$Crash.play()

func release_wreck() -> void:
	var wreck: RigidBody3D = arena.get_node("ElevatorWreck")
	wreck.global_transform = $CollisionShape3D.global_transform
	wreck.collision_layer = 16
	wreck.collision_mask = 3
	# Drive the existing hull from the physics body without rebuilding its render instances.
	var follow: RemoteTransform3D = wreck.get_node("HullMotion")
	follow.global_transform = $Hull.global_transform
	follow.remote_path = follow.get_path_to($Hull)
	wreck.freeze = false
	var outward := (global_position - arena.global_position).slide(Vector3.UP)
	if outward.is_zero_approx():
		outward = Vector3.RIGHT
	wreck.linear_velocity = outward.normalized() * (6.5 if outward.length() < 3.5 else 1.5) + Vector3.UP * 4.8
	_set_signal_power(0.0)
	wreck.angular_velocity = Vector3(1.05, 0.6, -1.55)

func _physics_process(delta: float) -> void:
	clock -= delta
	match phase:
		Phase.REST, Phase.WEAK:
			if clock <= 0.0:
				if next_jump:
					_prepare_jump()
				else:
					_prepare_call()
				next_jump = phase == Phase.CALL
		Phase.WINDUP:
			var pulse := 0.5 + 0.5 * sin((0.85 - clock) * TAU * 3.0)
			_set_signal_power(0.06 + 0.95 * pulse)
			if clock <= 0.0:
				phase = Phase.FLIGHT
				target.add_collision_exception_with(self)
				clock = 0.85
				_burst(launch, AMBER, 0.75)
		Phase.FLIGHT:
			global_position = _arc(clampf(1.0 - clock / 0.85, 0.0, 1.0))
			if clock <= 0.0:
				reticle.hide()
				var offset := target.global_position - landing
				if Vector2(offset.x, offset.z).length() <= impact_radius and absf(offset.y) < 4.5:
					var stats: Player = target.get_node("player_manager")
					stats.take_enemy_damage(jump_damage)
				_clear_landing()
				target.remove_collision_exception_with(self)
				$Shockwave.begin(landing, target)
				var dust := preload("res://scenes/prefabs/sewer_finale/slam_dust.tscn").instantiate()
				arena.add_child(dust)
				dust.global_position = landing + Vector3.UP * 0.2
				$Crash.play()
				_weaken()
		Phase.CALL:
			if clock <= 0.0 and last_spawn_frame != Engine.get_process_frames():
				if not spawn_points.is_empty():
					_spawn_crew_member(spawn_points.pop_front())
					last_spawn_frame = Engine.get_process_frames()
				if spawn_points.is_empty():
					_weaken()
				else:
					clock = CREW_INTERVAL

func _spawn_crew_member(point: Vector3) -> void:
	var minion := SKELETON.instantiate() as WalkingEnemy
	minion.data = CREW
	minion.position = arena.to_local(point)
	arena.add_child(minion)
	minion.alert_to_player(target)
	crew.append(minion)
	minion.died.connect(_crew_down.bind(minion), CONNECT_ONE_SHOT)
	_electric(point)

# The marker stays fixed. Make room for a player caught under the descending
# cab, including at a wall where a straight outward shove would be blocked.
func _clear_landing() -> void:
	var offset := target.global_position - landing
	if absf(offset.x) >= 2.9 or absf(offset.z) >= 2.9 or offset.y > 5.1:
		return
	var away := offset.slide(Vector3.UP).normalized()
	if away.is_zero_approx():
		away = (landing - launch).slide(Vector3.UP).normalized()
	if away.is_zero_approx():
		away = Vector3.LEFT
	for turns in [0, 1, -1, 2, -2, 3, -3, 4]:
		var direction := away.rotated(Vector3.UP, turns * PI / 4.0)
		var dx := (signf(direction.x) * 2.93 - offset.x) / direction.x if absf(direction.x) > 0.001 else INF
		var dz := (signf(direction.z) * 2.93 - offset.z) / direction.z if absf(direction.z) > 0.001 else INF
		var motion := direction * minf(dx, dz)
		if not target.test_move(target.global_transform, motion):
			target.move_and_collide(motion)
			return
	# In a fully blocked corner the cab rebounds along its checked entry path.
	global_position = launch

func _face_target() -> void:
	var offset := target.global_position - global_position
	if Vector2(offset.x, offset.z).length_squared() > 0.01:
		$Hull.rotation.y = snappedf(atan2(-offset.x, -offset.z), PI / 2.0)

func _prepare_jump() -> void:
	phase = Phase.WINDUP
	clock = 0.85
	_face_target()
	_tint(AMBER)
	phase_changed.emit("IMPACT INCOMING", false)
	launch = global_position
	var desired := target.global_position
	desired.y = launch.y
	# Retreat along the same line if the full cube would cross a pillar or vault.
	landing = launch
	for step in range(12, 0, -1):
		landing = launch.lerp(desired, step / 12.0)
		if _arc_clear():
			break
		landing = launch
	reticle.global_position = landing + Vector3.UP * 0.08
	reticle.show()

func _arc(t: float) -> Vector3:
	return launch.lerp(landing, t) + Vector3.UP * (4.6 * 4.0 * t * (1.0 - t))

func _arc_clear() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = $CollisionShape3D.shape
	query.collision_mask = 1
	var space := get_world_3d().direct_space_state
	for i in 8:
		var from := _arc(i / 8.0) + Vector3.UP * 2.55
		query.transform = Transform3D(Basis.IDENTITY, from)
		query.motion = _arc((i + 1) / 8.0) - _arc(i / 8.0)
		if space.cast_motion(query)[0] < 0.999:
			return false
	return true

func _prepare_call() -> void:
	crew = crew.filter(func(m): return is_instance_valid(m) and not m.is_dead)
	var markers := arena.get_node("CrewSpawns").get_children()
	if crew.size() >= summon_threshold:
		_prepare_jump()
		return
	phase = Phase.CALL
	clock = 1.15
	_face_target()
	_tint(AMBER)
	phase_changed.emit("CALLING THE CREW", false)
	markers.shuffle()
	for marker: Marker3D in markers:
		if spawn_points.size() >= wave_size:
			break
		var point := marker.global_position
		if point.distance_to(target.global_position) < 4.0 or point.distance_to(global_position) < 4.0:
			continue
		if crew.any(func(m): return m.global_position.distance_squared_to(point) < 2.25):
			continue
		spawn_points.append(point)
		_burst(point, AQUA, 0.9)

func _crew_down(minion: Enemy) -> void:
	_electric(minion.global_position)
	minion.hide()
	minion.queue_free()

func _electric(point: Vector3) -> void:
	var spark := preload("res://scenes/prefabs/sewer_finale/arc_flash.tscn").instantiate()
	arena.add_child(spark)
	spark.global_position = point

func _weaken() -> void:
	var summoned := phase == Phase.CALL
	phase = Phase.WEAK
	clock = summon_recovery if summoned else weak_seconds
	_tint(AQUA)
	phase_changed.emit("WEAKENED  ×%d" % weak_multiplier, true)

func _tint(color: Color) -> void:
	cab.set_shader_parameter("signal_color", color)
	face.set_shader_parameter("signal_color", color)
	_set_signal_power(0.28)

func _set_signal_power(power: float) -> void:
	cab.set_shader_parameter("signal_power", power)
	face.set_shader_parameter("signal_power", power)

func _burst(point: Vector3, color: Color, strength: float) -> void:
	var effect := FX.instantiate()
	arena.add_child(effect)
	effect.global_position = point + Vector3.UP * 0.10
	effect.fire(color, strength)
