extends Node
## Carries the player's weapons, selected slot and health from one level to the
## next (autoload "PlayerState"). Every level has its own Player instance, so
## just before SceneTransition swaps levels this takes a snapshot of the old
## player, and once the new level is ready it hands everything to the new one.
## The same Weapon resources move over, so anything stored on them (parts,
## quality, future part XP) comes along. Viewmodels are rebuilt, which means
## ability cooldowns and movement state (dash charges etc.) start fresh.
## A separate copy of the state on level entry is kept for death retries, so
## loot and remixes from a failed attempt never overwrite that checkpoint.

var _has_snapshot := false
var _weapons: Array[Weapon] = []
var _slot := 0
var _health := 0

var _entry_scene := ""
var _entry_weapons: Array[Weapon] = []
var _entry_slot := 0
var _entry_health := 0
var _restarting := false
var _before_tutorial: Dictionary


func _ready() -> void:
	SceneTransition.scene_leaving.connect(_on_scene_leaving)
	SceneTransition.scene_committed.connect(_on_scene_committed)
	get_tree().scene_changed.connect(_on_scene_changed)


func clear_session() -> void:
	_has_snapshot = false
	_weapons = []
	_slot = 0
	_health = 0
	_entry_scene = ""
	_entry_weapons = []
	_entry_slot = 0
	_entry_health = 0
	_before_tutorial.clear()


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
	var inventory := player.inventory
	var layout: Array[Weapon] = []
	layout.resize(inventory.weapons.size())
	for slot in mini(_weapons.size(), inventory.weapons.size()):
		layout[slot] = _weapons[slot]
	if not player.apply_inventory_layout(layout):
		return
	_has_snapshot = false
	# Don't carry a dead player into the next level.
	player.health = _health if _health > 0 else player.max_health
	player.switch_slot(clampi(_slot, 0, inventory.weapons.size() - 1))

## Save only after the incoming state has been restored and the level is ready.
func capture_level_entry() -> void:
	var player := find_player()
	var scene := get_tree().current_scene
	if player == null or scene == null:
		return
	_entry_scene = scene.scene_file_path
	_entry_weapons = _copy_weapons(player.inventory.weapons)
	_entry_slot = player.current_slot
	_entry_health = player.health

func can_restart_level() -> bool:
	return not _entry_scene.is_empty() and ResourceLoader.exists(_entry_scene)

func restart_current_level() -> bool:
	if SceneTransition.is_busy() or not can_restart_level():
		return false
	_restarting = true
	var succeeded: bool = await SceneTransition.change_scene(_entry_scene)
	_restarting = false
	return succeeded

func _copy_weapons(weapons: Array[Weapon]) -> Array[Weapon]:
	var copies: Array[Weapon] = []
	for weapon in weapons:
		copies.append(weapon.copy_state() if weapon != null else null)
	return copies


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
	if _restarting:
		# Do not replace the entry inventory with the dead player's failed run.
		_weapons = _copy_weapons(_entry_weapons)
		_slot = _entry_slot
		_health = _entry_health
		_has_snapshot = true
	else:
		capture()


func _on_scene_committed(path: String) -> void:
	if not _restarting or not RunStats.STORY.has(path):
		return
	# F6 can open a previously completed campaign scene without using a Hub entrance.
	if QuestManager.replay_path.is_empty() and RunStats.can_replay(path):
		QuestManager.begin_replay(path)
	QuestManager.reset_level_quests(RunStats.STORY[path])


func _on_scene_changed() -> void:
	var path := get_tree().current_scene.scene_file_path
	if path == RunStats.TUTORIAL and QuestManager.replay_path == path and _before_tutorial.is_empty():
		_before_tutorial = {"weapons": _weapons, "slot": _slot, "health": _health}
		_has_snapshot = false
	elif path != RunStats.TUTORIAL and not _before_tutorial.is_empty():
		_weapons = _before_tutorial.weapons
		_slot = _before_tutorial.slot
		_health = _before_tutorial.health
		_has_snapshot = true
		_before_tutorial = {}
	restore()
	capture_level_entry()
