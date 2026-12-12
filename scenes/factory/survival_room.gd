extends Area3D

const QUEST := &"golden_oose"
const ShutterGate = preload("res://scenes/prefabs/sewer_finale/sluice_gate.gd")

@export var objective_id: StringName
@export var exit_objective: StringName
@onready var _gate: ShutterGate = $Gate
@onready var _bounds := ($Bounds.shape as BoxShape3D).size * 0.5

var _body: Node3D
var _player: Player
var _elapsed := 0.0
var _active := false

func _ready() -> void:
	body_entered.connect(_on_entered)
	body_exited.connect(_on_exited)
	QuestManager.stage_revealed.connect(_refresh)
	QuestManager.objective_completed.connect(_on_completed)
	_gate.set_open(exit_is_open(), true)
	_refresh(QuestManager.get_quest(QUEST))

func _refresh(quest: QuestData) -> void:
	if quest.id != QUEST:
		return
	var objective := quest.get_objective(objective_id)
	_active = QuestManager.is_active(QUEST) and QuestManager.get_current_stage(quest) == objective.stage
	set_physics_process(_active and is_instance_valid(_player))

func _on_entered(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		_body = body
		_player = body.get_node("player_manager") as Player
		set_physics_process(_active)

func _on_exited(body: Node3D) -> void:
	if body == _body:
		_body = null
		_player = null
		set_physics_process(false)

func _physics_process(delta: float) -> void:
	if _player.health <= 0 or not _player.can_process() or SceneTransition.is_busy():
		return
	# A capsule can overlap both rooms while the player stands in a doorway.
	var offset := to_local(_body.global_position).abs()
	if offset.x > _bounds.x or offset.y > _bounds.y or offset.z > _bounds.z:
		return
	_elapsed += delta
	if _elapsed >= 1.0:
		var seconds := floori(_elapsed)
		_elapsed -= seconds
		QuestManager.advance(QUEST, objective_id, seconds)

func exit_is_open() -> bool:
	return QuestManager.is_objective_done(QUEST, exit_objective if exit_objective else objective_id)

func _on_completed(quest: QuestData, objective: QuestObjective) -> void:
	if quest.id != QUEST:
		return
	if objective.id == objective_id:
		set_physics_process(false)
	if objective.id == (exit_objective if exit_objective else objective_id):
		_gate.set_open(true)
