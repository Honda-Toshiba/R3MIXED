extends Node
## Carries the player's weapons, selected slot and health from one level to the
## next (autoload "PlayerState"). Every level has its own Player instance, so
## just before SceneTransition swaps levels this takes a snapshot of the old
## player, and once the new level is ready it hands everything to the new one.
## The same Weapon resources move over, so anything stored on them (parts,
## quality, future part XP) comes along. Viewmodels are rebuilt, which means
## ability cooldowns and movement state (dash charges etc.) start fresh.

var _has_snapshot := false
var _weapons: Array[Weapon] = []
var _slot := 0
var _health := 0


func _ready() -> void:
	SceneTransition.scene_leaving.connect(_on_scene_leaving)
	get_tree().scene_changed.connect(_on_scene_changed)


## Remembers the current level's player. Called automatically by level changes
## through SceneTransition; call it yourself before any other kind of swap.
func capture() -> void:
	var player := find_player()
	if player == null:
		return
	_weapons = player.inventory.weapons.duplicate()
	_slot = player.current_slot
	_health = player.health
	_has_snapshot = true


## Gives the remembered weapons, slot and health to the current level's player.
## Keeps the snapshot if the level has no player (e.g. a menu) for the next one.
func restore() -> void:
	if not _has_snapshot:
		return
	var player := find_player()
	if player == null:
		return
	_has_snapshot = false
	var inventory := player.inventory
	for slot in mini(_weapons.size(), inventory.weapons.size()):
		var weapon := _weapons[slot]
		if weapon != null:
			inventory.set_weapon(slot, weapon, Weapon.build_viewmodel(weapon))
	# Don't carry a dead player into the next level.
	player.health = _health if _health > 0 else player.max_health
	player.switch_slot(clampi(_slot, 0, inventory.weapons.size() - 1))


## The Player (player_manager) node of the current level, or null.
func find_player() -> Player:
	var body := get_tree().get_first_node_in_group(&"player")
	if body == null:
		return null
	for child in body.get_children():
		if child is Player:
			return child
	return null


func _on_scene_leaving(_path: String) -> void:
	capture()


func _on_scene_changed() -> void:
	restore()
