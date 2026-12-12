extends "res://scripts/enemy/walker_melee.gd"

const BurstEffect := preload("res://scripts/effects/egg_burst.gd")
const CHARGED_COLOR := Color(1.0, 0.14, 0.085)

@export_range(0.1, 5.0, 0.01, "suffix:s") var fuse_time := 1.2
@export_range(0.05, 1.0, 0.01, "suffix:s") var shrink_time := 0.16
@export_range(1.0, 2.5, 0.01) var charged_scale := 1.56
@export var egg_model: Node3D
@export var shell: MeshInstance3D

var _charge_elapsed := 0.0
var _visible_charge := 0.0
var _detonation_queued := false
var _shell_material: StandardMaterial3D
var _shell_color: Color
var _rest_scale: Vector3
@onready var _range_squared := (shape as SphereShape3D).radius ** 2
@onready var _burst: BurstEffect = walker.get_node("EggBurst")


func _ready() -> void:
	_rest_scale = egg_model.scale
	_shell_material = shell.get_active_material(0).duplicate() as StandardMaterial3D
	_shell_color = _shell_material.albedo_color
	_shell_material.emission_enabled = true
	_shell_material.emission = CHARGED_COLOR
	_shell_material.emission_energy_multiplier = 0.0
	shell.set_surface_override_material(0, _shell_material)
	set_process(false)


func update_attack(_delta: float, _grounded: bool, _allow_new_swing := true) -> bool:
	return false


# Tick the fuse independently of the walker's movement and melee hold.
func _physics_process(delta: float) -> void:
	if walker.is_dead:
		return
	if _player_in_range() == null:
		_charge_elapsed = 0.0
		return

	_charge_elapsed = minf(_charge_elapsed + delta, fuse_time)
	set_process(true)
	if _charge_elapsed >= fuse_time and not _detonation_queued:
		_detonation_queued = true
		_detonate.call_deferred()


func _player_in_range() -> Player:
	var body := walker.find_target()
	if body == null or body.is_queued_for_deletion():
		return null
	var player := body.get_node_or_null("player_manager") as Player
	if player == null or player.health <= 0:
		return null
	if global_position.distance_squared_to(player.player_movement.collider.global_position) > _range_squared:
		return null
	return player


func _process(delta: float) -> void:
	var progress := _charge_elapsed / fuse_time
	_visible_charge = maxf(progress, _visible_charge - delta / shrink_time)
	var intensity := smoothstep(0.0, 1.0, _visible_charge)
	egg_model.scale = _rest_scale * lerpf(1.0, charged_scale, intensity)
	_shell_material.albedo_color = _shell_color.lerp(CHARGED_COLOR, intensity)
	_shell_material.emission_energy_multiplier = 0.55 * intensity * intensity
	if _visible_charge == 0.0:
		set_process(false)


func _detonate() -> void:
	if not _detonation_queued:
		return
	_detonation_queued = false
	if walker.is_dead or _charge_elapsed < fuse_time:
		return
	var target := _player_in_range()
	if target == null:
		_charge_elapsed = 0.0
		return

	# The hidden effect is already in the scene so its pipelines can compile at load.
	_burst.reparent(get_tree().current_scene, false)
	_burst.play_at(shell.global_position)
	target.health -= walker.movement_data.attack_damage
	walker.die()
