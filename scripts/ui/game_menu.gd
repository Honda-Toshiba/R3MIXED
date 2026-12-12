extends CanvasLayer

@onready var card: PanelContainer = %Card
@onready var settings = $Settings
var page: Control
var _from_title := false
var _previous_mouse := Input.MOUSE_MODE_CAPTURED
var _previous_focus: WeakRef

func _ready() -> void:
	hide()
	RunStats.results_ready.connect(_show_results)
	get_tree().scene_changed.connect(_close)
	get_viewport().size_changed.connect(_center_card)
	card.resized.connect(_center_card)
	%Resume.pressed.connect(_close)
	%Audio.pressed.connect(_show_page.bind(%AudioPage, "Audio", %Master))
	%Video.pressed.connect(_show_page.bind(%VideoPage, "Video", %DisplayMode))
	%Exit.pressed.connect(_show_page.bind(%ExitPage, "Exit game?", %CancelExit))
	%CancelExit.pressed.connect(_pause_page.bind(%Exit))
	%ConfirmExit.pressed.connect(_quit)
	%AudioBack.pressed.connect(_pause_page.bind(%Audio))
	%VideoBack.pressed.connect(_pause_page.bind(%Video))
	%Continue.pressed.connect(_close)
	for button: Button in card.find_children("*", "Button", true, false):
		button.mouse_entered.connect(button.grab_focus)

func open_title_settings() -> void:
	if visible or SceneTransition.is_busy():
		return
	_from_title = true
	_open()
	_pause_page(%Audio)

func _input(event: InputEvent) -> void:
	if not visible:
		if event.is_action_pressed(&"ui_cancel") and _can_pause():
			get_viewport().set_input_as_handled()
			_open()
			_pause_page(%Resume)
		return
	# The debug menu also runs while paused. Keep a single owner of the mouse.
	if event is InputEventKey and event.keycode == KEY_F3:
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if page == %AudioPage:
			_pause_page(%Audio)
		elif page == %VideoPage:
			_pause_page(%Video)
		elif page == %ExitPage:
			_pause_page(%Exit)
		else:
			_close()

func _can_pause() -> bool:
	if get_tree().paused or SceneTransition.is_busy():
		return false
	var player := get_tree().get_first_node_in_group(&"player") as PlayerMovement
	return player != null and player.can_process() and not player.controls_locked

func _open() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	_previous_focus = weakref(focus) if focus else null
	_previous_mouse = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show()

func _pause_page(focus: Control) -> void:
	settings.save_changes()
	%Resume.text = "Back" if _from_title else "Resume"
	%Exit.visible = not _from_title
	_show_page(%PausePage, "Settings" if _from_title else "Paused", focus)

func _show_page(next: Control, title: String, focus: Control) -> void:
	for child: Control in %Pages.get_children():
		child.visible = child == next
	page = next
	%Title.text = title
	card.reset_size()
	_center_card()
	focus.grab_focus()

func _center_card() -> void:
	var screen := get_viewport().get_visible_rect().size
	var factor := minf(minf(screen.x / 1280.0, screen.y / 760.0), 1.25)
	card.scale = Vector2.ONE * factor
	card.position = (-card.size * factor * 0.5).round()

func _show_results(level_name: String, run: Dictionary, previous_records: Dictionary, replay: bool) -> void:
	%LevelName.text = level_name + ("  ·  REPLAY" if replay else "")
	%TimeValue.text = RunStats.time_text(run.ms, replay)
	%KillsValue.text = str(run.kills)
	%DealtValue.text = str(run.dealt)
	%TakenValue.text = str(run.taken)
	%DeathsValue.text = str(run.deaths)
	%RunComparison.fill(previous_records if replay else {})
	_open()
	_show_page(%ResultsPage, "Level complete", %Continue)

func _close() -> void:
	if not visible:
		return
	settings.save_changes()
	hide()
	page = null
	_from_title = false
	get_tree().paused = false
	Input.mouse_mode = _previous_mouse
	if _previous_focus:
		var focus := _previous_focus.get_ref() as Control
		if focus and focus.is_visible_in_tree():
			focus.grab_focus()
	_previous_focus = null

func _quit() -> void:
	settings.save_changes()
	get_tree().quit()
