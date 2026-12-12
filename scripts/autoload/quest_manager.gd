extends Node
## Every quest's progress for the current play session (autoload "QuestManager").
## Quests are QuestData resources in res://data/quests/. The player can have any
## number of active quests at once; one of them is "tracked" and shown on the
## HUD (cycle with the quest_cycle action, T by default).
##
## Gameplay moves quests forward by reporting events, for example
## QuestManager.report_event(&"killed:enemytype_zombie_goon"). Every shown,
## unfinished objective whose event matches moves forward. Built-in events:
##   entered:<scene file name>   a level was loaded, e.g. entered:sewers
##   killed:<EnemyData id>       an enemy died
##
## Dialogue files can call the public functions directly, e.g.
## `do QuestManager.accept("flush_em_out")` or `if QuestManager.has_flag("zala_met")`.
## RunStats retains completed level objectives alongside their replay records.

enum Status { NOT_STARTED, ACTIVE, COMPLETED }

const QUEST_FOLDER := "res://data/quests/"

signal quest_accepted(quest: QuestData)
## An objective's count changed (also fires on completion or when an attempt restarts).
signal objective_progressed(quest: QuestData, objective: QuestObjective)
signal objective_completed(quest: QuestData, objective: QuestObjective)
## The next stage of objectives became visible.
signal stage_revealed(quest: QuestData)
signal quest_completed(quest: QuestData)
## The quest shown on the HUD changed. null when no quest is active.
signal tracked_quest_changed(quest: QuestData)

var _quests: Dictionary[StringName, QuestData] = {}
var _status: Dictionary[StringName, int] = {}
## Quest id -> {objective id: count}.
var _progress: Dictionary[StringName, Dictionary] = {}
## Active quest ids, in the order they were accepted.
var _active: Array[StringName] = []
var _tracked: StringName = &""
var _flags: Dictionary[StringName, bool] = {}


var replay_path := ""
var _campaign: Dictionary
var _skip_entry_event := false


func clear_session() -> void:
	_status.clear()
	_progress.clear()
	_active.clear()
	_tracked = &""
	_flags.clear()
	_campaign.clear()
	replay_path = ""
	_skip_entry_event = false


func begin_replay(path: String) -> void:
	assert(replay_path.is_empty())
	_campaign = {"status": _status, "progress": _progress, "active": _active,
			"tracked": _tracked, "flags": _flags}
	_status = {}
	_progress = {}
	_active = []
	_tracked = &""
	_flags = {}
	replay_path = path


func end_replay() -> void:
	if replay_path.is_empty():
		return
	_status = _campaign.status
	_progress = _campaign.progress
	_active = _campaign.active
	_tracked = _campaign.tracked
	_flags = _campaign.flags
	_campaign = {}
	replay_path = ""
	tracked_quest_changed.emit(get_tracked_quest())


func _before_scene_ready(path: String) -> void:
	if not replay_path.is_empty() and replay_path != path:
		end_replay()
		_skip_entry_event = true


## Called after a retry commits and before the incoming room and boss nodes read objectives.
func reset_level_quests(ids: Array) -> void:
	for id: StringName in ids:
		_status.erase(id)
		_progress.erase(id)
		_active.erase(id)
		if _tracked == id:
			_tracked = &""


## Only the objectives of a finished level are kept between launches.
func finished_story(ids: Array) -> Dictionary:
	var story := {}
	for id: StringName in ids:
		if is_accepted(id):
			story[id] = _progress[id].duplicate()
	return story


func restore_finished_story(ids: Array, story: Dictionary) -> void:
	for id: StringName in ids:
		var quest := get_quest(id)
		if quest == null or not story.get(id) is Dictionary or is_accepted(id):
			continue
		_progress[id] = {}
		for objective in quest.objectives:
			var count: Variant = story[id].get(objective.id, 0)
			if count is int:
				_progress[id][objective.id] = clampi(count, 0, objective.count)
		if get_current_stage(quest) == 1 << 30:
			_status[id] = Status.COMPLETED
		else:
			_status[id] = Status.ACTIVE
			_active.append(id)
			if _tracked == &"":
				_tracked = id


func _ready() -> void:
	_load_quests()
	SceneTransition.scene_committed.connect(_before_scene_ready)
	get_tree().scene_changed.connect(_on_scene_changed)


# --- Quests -------------------------------------------------------------------

## Adds a quest that isn't in res://data/quests/ (e.g. one built in code).
func register_quest(quest: QuestData) -> void:
	if quest == null or quest.id == &"":
		push_warning("QuestManager: a quest without an id was skipped.")
		return
	if _quests.has(quest.id) and _quests[quest.id] != quest:
		push_warning("QuestManager: two quests use the id '%s'; keeping the first." % quest.id)
		return
	_quests[quest.id] = quest


func get_quest(id: StringName) -> QuestData:
	return _quests.get(id)


func get_status(id: StringName) -> Status:
	return _status.get(id, Status.NOT_STARTED) as Status


func is_active(id: StringName) -> bool:
	return get_status(id) == Status.ACTIVE


func is_completed(id: StringName) -> bool:
	return get_status(id) == Status.COMPLETED


## True once the quest was accepted, whether or not it's finished.
func is_accepted(id: StringName) -> bool:
	return get_status(id) != Status.NOT_STARTED


## Active quests in the order they were accepted.
func get_active_quests() -> Array[QuestData]:
	var list: Array[QuestData] = []
	for id in _active:
		list.append(_quests[id])
	return list


## Starts a quest and tracks it. Returns false if it's unknown or already taken.
func accept(id: StringName) -> bool:
	var quest := get_quest(id)
	if quest == null:
		push_error("QuestManager: no quest with the id '%s' in %s." % [id, QUEST_FOLDER])
		return false
	if is_accepted(id):
		return false
	_status[id] = Status.ACTIVE
	_progress[id] = {}
	_active.append(id)
	quest_accepted.emit(quest)
	track(id)
	return true


# --- Objectives ---------------------------------------------------------------

func get_progress(id: StringName, objective_id: StringName) -> int:
	return _progress.get(id, {}).get(objective_id, 0)


func is_objective_done(id: StringName, objective_id: StringName) -> bool:
	var quest := get_quest(id)
	var objective := quest.get_objective(objective_id) if quest else null
	return objective != null and get_progress(id, objective_id) >= objective.count


## The lowest stage that still has unfinished required objectives. Objectives in
## this stage and earlier ones are shown.
func get_current_stage(quest: QuestData, fresh := false) -> int:
	var stage := -1
	for objective in quest.objectives:
		if objective.optional or (not fresh and _is_done(quest, objective)):
			continue
		if stage == -1 or objective.stage < stage:
			stage = objective.stage
	if stage == -1:
		return 1 << 30 # Everything required is done: show it all.
	return stage


## Objectives the player can currently see, in the quest's order.
func get_shown_objectives(quest: QuestData, fresh := false) -> Array[QuestObjective]:
	var shown: Array[QuestObjective] = []
	var stage := get_current_stage(quest, fresh)
	for objective in quest.objectives:
		if objective.always_visible or objective.stage <= stage:
			shown.append(objective)
	return shown


func display_title(quest: QuestData) -> String:
	var title := quest.title
	for objective in get_shown_objectives(quest):
		if not objective.tracker_title.is_empty():
			title = objective.tracker_title
	return title


## Moves every shown, unfinished objective that listens for this event.
func report_event(event: StringName, amount: int = 1) -> void:
	if event == &"" or amount <= 0:
		return
	for id in _active.duplicate():
		var quest := _quests[id]
		# Read the shown list once so an objective revealed by this same event
		# doesn't also count it.
		for objective in get_shown_objectives(quest):
			if objective.event == event and is_active(id) and not _is_done(quest, objective):
				_add_progress(quest, objective, amount)


## Moves one objective forward from code. It has to be shown already.
func advance(id: StringName, objective_id: StringName, amount: int = 1) -> void:
	var objective := _find_active_objective(id, objective_id)
	if objective != null and objective in get_shown_objectives(_quests[id]):
		_add_progress(_quests[id], objective, amount)


## Clears progress on a shown, unfinished objective when the player retries it.
func restart_objective(id: StringName, objective_id: StringName) -> void:
	var objective := _find_active_objective(id, objective_id)
	if objective == null:
		return
	var quest := _quests[id]
	var progress := get_progress(id, objective_id)
	if progress > 0 and progress < objective.count and objective in get_shown_objectives(quest):
		_progress[id][objective_id] = 0
		objective_progressed.emit(quest, objective)


## Finishes one objective from code, even one that isn't shown yet.
func complete_objective(id: StringName, objective_id: StringName) -> void:
	var objective := _find_active_objective(id, objective_id)
	if objective != null:
		_add_progress(_quests[id], objective, objective.count)


# --- Tracking -----------------------------------------------------------------

func get_tracked_quest() -> QuestData:
	return _quests.get(_tracked)


func track(id: StringName) -> void:
	if not is_active(id) or _tracked == id:
		return
	_tracked = id
	tracked_quest_changed.emit(_quests[id])


## Tracks the next active quest (wraps around).
func track_next() -> void:
	if _active.size() < 2:
		return
	var index := _active.find(_tracked)
	track(_active[(index + 1) % _active.size()])


# --- Flags (for dialogue) -----------------------------------------------------

func has_flag(flag: StringName) -> bool:
	return _flags.get(flag, false)


func set_flag(flag: StringName, value: bool = true) -> void:
	_flags[flag] = value


# --- Internals ----------------------------------------------------------------

func _load_quests() -> void:
	if not DirAccess.dir_exists_absolute(QUEST_FOLDER):
		return
	for file in ResourceLoader.list_directory(QUEST_FOLDER):
		if file.ends_with("/"):
			continue
		var quest := load(QUEST_FOLDER + file) as QuestData
		if quest != null:
			register_quest(quest)


func _is_done(quest: QuestData, objective: QuestObjective) -> bool:
	return get_progress(quest.id, objective.id) >= objective.count


func _find_active_objective(id: StringName, objective_id: StringName) -> QuestObjective:
	if not is_active(id):
		return null
	var objective := _quests[id].get_objective(objective_id)
	if objective == null:
		push_warning("QuestManager: quest '%s' has no objective '%s'." % [id, objective_id])
	return objective


func _add_progress(quest: QuestData, objective: QuestObjective, amount: int) -> void:
	var before := get_progress(quest.id, objective.id)
	var after := mini(before + amount, objective.count)
	if after == before:
		return
	var stage_before := get_current_stage(quest)
	_progress[quest.id][objective.id] = after
	objective_progressed.emit(quest, objective)
	if after >= objective.count:
		objective_completed.emit(quest, objective)
	if get_current_stage(quest) == 1 << 30:
		_complete_quest(quest)
	elif get_current_stage(quest) != stage_before:
		stage_revealed.emit(quest)


func _complete_quest(quest: QuestData) -> void:
	_status[quest.id] = Status.COMPLETED
	_active.erase(quest.id)
	quest_completed.emit(quest)
	if _tracked == quest.id:
		_tracked = &""
		if _active.is_empty():
			tracked_quest_changed.emit(null)
		else:
			track(_active[0])


func _on_scene_changed() -> void:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path.is_empty():
		return
	_before_scene_ready(scene.scene_file_path) # Also covers direct scene changes.
	if _skip_entry_event:
		_skip_entry_event = false
		return
	report_event(StringName("entered:" + scene.scene_file_path.get_file().get_basename().to_lower()))
