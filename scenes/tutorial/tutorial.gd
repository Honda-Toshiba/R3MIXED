extends Node3D

const GOON := preload("res://scenes/prefabs/Enemies/zombie_goon.tscn")
const GOON_STATS := preload("res://data/enemies/tutorial_goon.tres")
const FISH := preload("res://data/parts/heads/head_fish.tres")
const ARROW := preload("res://data/parts/tails/tail_arrow.tres")
const CLEANER := preload("res://data/parts/heads/head_gun.tres")
const TORCH := preload("res://data/parts/tails/tail_torch.tres")

@onready var player: PlayerMovement = $"../Player"
@onready var stats: Player = player.get_node("player_manager")
@onready var window = player.get_node("RemixWindow")
@onready var john: DialogueNPC = $John
@onready var bubble = $GuideBubble
var first: Weapon
var second: Weapon
var goon: WalkingEnemy
var teaching_remix := false
var result: Weapon
var crossing: StaticBody3D
var crossed := false
var previous_z := 0.0
var jumped := false
var air_dashed := false
var slid_beneath := false
var goon_defeated := false
var outlines: Array[ReferenceRect] = []

func _ready() -> void:
	player.jump_started.connect(func(): jumped = true)
	player.dash_used_up.connect(func(): air_dashed = air_dashed or not player.is_on_floor())
	window.recipe_allowed = _can_mix
	window.layout_refreshed.connect(_guide_remix)
	window.remixed.connect(_on_remixed)
	first = _place_weapon(FISH, ARROW, $FirstDrop)
	goon = GOON.instantiate()
	goon.data = GOON_STATS
	goon.position = $GoonSpawn.position
	goon.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(goon)
	goon.died.connect(func(): goon_defeated = true)
	second = _place_weapon(CLEANER, TORCH, $SecondDrop)
	_run.call_deferred()

func _run() -> void:
	while SceneTransition.is_busy() or not player.is_on_floor():
		await get_tree().physics_frame
	await _say("opening")
	john.show()
	await _glide($Meeting)
	await _say("meet")
	await _glide($JumpGuide)
	jumped = false
	_begin_crossing($JumpFence)
	bubble.prompt("Press [Spacebar] to jump over that ara-fence bro, it's pretty easy")
	while not (crossed and _beyond($JumpFence) and player.is_on_floor()):
		await get_tree().physics_frame
	bubble.hide()
	await _jump_fence($JumpFence, 1.7)
	await _glide($DashGuide)
	await _near($DashGuide)
	await _say("dash")
	air_dashed = false
	_begin_crossing($DashFence)
	bubble.prompt("Just press [Shift] to dash in the direction you're looking. Dash while looking upwards in the air to dash vertically and clear high spaces, man.")
	while not (crossed and _beyond($DashFence) and player.is_on_floor()):
		await get_tree().physics_frame
	bubble.hide()
	await _jump_fence($DashFence, 4.9)
	await _glide($SlideGuide)
	await _glide($LeapLanding)
	await _near($SlideGuide)
	await _say("slide")
	crossing = null
	slid_beneath = false
	bubble.prompt("Alright tro, this one's easy. Just press [Ctrl] to slide, then slide under that gap. Sliding also makes you move faster!")
	var tuck := create_tween()
	tuck.tween_property($John/Billboard, "scale:y", 0.52, 0.18)
	await tuck.finished
	await _glide($SlideFoot)
	await _glide($SlideExit)
	create_tween().tween_property($John/Billboard, "scale:y", 1.0, 0.18)
	while not (slid_beneath and _beyond($SlideFence)):
		await get_tree().physics_frame
	bubble.hide()
	await _glide($FightGuide)
	await _near($FightGuide)
	await _say("combat")
	bubble.prompt("Pick up that weapon with [F], then [Left Click] to attack with it. Go teach that Arafeller what's what!")
	while not goon_defeated and (first not in stats.inventory.weapons or not _crew_can_see_player()):
		await get_tree().physics_frame
	if not goon_defeated:
		goon.process_mode = Node.PROCESS_MODE_INHERIT
		goon.alert_to_player(player)
	while not goon_defeated:
		await get_tree().physics_frame
	bubble.hide()
	await _glide($RemixTakeoff)
	await _near($RemixTakeoff)
	await _jump_fence($RemixFence, 4.9)
	await _glide($RemixGuide)
	await _near($RemixGuide)
	teaching_remix = true
	await _say("remix")
	bubble.prompt("Pick up that new weapon, then press [Tab]. Put the 2 weapons in to R3MIX them!")
	while result == null or window.is_open:
		await get_tree().physics_frame
	bubble.hide()
	await _glide($Farewell)
	await _near($Farewell)
	await _say("arrival")
	while not _inside_town_arch():
		await get_tree().physics_frame
	SceneTransition.change_scene("res://scenes/game-scenes/Hub.tscn")

func _inside_town_arch() -> bool:
	var offset: Vector3 = player.global_position - $TunnelExit.global_position
	# The Hub tunnel mouth is the circular end of the 29.06 m dark cylinder.
	return _beyond($TunnelExit) and Vector2(offset.x, offset.y).length() < 14.53

func _begin_crossing(fence: StaticBody3D) -> void:
	crossing = fence
	crossed = false
	previous_z = to_local(player.global_position).z

func _physics_process(_delta: float) -> void:
	var p := to_local(player.global_position)
	if crossing and previous_z >= crossing.position.z and p.z < crossing.position.z:
		var shape: CollisionShape3D = crossing.get_node("Collision")
		var top := shape.global_position.y + (shape.shape as BoxShape3D).size.y * 0.5
		var feet := player.collider.global_position.y - player.capsule.height * 0.5
		var used_move := jumped if crossing == $JumpFence else air_dashed
		crossed = used_move and absf(p.x) < 16.0 and feet >= top - 0.15
	previous_z = p.z
	if player.is_sliding and absf(p.z - $SlideFence.position.z) < 0.8 and absf(p.x) < 15.9:
		slid_beneath = true

func _beyond(marker: Node3D) -> bool:
	return player.global_position.z < marker.global_position.z - 0.7

func _near(marker: Node3D) -> void:
	while player.global_position.z > marker.global_position.z + 8.0:
		await get_tree().physics_frame

func _say(cue: String) -> void:
	player.controls_locked = true
	var balloon := DialogueManager.show_dialogue_balloon_scene(john.balloon_scene, john.dialogue_resource, cue)
	await balloon.tree_exited
	player.controls_locked = false

func _glide(marker: Marker3D) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(john, "position", marker.position, maxf(0.45, john.position.distance_to(marker.position) / 11.0))
	await tween.finished

func _crew_can_see_player() -> bool:
	if not goon.detects_position(player.global_position):
		return false
	var eye := goon.global_position + Vector3.UP * 1.5
	var ray := PhysicsRayQueryParameters3D.create(eye, stats.player_camera.global_position, 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _jump_fence(fence: StaticBody3D, height: float) -> void:
	var takeoff := john.position
	var landing := Vector3(takeoff.x, takeoff.y, 2.0 * fence.position.z - takeoff.z)
	_dust()
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		john.position = takeoff.lerp(landing, t) + Vector3.UP * (4.0 * height * t * (1.0 - t))
	, 0.0, 1.0, 0.7 if fence == $JumpFence else 1.0)
	await tween.finished
	_dust()
	var ring := $LandingRing as MeshInstance3D
	ring.position = landing + Vector3.UP * 0.04
	ring.scale = Vector3(0.16, 0.04, 0.16)
	ring.show()
	var ripple := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	ripple.tween_property(ring, "scale", Vector3(0.85, 0.01, 0.85), 0.22)
	ripple.tween_callback(ring.hide)

func _dust() -> void:
	var puff := $LandingPuff as CPUParticles3D
	puff.position = john.position
	puff.restart()
	puff.emitting = true

func _place_weapon(head: WeaponPart, tail: WeaponPart, marker: Marker3D) -> Weapon:
	var head_odds: Array[int] = [0,0,0,0,0]
	var tail_odds: Array[int] = [0,0,0,0,0]
	head_odds[head.rarity - 1] = 100
	tail_odds[tail.rarity - 1] = 100
	var weapon := Weapon.create_drop([head], [tail], head_odds, tail_odds)
	var drop := Weapon.build_model(weapon)
	add_child(drop)
	drop.position = marker.position
	return weapon

func _can_mix(head: Weapon, tail: Weapon) -> bool:
	if result != null or first == null:
		return true
	if teaching_remix and ((head == second and tail == first) or (head == first and tail == second)):
		return true
	return head != first and tail != first and (second == null or (head != second and tail != second))

func _on_remixed(head: Weapon, tail: Weapon, combined: Weapon) -> void:
	if first == null or second == null:
		return
	if (head == second and tail == first) or (head == first and tail == second):
		result = combined

func _guide_remix() -> void:
	for outline in outlines:
		outline.queue_free()
	outlines.clear()
	if not window.is_open or result != null:
		return
	if window.confirm_button.disabled:
		window.status.text = "Use the two weapons John shows you on the road."
	if not teaching_remix:
		return
	var slots: Array[Weapon] = window.working_slots
	if not slots.has(first) or not slots.has(second):
		return
	if window.confirm_button.visible and not window.confirm_button.disabled:
		window.status.text = "Both weapons are in. Confirm your R3MIX."
		_outline(window.confirm_button)
		return
	var destination: int = window.HEAD_SLOT if slots[window.HEAD_SLOT] not in [first, second] else window.TAIL_SLOT
	var source := second if destination == window.HEAD_SLOT else first
	if source in [slots[window.HEAD_SLOT], slots[window.TAIL_SLOT]]:
		source = first if source == second else second
	var part_slot := "HEAD" if destination == window.HEAD_SLOT else "TAIL"
	window.status.text = "Drag %s to %s." % [source.name, part_slot]
	_outline(window.slots[slots.find(source)])
	_outline(window.slots[destination])

func _outline(control: Control) -> void:
	var frame := ReferenceRect.new()
	frame.editor_only = false
	frame.border_color = Color(1.0, 0.82, 0.2)
	frame.border_width = 3.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.z_index = 4
	control.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outlines.append(frame)
