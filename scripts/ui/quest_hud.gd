class_name QuestHUD
extends Control
## Quest HUD, after Borderlands 2's mission tracker: the tracked quest's title and
## current objectives sit in the top-right corner, and "NEW QUEST" / "QUEST
## UPDATED" / "QUEST COMPLETE" banners pop up top-centre. Press quest_cycle (T)
## to track the next active quest. Untracked quests still progress and still
## show banners.
##
## Lives in the player's HUD layer, so it hides with the HUD during dialogue and
## menus. Banners wait until the HUD is visible again (and the level has faded
## in) so they're never missed.

@export var cycle_action: StringName = &"quest_cycle"
@export var tracker_width: float = 470.0
## Distance of the tracker from the screen's top-right corner (1080p pixels).
@export var tracker_margin: Vector2 = Vector2(44, 70)
@export var banner_top: float = 150.0
## Seconds a banner stays fully visible.
@export var banner_hold: float = 2.2
@export var objective_font: Font = preload("res://assets/fonts/font_takeover.ttf")
@export var objective_font_size: int = 22

const BANNER_COLORS := {
	&"new": Color(1.0, 0.85, 0.25),
	&"updated": Color(1.0, 1.0, 1.0),
	&"complete": Color(0.45, 0.9, 0.3),
}
const SLIDE_TIME := 0.3

@onready var _tracker: Control = %Tracker
@onready var _title: Label = %TrackerTitle
@onready var _count: Label = %TrackerCount
@onready var _objectives: VBoxContainer = %Objectives
@onready var _cycle_hint: Control = %CycleHint
@onready var _cycle_key: Label = %CycleKey
@onready var _banner: Control = %Banner
@onready var _banner_header: Label = %BannerHeader
@onready var _banner_title: Label = %BannerTitle

var _layer: CanvasLayer
var _scale := 1.0
var _tracker_home := Vector2.ZERO
## The quest the tracker is showing (may lag behind the tracked one while sliding).
var _shown_quest: QuestData
var _rows: Dictionary[QuestObjective, QuestObjectiveRow] = {}
var _tracker_dirty := true
var _tracker_busy := false
var _tracker_hold_until := 0.0
var _banners: Array[Dictionary] = []
var _banner_busy := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer = _find_layer()
	_cycle_key.text = _key_text(cycle_action)
	_tracker.hide()
	_banner.hide()
	QuestManager.quest_accepted.connect(_on_quest_accepted)
	QuestManager.objective_progressed.connect(_on_objective_progressed)
	QuestManager.objective_completed.connect(_on_objective_completed)
	QuestManager.stage_revealed.connect(_on_stage_revealed)
	QuestManager.quest_completed.connect(_on_quest_completed)
	QuestManager.tracked_quest_changed.connect(_on_tracked_quest_changed)
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()
	# Already tracking something (e.g. after a level change): show it straight away.
	_show_tracker_now(QuestManager.get_tracked_quest())


func _process(_delta: float) -> void:
	if not _can_show():
		return
	if _tracker_dirty and not _tracker_busy and _now() >= _tracker_hold_until:
		_swap_tracker()
	if not _banner_busy and not _banners.is_empty():
		_play_banner(_banners.pop_front())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(cycle_action) and not event.is_echo() and _can_show():
		get_viewport().set_input_as_handled()
		QuestManager.track_next()


# --- QuestManager signals -----------------------------------------------------

func _on_quest_accepted(quest: QuestData) -> void:
	_queue_banner(&"new", "NEW QUEST", quest)
	_update_cycle_hint()


func _on_objective_progressed(quest: QuestData, objective: QuestObjective) -> void:
	if quest == _shown_quest and _rows.has(objective):
		_rows[objective].refresh()


func _on_objective_completed(quest: QuestData, _objective: QuestObjective) -> void:
	# Decide after QuestManager finishes this update: if the quest just ended,
	# the "QUEST COMPLETE" banner covers it.
	_banner_for_objective.call_deferred(quest)


func _banner_for_objective(quest: QuestData) -> void:
	if QuestManager.is_active(quest.id):
		_queue_banner(&"updated", "QUEST UPDATED", quest)


func _on_stage_revealed(quest: QuestData) -> void:
	if quest == _shown_quest:
		_add_missing_rows(true)


func _on_quest_completed(quest: QuestData) -> void:
	_queue_banner(&"complete", "QUEST COMPLETE", quest)
	if quest == _shown_quest:
		for row in _rows.values():
			row.refresh()
		# Let the player see the last tick before the tracker slides away.
		_tracker_hold_until = _now() + 1.6
	_update_cycle_hint()


func _on_tracked_quest_changed(_quest: QuestData) -> void:
	_tracker_dirty = true


# --- Tracker ------------------------------------------------------------------

func _swap_tracker() -> void:
	_tracker_dirty = false
	var next := QuestManager.get_tracked_quest()
	if next == _shown_quest:
		return
	_tracker_busy = true
	if _shown_quest != null and _tracker.visible:
		var out := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		out.tween_property(_tracker, "position:x", _tracker_home.x + _slide_distance(), SLIDE_TIME * 0.8)
		await out.finished
	_build_tracker(next)
	if next != null:
		_tracker.position.x = _tracker_home.x + _slide_distance()
		var into := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		into.tween_property(_tracker, "position:x", _tracker_home.x, SLIDE_TIME)
		await into.finished
	_tracker_busy = false


func _show_tracker_now(quest: QuestData) -> void:
	_build_tracker(quest)
	_tracker.position = _tracker_home
	_tracker_dirty = false


func _build_tracker(quest: QuestData) -> void:
	_shown_quest = quest
	for row in _rows.values():
		_objectives.remove_child(row)
		row.queue_free()
	_rows.clear()
	_tracker.visible = quest != null
	if quest == null:
		return
	_title.text = quest.title.to_upper()
	_add_missing_rows(false)
	_update_cycle_hint()
	_tracker.reset_size()


## Adds rows for objectives that became visible, in the quest's order.
func _add_missing_rows(animate: bool) -> void:
	var index := 0
	var delay := 0.0
	for objective in QuestManager.get_shown_objectives(_shown_quest):
		if not _rows.has(objective):
			var row := QuestObjectiveRow.new()
			_objectives.add_child(row)
			_objectives.move_child(row, index)
			row.setup(_shown_quest, objective, objective_font, objective_font_size, _objectives_width())
			_rows[objective] = row
			if animate:
				row.modulate.a = 0.0
				create_tween().tween_property(row, "modulate:a", 1.0, 0.35).set_delay(0.25 + delay)
				delay += 0.15
		index += 1
	_tracker.reset_size()


func _update_cycle_hint() -> void:
	var active := QuestManager.get_active_quests()
	var many := active.size() > 1
	_cycle_hint.visible = many
	_count.visible = many
	if many and _shown_quest != null:
		_count.text = "%d/%d" % [active.find(_shown_quest) + 1, active.size()]


## Inner width of the objectives panel (tracker width minus the panel's margins).
func _objectives_width() -> float:
	var style := (_objectives.get_parent() as PanelContainer).get_theme_stylebox(&"panel")
	return tracker_width - style.get_margin(SIDE_LEFT) - style.get_margin(SIDE_RIGHT)


func _slide_distance() -> float:
	return (tracker_width + tracker_margin.x + 40.0) * _scale


# --- Banners ------------------------------------------------------------------

func _queue_banner(kind: StringName, header: String, quest: QuestData) -> void:
	var entry := {kind = kind, header = header, title = quest.title.to_upper()}
	if not _banners.is_empty() and _banners.back() == entry:
		return
	_banners.append(entry)


func _play_banner(entry: Dictionary) -> void:
	_banner_busy = true
	_banner_header.text = entry.header
	_banner_header.add_theme_color_override(&"font_color", BANNER_COLORS[entry.kind])
	_banner_title.text = entry.title
	_banner.reset_size()
	_banner.pivot_offset = _banner.size * 0.5
	_place_banner()
	_banner.modulate.a = 0.0
	_banner.scale = Vector2.ONE * _scale * 0.6
	_banner.show()
	var tween := create_tween()
	tween.set_parallel()
	tween.tween_property(_banner, "modulate:a", 1.0, 0.15)
	tween.tween_property(_banner, "scale", Vector2.ONE * _scale, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_interval(banner_hold)
	tween.chain().tween_property(_banner, "modulate:a", 0.0, 0.3)
	tween.parallel().tween_property(_banner, "position:y", _banner.position.y - 30.0 * _scale, 0.3) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tween.finished
	_banner.hide()
	_banner_busy = false


func _place_banner() -> void:
	var screen := get_viewport_rect().size
	_banner.position = Vector2(screen.x * 0.5 - _banner.size.x * 0.5, banner_top * _scale)


# --- Helpers ------------------------------------------------------------------

func _fit_to_screen() -> void:
	# Sizes are for a 1080p screen; keep them proportional to the screen height.
	var screen := get_viewport_rect().size
	_scale = screen.y / 1080.0
	_tracker.scale = Vector2.ONE * _scale
	_tracker_home = Vector2(screen.x - (tracker_margin.x + tracker_width) * _scale, tracker_margin.y * _scale)
	if not _tracker_busy:
		_tracker.position = _tracker_home
	if not _banner_busy:
		_banner.scale = Vector2.ONE * _scale
		_place_banner()


## True when the HUD is actually on screen.
func _can_show() -> bool:
	if not is_visible_in_tree():
		return false
	if _layer != null and not _layer.visible:
		return false
	return not SceneTransition.is_busy()


func _find_layer() -> CanvasLayer:
	var node := get_parent()
	while node != null and not node is CanvasLayer:
		node = node.get_parent()
	return node as CanvasLayer


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _key_text(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "?"
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var keycode: Key = event.keycode
			if keycode == KEY_NONE:
				keycode = DisplayServer.keyboard_get_keycode_from_physical(event.physical_keycode)
			return OS.get_keycode_string(keycode)
	return "?"
