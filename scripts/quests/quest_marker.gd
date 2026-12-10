class_name QuestMarker
extends Node3D
## A big bobbing, spinning arrow that points at a quest objective's location, like
## Borderlands' waypoints. It only shows while the objective is on screen in the
## HUD tracker: its quest is the tracked one, the objective is visible and it
## isn't done yet. While it's active, the QuestHUD also draws a small marker for
## it whenever the spot is off screen or hidden behind something.
##
## The node's origin is the arrow's tip; put it a little above the target.

@export var quest: QuestData
## The objective this marker belongs to (QuestObjective.id).
@export var objective_id: StringName = &""
## Size of the arrow (1 = 2.2 m tall).
@export_range(0.1, 10.0, 0.05, "or_greater") var arrow_scale: float = 2.0
## How far the arrow bobs up and down, in metres.
@export var bob_height: float = 0.3
@export var bob_speed: float = 2.2
## Spin speed in turns per second.
@export var spin_speed: float = 0.35

@onready var _arrow: Node3D = %Arrow

var _active := false
var _time := 0.0
var _tween: Tween


func _ready() -> void:
	add_to_group(&"quest_markers")
	_arrow.scale = Vector3.ZERO
	_arrow.hide()
	QuestManager.tracked_quest_changed.connect(_refresh.unbind(1))
	QuestManager.objective_progressed.connect(_refresh.unbind(2))
	QuestManager.stage_revealed.connect(_refresh.unbind(1))
	QuestManager.quest_completed.connect(_refresh.unbind(1))
	_refresh()


func _process(delta: float) -> void:
	if not _arrow.visible:
		return
	_time += delta
	_arrow.position.y = (sin(_time * bob_speed * TAU * 0.5) * 0.5 + 0.5) * bob_height
	_arrow.rotation.y = fmod(_time * spin_speed * TAU, TAU)


## True while the objective should be pointed at.
func is_marker_active() -> bool:
	return _active


## World point the HUD marker should point at (the arrow's tip).
func get_marker_position() -> Vector3:
	return global_position


## Middle of the arrow: the HUD checks whether this point is in view.
func get_aim_position() -> Vector3:
	return global_position + Vector3.UP * 1.1 * arrow_scale


func _refresh() -> void:
	var active := _should_show()
	if active == _active:
		return
	_active = active
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_BACK)
	if active:
		_arrow.show()
		_tween.set_ease(Tween.EASE_OUT).tween_property(_arrow, "scale", Vector3.ONE * arrow_scale, 0.4)
	else:
		_tween.set_ease(Tween.EASE_IN).tween_property(_arrow, "scale", Vector3.ZERO, 0.3)
		_tween.tween_callback(_arrow.hide)


func _should_show() -> bool:
	if quest == null or QuestManager.get_tracked_quest() != quest:
		return false
	if QuestManager.is_objective_done(quest.id, objective_id):
		return false
	var objective := quest.get_objective(objective_id)
	return objective != null and objective in QuestManager.get_shown_objectives(quest)
