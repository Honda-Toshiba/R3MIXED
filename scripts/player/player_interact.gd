class_name PlayerInteract
extends Node
## Lets the player talk to NPCs and use other interactables (like quest start
## points): aim at one within reach and press "interact". Anything with an
## interact(interactor) method that returns a UI node works; an optional
## can_interact() can switch it off. While aiming, the crosshair turns into a
## ring with a spinning key hint under it. While the returned UI is open,
## movement and mouse look are locked and the HUD and weapon view are hidden;
## for NPCs the view also eases toward their face (get_look_point()), like the
## speaker cameras in Ebebebebe 3.

signal dialogue_started(npc: Node)
signal dialogue_finished(npc: Node)

@export var movement: PlayerMovement
@export var camera: Camera3D
## The node that pitches the view up and down (the player's Head).
@export var head: Node3D
@export var ray_length: float = 3.0
## Layers the ray can hit. NPCs live on Ground (layer 1) so walls block the ray;
## they stay off Interactable (layer 4), which the weapon pickup ray expects to
## hold only weapon drops.
@export_flags_3d_physics var ray_mask: int = 1
## The crosshair to hide while the ring hint is showing.
@export var crosshair: CanvasItem
## Canvas layers (HUD, weapon view) hidden while talking.
@export var hide_while_talking: Array[CanvasLayer] = []
## Seconds the view takes to turn toward the NPC.
@export var turn_time: float = 0.35
@export var prompt_scene: PackedScene = preload("res://scenes/ui/interact_prompt.tscn")

var _prompt: CanvasLayer
var _target: Node = null
var _talking_to: Node = null
var _cooldown := 0.0
var _hidden: Array[CanvasLayer] = []


func _ready() -> void:
	_prompt = prompt_scene.instantiate()
	add_child(_prompt)


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _talking_to != null:
		return
	_set_target(_find_npc())


func _unhandled_input(event: InputEvent) -> void:
	if _talking_to != null or _target == null or _cooldown > 0.0:
		return
	if event.is_action_pressed("interact") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_start_dialogue(_target)


func is_talking() -> bool:
	return _talking_to != null


func _find_npc() -> Node:
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * ray_length
	var query := PhysicsRayQueryParameters3D.create(from, to, ray_mask, [movement.get_rid()])
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not hit.collider.has_method(&"interact"):
		return null
	# Things like quest start points are only usable some of the time.
	if hit.collider.has_method(&"can_interact") and not hit.collider.can_interact():
		return null
	return hit.collider


func _set_target(npc: Node) -> void:
	if npc == _target:
		return
	_target = npc
	_prompt.visible = npc != null
	if is_instance_valid(crosshair):
		crosshair.visible = npc == null


func _start_dialogue(npc: Node) -> void:
	_set_target(null)
	_talking_to = npc
	movement.controls_locked = true
	for layer in hide_while_talking:
		if is_instance_valid(layer) and layer.visible:
			layer.hide()
			_hidden.append(layer)
	if npc.has_method(&"get_look_point"):
		_turn_toward(npc.get_look_point())
	var balloon: Node = npc.interact(movement)
	if balloon == null:
		_end_dialogue(npc)
		return
	balloon.tree_exited.connect(_end_dialogue.bind(npc), CONNECT_ONE_SHOT)
	dialogue_started.emit(npc)


func _end_dialogue(npc: Node) -> void:
	if not is_inside_tree():
		return
	if is_instance_valid(movement):
		movement.controls_locked = false
	for layer in _hidden:
		if is_instance_valid(layer):
			layer.show()
	_hidden.clear()
	_talking_to = null
	_cooldown = 0.3
	dialogue_finished.emit(npc)


## Eases the body's yaw and the head's pitch so the camera looks at the point.
func _turn_toward(point: Vector3) -> void:
	var dir := point - camera.global_position
	var parent := movement.get_parent() as Node3D
	if parent != null:
		dir = parent.global_basis.inverse() * dir
	if Vector2(dir.x, dir.z).length() < 0.01:
		return
	var yaw := atan2(-dir.x, -dir.z)
	yaw = movement.rotation.y + wrapf(yaw - movement.rotation.y, -PI, PI)
	var max_pitch := deg_to_rad(movement.max_pitch_degrees)
	var pitch := clampf(atan2(dir.y, Vector2(dir.x, dir.z).length()), -max_pitch, max_pitch)
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(movement, "rotation:y", yaw, turn_time)
	tween.tween_property(head, "rotation:x", pitch, turn_time)
