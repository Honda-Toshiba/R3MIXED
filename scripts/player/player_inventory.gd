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

func apply_layout(layout: Array[Weapon]) -> bool:
	if layout.size() != max_capacity:
		return false
	var next_models: Dictionary[StringName, Node3D] = {}
	var created: Array[Node3D] = []
	for weapon in layout:
		if weapon == null:
			continue
		if weapon.id == &"" or next_models.has(weapon.id):
			for model in created:
				model.free()
			return false
		var model: Node3D = models.get(weapon.id)
		if not is_instance_valid(model):
			model = Weapon.build_viewmodel(weapon)
			if model == null:
				for item in created:
					item.free()
				return false
			created.append(model)
		next_models[weapon.id] = model
	var previous_models := models
	weapons.assign(layout)
	models = next_models
	# Keep retained viewmodels and their ability timers; dispose only consumed weapons.
	for id in previous_models:
		if not models.has(id) and is_instance_valid(previous_models[id]):
			previous_models[id].free()
	weapons_changed.emit()
	if not created.is_empty():
		weapon_added.emit()
	return true
