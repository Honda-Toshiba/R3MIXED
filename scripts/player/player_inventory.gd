class_name PlayerInventory
extends Node

signal weapons_changed()
signal weapon_added()

@export var max_capacity: int
var weapons: Array[Weapon] 
var models: Dictionary[StringName, Node3D] = {}

func _ready() -> void:
	# Initialization
	weapons = []
	weapons.resize(max_capacity)

func _exit_tree() -> void:
	# Unequipped viewmodels are kept outside the scene tree while in inventory.
	for model: Node3D in models.values():
		if is_instance_valid(model) and model.get_parent() == null:
			model.free()
	models.clear()

func add_weapon(w: Weapon, model: Node3D) -> Weapon:
	var slot := weapons.find(null)
	if slot < 0:
		return null
	
	set_weapon(slot, w, model)
	return w

func set_weapon(slot: int, w: Weapon, model: Node3D) -> void:
	weapons[slot] = w
	models[w.id] = model
	weapons_changed.emit()
	weapon_added.emit()

func remove_weapon(w: Weapon) -> void:
	if w == null:
		return
	var slot := weapons.find(w)
	if slot < 0:
		return
	weapons[slot] = null
	var model: Node3D = models.get(w.id)
	models.erase(w.id)
	if is_instance_valid(model):
		model.queue_free()
	weapons_changed.emit()
	return
