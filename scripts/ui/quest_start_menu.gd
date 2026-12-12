class_name QuestStartMenu
extends CanvasLayer
## Quest briefing shown at a quest's starting point (e.g. The ZalaNPC's manhole): title,
## who gave it, difficulty, description and objectives, with START and BACK.
## START loads the quest's level (QuestData.level_scene) through SceneTransition;
## BACK, Esc or right click closes it. Frees itself when closed, so the opener
## can listen for tree_exited (PlayerInteract does).

signal start_pressed(quest: QuestData)

@export var quest: QuestData
## Ignore input for a moment after opening so the key that opened it can't press START.
@export var input_delay: float = 0.25
@export var objective_font: Font = preload("res://assets/fonts/font_takeover.ttf")
@export var objective_font_size: int = 26

@onready var _dim: ColorRect = %Dim
@onready var _stage: Control = %Stage
@onready var _card: Control = %Card
@onready var _panel: PanelContainer = %Panel
@onready var _title: Label = %Title
@onready var _giver: Label = %Giver
@onready var _difficulty: Label = %Difficulty
@onready var _description: Label = %Description
@onready var _objectives: VBoxContainer = %Objectives
@onready var _buttons: Control = %Buttons
@onready var _start_button: Button = %StartButton
@onready var _back_button: Button = %BackButton

var replay := false
var _ready_for_input := false
var _closing := false
var _mouse_mode_before: Input.MouseMode


func _ready() -> void:
	_dim.modulate.a = 0.0
	_card.modulate.a = 0.0
	_fill()
	_mouse_mode_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for button: Button in [_start_button, _back_button]:
		button.mouse_entered.connect(button.grab_focus)
		button.focus_entered.connect(_on_button_focus.bind(button, true))
		button.focus_exited.connect(_on_button_focus.bind(button, false))
	_start_button.pressed.connect(_on_start)
	_back_button.pressed.connect(close)
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()
	# Wait for the containers to size themselves, then place and open.
	await get_tree().process_frame
	await get_tree().process_frame
	_layout()
	_start_button.grab_focus()
	await _animate(true)
	await get_tree().create_timer(input_delay).timeout
	_ready_for_input = true


func _unhandled_input(event: InputEvent) -> void:
	# The menu owns all input while open (no attacking or looking around).
	get_viewport().set_input_as_handled()
	if not _ready_for_input or _closing:
		return
	if event.is_action_pressed(&"ui_cancel") or (event is InputEventMouseButton \
			and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		close()
	elif event.is_action_pressed(&"interact") and not event.is_echo():
		var focused := get_viewport().gui_get_focus_owner()
		if focused == _back_button:
			close()
		else:
			_on_start()


func close() -> void:
	if _closing or not _ready_for_input:
		return
	_closing = true
	_set_buttons_enabled(false)
	Input.mouse_mode = _mouse_mode_before
	await _animate(false)
	queue_free()


func _on_start() -> void:
	if _closing or not _ready_for_input:
		return
	_closing = true
	_set_buttons_enabled(false)
	start_pressed.emit(quest)
	if quest == null or quest.level_scene.is_empty():
		Input.mouse_mode = _mouse_mode_before
		await _animate(false)
		queue_free()
		return
	# Stay on screen under the fade; the level change frees the menu.
	var started: bool
	if replay:
		started = await RunStats.start_replay(quest.level_scene)
	else:
		started = await SceneTransition.change_scene(quest.level_scene)
	if not started and is_inside_tree():
		_closing = false
		_set_buttons_enabled(true)
		_start_button.grab_focus()


func _fill() -> void:
	if quest == null:
		return
	_title.text = quest.title.to_upper() if replay else QuestManager.display_title(quest).to_upper()
	if replay:
		_start_button.text = "REPLAY"
		%RunComparison.fill(RunStats.records_for(quest.level_scene))
		%RunRule.visible = %RunComparison.visible
	_giver.text = quest.giver if not quest.giver.is_empty() else "-"
	_difficulty.text = quest.get_difficulty_name()
	_difficulty.add_theme_color_override(&"font_color", quest.get_difficulty_color())
	_description.text = quest.description
	# Wrapping text needs a fixed width (see QuestObjectiveRow.setup).
	var style := _panel.get_theme_stylebox(&"panel")
	var text_width := _panel.custom_minimum_size.x - style.get_margin(SIDE_LEFT) - style.get_margin(SIDE_RIGHT)
	_description.custom_minimum_size.x = text_width
	for objective in QuestManager.get_shown_objectives(quest, replay):
		var row := QuestObjectiveRow.new()
		row.preview_from_start = replay
		_objectives.add_child(row)
		row.setup(quest, objective, objective_font, objective_font_size, text_width)


func _layout() -> void:
	_panel.reset_size()
	_card.size = _panel.size
	_card.pivot_offset = _card.size * 0.5
	_card.position = (Vector2(1920, 1080) - _card.size) * 0.5 + Vector2(0, -10)
	_buttons.reset_size()
	_buttons.position = Vector2(_card.size.x - _buttons.size.x - 40.0, _card.size.y - _buttons.size.y * 0.45)


func _fit_to_screen() -> void:
	# The layout is drawn for 1920x1080; scale it to fit and centre it.
	var screen := get_viewport().get_visible_rect().size
	var s := minf(screen.x / 1920.0, screen.y / 1080.0)
	_stage.scale = Vector2.ONE * s
	_stage.position = (screen - Vector2(1920, 1080) * s) * 0.5


func _animate(opening: bool) -> void:
	var tween := create_tween().set_parallel()
	if opening:
		_dim.modulate.a = 0.0
		_card.modulate.a = 0.0
		_card.scale = Vector2.ONE * 0.85
		_card.rotation = deg_to_rad(-3.0)
		tween.tween_property(_dim, "modulate:a", 1.0, 0.2)
		tween.tween_property(_card, "modulate:a", 1.0, 0.15)
		tween.tween_property(_card, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(_card, "rotation", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		tween.tween_property(_dim, "modulate:a", 0.0, 0.18)
		tween.tween_property(_card, "modulate:a", 0.0, 0.18)
		tween.tween_property(_card, "scale", Vector2.ONE * 0.9, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tween.finished


func _set_buttons_enabled(enabled: bool) -> void:
	for button: Button in [_start_button, _back_button]:
		button.disabled = not enabled
		button.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE


func _on_button_focus(button: Button, focused: bool) -> void:
	button.pivot_offset = button.size * 0.5
	create_tween().tween_property(button, "scale", Vector2.ONE * (1.1 if focused else 1.0), 0.12) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
