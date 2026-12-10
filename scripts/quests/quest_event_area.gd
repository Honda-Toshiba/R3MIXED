class_name QuestEventArea
extends Area3D
## Reports a quest event when the player walks in. For example, put one at the
## source of the noise in the sewers with event "found:sewer_noise" to finish
## Flush 'Em Out's "Find the source of the mechanical noise". Give it a
## CollisionShape3D child. It only does anything while an objective listening
## for the event is on screen.

## Event sent to QuestManager.report_event().
@export var event: StringName = &""
## Stop reporting after the first time the player enters.
@export var once: bool = true

var _fired := false


func _init() -> void:
	# Watch only the Player layer; nothing needs to detect this area.
	collision_layer = 0
	collision_mask = 1 << 1
	monitorable = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if (_fired and once) or not body.is_in_group(&"player"):
		return
	_fired = true
	QuestManager.report_event(event)
