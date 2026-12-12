extends CanvasLayer
## Two-choice popup using the quest briefing's panels, font and button plates.

signal primary_pressed
signal secondary_pressed

@export var input_delay: float = 0.25
@export var primary_enabled: bool = true
@export var secondary_enabled: bool = true

@onready var _dim: ColorRect = %Dim
@onready var _stage: Control = %Stage
@onready var _card: Control = %Card
@onready var _panel: PanelContainer = %Panel
@onready var _description: Label = %Description
@onready var _buttons: Control = %Buttons
@onready var _start_button: Button = %StartButton
@onready var _back_button: Button = %BackButton

var _ready_for_input := false
var _busy := false

func _ready() -> void:
	_dim.modulate.a = 0.0
	_card.modulate.a = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_busy(true)
	var style := _panel.get_theme_stylebox(&"panel")
	_description.custom_minimum_size.x = _panel.custom_minimum_size.x - style.get_margin(SIDE_LEFT) - style.get_margin(SIDE_RIGHT)
	for button: Button in [_start_button, _back_button]:
		button.mouse_entered.connect(_focus_button.bind(button))
		button.focus_entered.connect(_on_button_focus.bind(button, true))
		button.focus_exited.connect(_on_button_focus.bind(button, false))
	_start_button.pressed.connect(_press_primary)
	_back_button.pressed.connect(_press_secondary)
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()
	await get_tree().process_frame
	await get_tree().process_frame
	_layout()
	_card.scale = Vector2.ONE * 0.85
	_card.rotation = deg_to_rad(-3.0)
	var tween := create_tween().set_parallel()
	tween.tween_property(_dim, "modulate:a", 1.0, 0.2)
	tween.tween_property(_card, "modulate:a", 1.0, 0.15)
	tween.tween_property(_card, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_card, "rotation", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished
	await get_tree().create_timer(input_delay, true).timeout
	_ready_for_input = true
	set_busy(false)
	if primary_enabled:
		_start_button.grab_focus()
	elif secondary_enabled:
		_back_button.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	# Escape cannot dismiss a death screen and resume a dead player.
	get_viewport().set_input_as_handled()
	if event.is_action_pressed(&"interact") and not event.is_echo():
		if get_viewport().gui_get_focus_owner() == _back_button:
			_press_secondary()
		else:
			_press_primary()

func _press_primary() -> void:
	if _ready_for_input and not _busy and primary_enabled:
		primary_pressed.emit()

func _press_secondary() -> void:
	if _ready_for_input and not _busy and secondary_enabled:
		secondary_pressed.emit()

func set_busy(busy: bool) -> void:
	_busy = busy
	_start_button.disabled = busy or not primary_enabled
	_back_button.disabled = busy or not secondary_enabled
	for button: Button in [_start_button, _back_button]:
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL

func show_error(message: String) -> void:
	_description.text = message
	set_busy(false)
	_layout.call_deferred()

func _layout() -> void:
	_panel.reset_size()
	_card.size = _panel.size
	_card.pivot_offset = _card.size * 0.5
	_card.position = (Vector2(1920, 1080) - _card.size) * 0.5 + Vector2(0, -10)
	_buttons.reset_size()
	_buttons.position = Vector2(_card.size.x - _buttons.size.x - 40.0, _card.size.y - _buttons.size.y * 0.45)

func _fit_to_screen() -> void:
	var screen := get_viewport().get_visible_rect().size
	var scale_factor := minf(screen.x / 1920.0, screen.y / 1080.0)
	_stage.scale = Vector2.ONE * scale_factor
	_stage.position = (screen - Vector2(1920, 1080) * scale_factor) * 0.5

func _focus_button(button: Button) -> void:
	if not button.disabled:
		button.grab_focus()

func _on_button_focus(button: Button, focused: bool) -> void:
	button.pivot_offset = button.size * 0.5
	create_tween().tween_property(button, "scale", Vector2.ONE * (1.1 if focused else 1.0), 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
