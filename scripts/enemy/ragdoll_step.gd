extends Area3D

@onready var actor := get_parent() as CharacterBody3D


func _ready() -> void:
	set_physics_process(false)
	body_entered.connect(_on_body_entered)


func _on_body_entered(_body: Node3D) -> void:
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	var bodies := get_overlapping_bodies()
	if bodies.is_empty():
		set_physics_process(false)
		return
	if not actor.is_physics_processing():
		return
	var motion := actor.get_real_velocity()
	if motion.length_squared() < 0.04 or (not actor.is_on_floor() and motion.y >= 0.0):
		return
	var contacts: Dictionary[Enemy, PhysicalBone3D] = {}
	for body in bodies:
		var corpse := Enemy.from_collider(body)
		if corpse:
			corpse.collect_ragdoll_contact(contacts, body, global_position)
	for corpse in contacts:
		corpse.react_to_step(contacts[corpse], motion, global_position)
