class_name Player
extends Node3D

const BASE_CRIT_DAMAGE_MULTIPLIER: float = 3.0

signal health_changed(current_health: int, maximum_health: int)
signal healed(amount: int)
signal slot_changed(slot: int)
signal died

var _healing_remainder: float = 0.0
var is_dead: bool = false

@export var max_health: int:
	set(value):
		max_health = maxi(value, 0)
		health = clampi(health, 0, max_health)

var health: int:
	set(value):
		var previous_health := health
		health = clampi(value, 0, max_health)
		if health <= 0 or health >= max_health:
			_healing_remainder = 0.0
		health_changed.emit(health, max_health)
		if previous_health > 0 and health == 0 and not is_dead:
			is_dead = true
			died.emit()

@export_range(0.1, 2.0, 0.05, "or_greater", "suffix:s") var melee_spacing := 0.5
var _melee_start_left := 0.0
var _enemy_hit_left := 0.0

@export_range(0.0, 100.0, 0.1, "suffix:%") var crit_chance: float = 2.5
@export_range(0.0, 10.0, 0.05, "or_greater") var crit_chance_multiplier: float = 1.0
@export_range(0.0, 10.0, 0.05, "or_greater") var crit_damage_multiplier: float = 1.0
@export_range(0.0, 10.0, 0.05, "or_greater") var movement_speed_multiplier: float = 1.0
@export_range(0.0, 10.0, 0.05, "or_greater") var attack_speed_multiplier: float = 1.0
@export_range(0.0, 10.0, 0.05, "or_greater") var weapon_damage_multiplier: float = 1.0

@export var inventory: PlayerInventory
var current_slot: int = 0
@export var player_weapon: Node3D
@export var player_camera: Camera3D
@export var player_movement: PlayerMovement

var head_ability: PartAbility
var tail_ability: PartAbility
var _guaranteed_crit_sources: Array[PartAbility] = []

func _ready() -> void:
	health = max_health

func _process(delta: float) -> void:
	if inventory == null:
		return
	var recovery_speed := get_ability_recovery_speed_multiplier()
	for model: Node3D in inventory.models.values():
		for part in model.get_children():
			if part is PartAbility:
				part.advance_cooldown_recovery(delta, recovery_speed)

func _physics_process(delta: float) -> void:
	_melee_start_left = maxf(0.0, _melee_start_left - delta)
	_enemy_hit_left = maxf(0.0, _enemy_hit_left - delta)

func try_begin_melee() -> bool:
	if health <= 0 or not is_zero_approx(_melee_start_left):
		return false
	_melee_start_left = melee_spacing
	return true

func take_melee_damage(amount: int) -> void:
	take_enemy_damage(amount)


func take_enemy_damage(amount: int) -> void:
	if not can_process() or Playtest.infinite_health or amount <= 0 or health <= 0 or not is_zero_approx(_enemy_hit_left):
		return
	_enemy_hit_left = melee_spacing
	health -= amount

func heal(amount: float) -> void:
	if amount <= 0.0 or health <= 0 or health >= max_health:
		return
	# Health is stored as integers; carry fractional healing into later hits.
	var total := _healing_remainder + amount
	var whole := floori(total + 0.000001)
	_healing_remainder = maxf(total - whole, 0.0)
	if whole > 0:
		var previous_health := health
		health += whole
		healed.emit(health - previous_health)

func roll_crit() -> bool:
	return randf() < get_crit_chance() / 100.0

func get_crit_chance() -> float:
	if not _guaranteed_crit_sources.is_empty():
		return 100.0
	var passive_multiplier := _get_weapon_passive_multiplier(PartStatBonus.Stat.CRIT_CHANCE)
	return clampf(crit_chance * maxf(crit_chance_multiplier, 0.0) * passive_multiplier, 0.0, 100.0)

func get_crit_damage_multiplier() -> float:
	var passive_multiplier := _get_weapon_passive_multiplier(PartStatBonus.Stat.CRIT_DAMAGE)
	return BASE_CRIT_DAMAGE_MULTIPLIER * maxf(crit_damage_multiplier, 0.0) * passive_multiplier

func get_movement_speed_multiplier() -> float:
	return maxf(movement_speed_multiplier, 0.0) * _get_weapon_passive_multiplier(PartStatBonus.Stat.MOVEMENT_SPEED)

func get_attack_speed_multiplier() -> float:
	return maxf(attack_speed_multiplier, 0.0) * _get_weapon_passive_multiplier(PartStatBonus.Stat.ATTACK_SPEED)

func get_weapon_damage_multiplier() -> float:
	return maxf(weapon_damage_multiplier, 0.0)

func get_ability_recovery_speed_multiplier() -> float:
	return _get_weapon_passive_multiplier(PartStatBonus.Stat.ABILITY_RECOVERY_SPEED)

func _get_weapon_passive_multiplier(stat: PartStatBonus.Stat) -> float:
	var weapon := get_current_weapon()
	return weapon.get_passive_multiplier(stat) if weapon != null else 1.0

func add_guaranteed_crit_source(ability: PartAbility) -> void:
	if ability not in _guaranteed_crit_sources:
		_guaranteed_crit_sources.append(ability)

func remove_guaranteed_crit_source(ability: PartAbility) -> void:
	_guaranteed_crit_sources.erase(ability)

# Weapons and Inventory
func pickup_weapon(w: Weapon, model: Node3D) -> void:
	if get_current_weapon() != null:
		if inventory.add_weapon(w, model) != null:
			return
		drop_weapon(current_slot)

	inventory.set_weapon(current_slot, w, model)
	switch_slot(current_slot)
	
func drop_weapon(slot: int) -> void:
	# Launch weapon model
	var model = Weapon.build_model(inventory.weapons[slot])
	get_tree().current_scene.add_child(model)
	
	model.collision_layer = 1 << (3 - 1)	# Prevent from colliding with player
	
	model.global_position = global_position
	model.rotation = Vector3(
		randf_range(0.0, TAU),
		randf_range(0.0, TAU),
		randf_range(0.0, TAU)
	)
	throw_weapon(model)
	
	# Clear inventory slot
	inventory.remove_weapon(inventory.weapons[slot])
	if slot == current_slot:
		switch_slot(current_slot)
	
func switch_slot(slot: int) -> void:
	if inventory == null or slot < 0 or slot >= inventory.weapons.size():
		return
	var weapon := inventory.weapons[slot]
	var viewmodel: Node3D = inventory.models[weapon.id] if weapon != null else null
	var mounted := player_weapon.get_child(0) if player_weapon.get_child_count() > 0 else null
	if mounted != viewmodel:
		for child in player_weapon.get_children():
			for part in child.get_children():
				if part is PartAbility:
					part.end_duration()
			player_weapon.remove_child(child)
		if viewmodel != null:
			player_weapon.add_child(viewmodel)
	current_slot = slot
	head_ability = null
	tail_ability = null
	# Weapon.build_viewmodel adds the head first and the tail second.
	if viewmodel != null and viewmodel.get_child_count() > 0:
		head_ability = viewmodel.get_child(0) as PartAbility
	if viewmodel != null and viewmodel.get_child_count() > 1:
		tail_ability = viewmodel.get_child(1) as PartAbility
	slot_changed.emit(current_slot)

func get_current_weapon() -> Weapon:
	if inventory == null or current_slot < 0 or current_slot >= inventory.weapons.size():
		return null
	return inventory.weapons[current_slot]

func apply_inventory_layout(layout: Array[Weapon]) -> bool:
	var held_weapon := get_current_weapon()
	var previous_head := head_ability
	var previous_tail := tail_ability
	head_ability = null
	tail_ability = null
	if not inventory.apply_layout(layout):
		head_ability = previous_head
		tail_ability = previous_tail
		return false
	var selected := inventory.weapons.find(held_weapon) if held_weapon != null else -1
	if selected < 0:
		selected = clampi(current_slot, 0, inventory.weapons.size() - 1)
		if inventory.weapons[selected] == null:
			for index in range(inventory.weapons.size()):
				if inventory.weapons[index] != null:
					selected = index
					break
	switch_slot(selected)
	return true


# Input handling
func _unhandled_input(event: InputEvent) -> void:
	if is_dead:
		return
	for action in InputMap.get_actions():
		# Switch slot
		if action.begins_with("slot_") and event.is_action_pressed(action):
			var slot = action.trim_prefix("slot_").to_int()
			switch_slot(slot)

	# Activate abilities once per input event.
	if event.is_action_pressed("ability_head") and is_instance_valid(head_ability):
		if not head_ability.initialized:
			head_ability.initialize(player_movement, self)
		head_ability.activate()
	if event.is_action_pressed("ability_tail") and is_instance_valid(tail_ability):
		if not tail_ability.initialized:
			tail_ability.initialize(player_movement, self)
		tail_ability.activate()

# Helpers

func throw_weapon(body: RigidBody3D) -> void:
	var force := randf_range(7.0, 9.0)
	var dir := -player_camera.global_transform.basis.z
	body.apply_central_impulse(dir * force)
