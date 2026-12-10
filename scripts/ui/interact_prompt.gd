extends CanvasLayer
## "You can talk to this" hint shown by PlayerInteract, after Ebebebebe 3: a ring
## crosshair plus a key cap under it that spins once a second. The key cap shows
## whatever key the action is bound to.

## The action whose key is shown on the key cap.
@export var action: StringName = &"interact"

@onready var anchor: Control = %Anchor
@onready var key_cap: Control = %KeyCap
@onready var key_label: Label = %KeyLabel

var _spin_time := 0.0


func _ready() -> void:
	key_label.text = _key_text()
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()


func _process(delta: float) -> void:
	if not visible:
		_spin_time = 0.0
		return
	# A flat card turning about its vertical axis (it shows mirrored from behind).
	_spin_time = fmod(_spin_time + delta, 1.0)
	key_cap.scale.x = cos(_spin_time * TAU)


func _fit_to_screen() -> void:
	# Sizes are for a 1080p screen; keep them proportional to the screen height.
	var screen := get_viewport().get_visible_rect().size
	anchor.position = screen * 0.5
	anchor.scale = Vector2.ONE * (screen.y / 1080.0)


func _key_text() -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var keycode: Key = event.keycode
			if keycode == KEY_NONE:
				keycode = DisplayServer.keyboard_get_keycode_from_physical(event.physical_keycode)
			return OS.get_keycode_string(keycode)
		if event is InputEventMouseButton:
			return "M%d" % event.button_index
	return "?"
