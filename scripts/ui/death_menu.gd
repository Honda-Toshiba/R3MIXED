extends "res://scripts/ui/choice_popup.gd"

func _ready() -> void:
	primary_enabled = PlayerState.can_restart_level()
	super._ready()
	primary_pressed.connect(_restart)

func _restart() -> void:
	set_busy(true)
	if not await PlayerState.restart_current_level():
		show_error("The level could not be restarted. Please try again.")
