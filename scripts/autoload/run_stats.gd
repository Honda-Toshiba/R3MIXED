extends Node

signal results_ready(level_name: String, run: Dictionary, previous_records: Dictionary, replay: bool)

const HUB := "res://scenes/game-scenes/Hub.tscn"
const TUTORIAL := "res://scenes/game-scenes/Tutorial.tscn"
const SEWERS := "res://scenes/game-scenes/sewers.tscn"
const FACTORY := "res://scenes/game-scenes/golden_oose.tscn"
const RECORD_FILE := "user://level_records.cfg"
const STORY := {SEWERS: [&"flush_em_out", &"mechanical_monstrosity"], FACTORY: [&"golden_oose"]}
var _records := ConfigFile.new()

const LEVELS := {
	TUTORIAL: "Tutorial",
	SEWERS: "Sewers",
	FACTORY: "Golden Oose",
}

var level_path := ""
var elapsed := 0.0
var kills := 0
var damage_dealt := 0
var damage_taken := 0
var _health := 0
var _player: Player
var _returning := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_process(false)
	var error := _records.load(RECORD_FILE)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		push_warning("Could not load level records: " + error_string(error))
	for path: String in LEVELS:
		if _records.has_section(path) and records_for(path).is_empty():
			_records.erase_section(path)
		if STORY.has(path) and _records.has_section(path):
			var story: Variant = _records.get_value(path, "story", {})
			if story is Dictionary:
				QuestManager.restore_finished_story(STORY[path], story)
	QuestManager.quest_completed.connect(_on_quest_completed)
	get_tree().scene_changed.connect(_entered_scene)
	_entered_scene.call_deferred() # Also covers running the initial scene with F6.

func _entered_scene() -> void:
	var scene := get_tree().current_scene
	if not scene:
		return
	var path := scene.scene_file_path
	if not LEVELS.has(path):
		level_path = ""
		_player = null
		set_process(false)
		return
	var actor := PlayerState.find_player()
	if path != level_path or not is_instance_valid(_player) or _player != actor:
		level_path = path
		_reset_attempt()
	if actor and (not is_instance_valid(_player) or _player != actor):
		_player = actor
		# PlayerState has restored the incoming health before we start observing.
		_health = actor.health
		actor.health_changed.connect(_health_changed)
	set_process(true)

func _reset_attempt() -> void:
	elapsed = 0.0
	kills = 0
	damage_dealt = 0
	damage_taken = 0


func _process(delta: float) -> void:
	if not _returning and not SceneTransition.is_busy() and _health > 0:
		elapsed += delta

func _health_changed(hp: int, _maximum: int) -> void:
	if not _returning and not SceneTransition.is_busy() and hp < _health:
		if hp == 0:
			_reset_attempt()
		else:
			damage_taken += _health - hp
	_health = hp

func record_strike(hp_removed: int, killed: bool) -> void:
	if level_path.is_empty() or _health <= 0 or _returning or SceneTransition.is_busy() or hp_removed <= 0:
		return
	damage_dealt += hp_removed
	if killed:
		kills += 1

func return_to_hub() -> void:
	if _health <= 0 or _returning or SceneTransition.is_busy():
		return
	_returning = true
	var completed := level_path
	var replay := QuestManager.replay_path == completed and not completed.is_empty()
	var run := {"ms": roundi(elapsed * 1000.0), "kills": kills, "dealt": damage_dealt,
			"taken": damage_taken, "deaths": 0}
	var before := records_for(completed)
	var arrived := await SceneTransition.change_scene(HUB)
	_returning = false
	var scene := get_tree().current_scene
	if arrived and LEVELS.has(completed) and scene and scene.scene_file_path == HUB:
		_records.set_value(completed, "previous", run)
		var best: Dictionary = before.get("best", {})
		_records.set_value(completed, "best", run if best.is_empty() or run.ms < best.ms else best)
		if STORY.has(completed) and (not replay or before.is_empty()):
			_records.set_value(completed, "story", QuestManager.finished_story(STORY[completed]))
		_save_records()
		results_ready.emit(LEVELS[completed], run, before, replay)


func records_for(path: String) -> Dictionary:
	if not _records.has_section(path):
		return {}
	var previous: Variant = _records.get_value(path, "previous", {})
	var best: Variant = _records.get_value(path, "best", {})
	for run: Variant in [previous, best]:
		if not run is Dictionary:
			return {}
		for key in ["ms", "kills", "dealt", "taken", "deaths"]:
			if not run.get(key) is int or run[key] < 0:
				return {}
	# Older records combined several lives. Only zero-death totals are comparable.
	if previous.deaths > 0:
		previous = {}
	if best.deaths > 0:
		best = previous
	return {"previous": previous, "best": best}


func can_replay(path: String) -> bool:
	if _records.has_section(path):
		return true
	# Also accept a live campaign cleared before records were introduced.
	match path:
		SEWERS:
			return QuestManager.is_objective_done(&"mechanical_monstrosity", &"return_surface")
		FACTORY:
			return QuestManager.is_objective_done(&"golden_oose", &"return_to_town")
	return false


func start_replay(path: String) -> bool:
	if not LEVELS.has(path) or SceneTransition.is_busy() or not can_replay(path):
		return false
	if not QuestManager.replay_path.is_empty() or get_tree().current_scene.scene_file_path != HUB:
		return false
	QuestManager.begin_replay(path)
	if await SceneTransition.change_scene(path):
		return true
	QuestManager.end_replay()
	return false


func _on_quest_completed(quest: QuestData) -> void:
	if not QuestManager.replay_path.is_empty():
		return
	for path: String in STORY:
		if quest.id == STORY[path].back() and _records.has_section(path):
			_records.set_value(path, "story", QuestManager.finished_story(STORY[path]))
			_save_records()


## Start a fresh Hub session. Only remove files owned by level progression.
func delete_playtest_save() -> Error:
	if not OS.is_debug_build():
		return ERR_UNAVAILABLE
	if _returning or SceneTransition.is_busy():
		return ERR_BUSY
	for path: String in [RECORD_FILE + ".tmp", RECORD_FILE]:
		if DirAccess.dir_exists_absolute(path):
			return ERR_FILE_CANT_WRITE
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(path)
			if error != OK:
				return error
	# scene_leaving captures the outgoing inventory. Clear it after the swap
	# commits, before the incoming Hub reads quest flags or restores the player.
	SceneTransition.scene_committed.connect(_clear_progress, CONNECT_ONE_SHOT)
	if await SceneTransition.change_scene(HUB):
		return OK
	SceneTransition.scene_committed.disconnect(_clear_progress)
	if not _records.get_sections().is_empty():
		_save_records()
	return ERR_CANT_OPEN


func _clear_progress(_path: String) -> void:
	_records.clear()
	_reset_attempt()
	QuestManager.clear_session()
	PlayerState.clear_session()


func _save_records() -> void:
	var error := _records.save(RECORD_FILE + ".tmp")
	if error == OK:
		error = DirAccess.rename_absolute(RECORD_FILE + ".tmp", RECORD_FILE)
	if error != OK:
		push_warning("Could not save level records: " + error_string(error))


func time_text(ms: int, precise := false) -> String:
	@warning_ignore("integer_division")
	var seconds := ms / 1000
	@warning_ignore("integer_division")
	var clock := ("%d:%02d:%02d" % [seconds / 3600, (seconds / 60) % 60, seconds % 60]
			if seconds >= 3600 else "%d:%02d" % [seconds / 60, seconds % 60])
	return clock + (".%03d" % (ms % 1000) if precise else "")
