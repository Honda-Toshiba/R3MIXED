extends Enemy

signal status_changed(caption: String, weakened: bool)
signal health_updated(value: int)
signal summon_requested

enum Phase { HIDDEN, REST, STOMP, RAIN, SUMMON, AIM, CHARGE, RETURN, WEAK, DEAD }

@export var weak_seconds := 4.0
@export var summon_recovery := 6.5
@export var weak_multiplier := 2
@export var charge_speed := 19.0
const Egg = preload("res://scenes/factory/oose/egg.gd")
const HALF_FLOOR := Vector2(16.0, 18.0)
const BODY_MARGIN := 3.3
const CHARGE_RADIUS := 1.65
const STOMP_SECONDS := 1.05
const VOLLEY_TIMES := [0.0, 1.15, 2.3]
var phase := Phase.HIDDEN
var time_left := 0.0
var turn := 0
var player: PlayerMovement
var home: Vector3
var charge_end: Vector3
var last_player_position: Vector3
var dealt_charge := false
var pass_through := false
var volley := 0
var eggs: Array[Egg] = []

func _ready() -> void:
	health = data.max_health
	home = global_position
	for egg in get_parent().get_node("Eggs").get_children():
		eggs.append(egg)
	set_physics_process(false)

func face(point: Vector3) -> void:
	var offset := point - global_position
	if offset.slide(Vector3.UP).length_squared() > 0.001:
		rotation.y = atan2(-offset.x, -offset.z)

func start(body: PlayerMovement) -> void:
	player = body
	collision_layer = 16
	_enter(Phase.REST, 1.2, "TAKING POSITION")
	set_physics_process(true)

func incoming_damage(amount: int) -> int:
	return amount * weak_multiplier if phase == Phase.WEAK else amount

func take_damage(amount: int) -> void:
	if phase in [Phase.HIDDEN, Phase.DEAD]:
		return
	super.take_damage(amount)
	health_updated.emit(health)

func die() -> void:
	if is_dead:
		return
	is_dead = true
	clear_fodder_mark()
	drop_weapon()
	health = 0
	phase = Phase.DEAD
	collision_layer = 0
	set_physics_process(false)
	if pass_through:
		player.remove_collision_exception_with(self)
	$Shockwave.cancel()
	get_parent().get_node("ChargeLane").hide()
	for egg in eggs:
		egg.cancel()
	hide()
	died.emit()

func _enter(next: Phase, seconds: float, caption: String) -> void:
	phase = next
	time_left = seconds
	status_changed.emit(caption, phase == Phase.WEAK)

func _weak(seconds: float) -> void:
	$Pose.rotation = Vector3(-0.22, 0, 0)
	_enter(Phase.WEAK, seconds, "WEAKENED  ×%d" % weak_multiplier)

func _physics_process(delta: float) -> void:
	if player.get_node("player_manager").health <= 0:
		return
	time_left -= delta
	match phase:
		Phase.REST, Phase.WEAK:
			if time_left <= 0.0:
				_next_attack()
		Phase.STOMP:
			var t := clampf(1.0 - time_left / STOMP_SECONDS, 0.0, 1.0)
			position.y = 2.9 * sin(PI * t)
			$Pose.rotation.x = 0.13 * sin(TAU * t)
			if time_left <= 0.0:
				position.y = 0
				$Thump.play()
				$Shockwave.begin(home, player)
				volley = 0
				_enter(Phase.RAIN, 4.2, "EGG RAIN")
		Phase.RAIN:
			if volley < VOLLEY_TIMES.size() and 4.2 - time_left >= VOLLEY_TIMES[volley]:
				_drop_volley()
				volley += 1
			if time_left <= 0.0:
				_weak(weak_seconds)
		Phase.SUMMON:
			if time_left <= 0.0:
				_weak(summon_recovery)
		Phase.AIM:
			if time_left <= 0.0:
				_enter(Phase.CHARGE, 0.0, "CHARGE")
				last_player_position = player.global_position
				dealt_charge = false
				_allow_passage()
		Phase.CHARGE, Phase.RETURN:
			_run(delta)
	if pass_through and phase not in [Phase.CHARGE, Phase.RETURN, Phase.STOMP] and player.global_position.distance_to(global_position + Vector3.UP) > 2.7:
		player.remove_collision_exception_with(self)
		pass_through = false

func _allow_passage() -> void:
	if not pass_through:
		player.add_collision_exception_with(self)
		pass_through = true

func _next_attack() -> void:
	$Pose.rotation = Vector3.ZERO
	face(player.global_position)
	match turn:
		0:
			_allow_passage()
			_enter(Phase.STOMP, STOMP_SECONDS, "JUMP THE RING")
		1:
			_enter(Phase.SUMMON, 2.0, "CALLING THE FLOCK")
			summon_requested.emit()
		2:
			_aim_charge()
	turn = (turn + 1) % 3

func _drop_volley() -> void:
	var center := player.global_position - home
	var angle := randf_range(0, TAU)
	for i in 3:
		var direction := Vector3(cos(angle + TAU * i / 3.0), 0, sin(angle + TAU * i / 3.0))
		var spot := center + direction * (0.0 if i == 0 else 4.5)
		spot = Vector3(clampf(spot.x, -14.3, 14.3), 0.06, clampf(spot.z, -16.3, 16.3))
		eggs[(volley % 2) * 3 + i].mark(home + spot, player)

func _aim_charge() -> void:
	var direction := -global_basis.z
	var x_limit := (HALF_FLOOR.x - BODY_MARGIN) / maxf(absf(direction.x), 0.001)
	var z_limit := (HALF_FLOOR.y - BODY_MARGIN) / maxf(absf(direction.z), 0.001)
	var length := minf(x_limit, z_limit)
	charge_end = home + direction * length
	var lane: MeshInstance3D = get_parent().get_node("ChargeLane")
	lane.global_position = home.lerp(charge_end, 0.5) + Vector3.UP * 0.07
	lane.rotation.y = rotation.y
	lane.scale = Vector3(2 * CHARGE_RADIUS, 1, length)
	lane.show()
	_enter(Phase.AIM, 1.05, "CLEAR THE STRIPE")

func _run(delta: float) -> void:
	var charging := phase == Phase.CHARGE
	var destination := charge_end if charging else home
	var from := global_position
	global_position = from.move_toward(destination, delta * (charge_speed if charging else 8.0))
	$Pose.rotation.z = 0.09 * sin(Engine.get_physics_frames() * 0.36)
	if charging and not dealt_charge:
		# Sweep both motions in relative space so a sideways dash is tested at the crossing.
		var a := (from - last_player_position).slide(Vector3.UP)
		var b := (global_position - player.global_position).slide(Vector3.UP)
		var step := b - a
		var t := clampf(-a.dot(step) / maxf(step.length_squared(), 0.000001), 0, 1)
		var height := last_player_position.lerp(player.global_position, t).y - home.y
		if a.lerp(b, t).length() < CHARGE_RADIUS + player.capsule.radius and height < 4.8 and height > -0.8:
			player.get_node("player_manager").take_enemy_damage(13)
			dealt_charge = true
	last_player_position = player.global_position
	if global_position.is_equal_approx(destination):
		if charging:
			get_parent().get_node("ChargeLane").hide()
			face(home)
			_enter(Phase.RETURN, 0.0, "RETURNING")
		else:
			face(player.global_position)
			_weak(weak_seconds)
