class_name DialogueBalloon
extends CanvasLayer
## Dialogue box for Dialogue Manager, styled after the one in Ebebebebe 3: a
## tilted white text box slides in from the right, a black name plate from the
## left, and the speaker's portrait pops up from behind the plate.
##
## Lines that have responses are asked in a separate choice box (e.g. the
## accept-quest prompt) with one button per response.
##
## Layout and timing come from the old Unity canvas: a 1920x1080 reference
## scaled to the screen width. Every art layer is a full 1920x1080 image drawn
## into a 740.7842 x 407.2764 rect at scale 2.2315, like the old RawImages.
##
## Left click, "interact" or "ui_accept" first finishes the typing, then goes to
## the next line. All other input is swallowed while the balloon is open.

## Emitted just before the balloon frees itself at the end of the conversation.
signal finished

signal _advanced
signal _chosen(response: DialogueResponse)

## Portrait per speaker name, as written before the colon in the .dialogue file
## (String -> Texture2D, a 1920x1080 layer like the old icons). Speakers without
## one get no portrait, as in the old game.
@export var speaker_portraits: Dictionary = {}
## Typing speed in characters per second.
@export var characters_per_second: float = 30.0
## Input actions that advance the dialogue. Left mouse always does too.
@export var advance_actions: Array[StringName] = [&"interact", &"ui_accept"]
## Dialogue font size in box units (x2.2315 on a 1080p screen). Long lines
## shrink toward min_font_size until they fit inside max_text_height (about
## three rows at full size; a fourth row spills out of the box).
@export var font_size: int = 21
@export var min_font_size: int = 15
@export var max_text_height: float = 70.0
## Seconds the choice buttons ignore input after they appear, so mashing
## through the dialogue can't pick an answer by accident.
@export var choice_input_delay: float = 0.35

@export_group("Shouting")
## Speakers (as written before the colon in the .dialogue file) who shout every
## line: their text shakes the whole time it's on screen, and the dialogue box
## jolts when each of their lines starts.
@export var shouting_speakers: PackedStringArray = ["The ZalaNPC"]
## How often shouted letters jump to a new spot (RichTextLabel [shake] rate).
@export var shout_shake_rate: float = 25.0
## How far shouted letters shake at full font size ([shake] level; 10 = 1 box
## unit). Long lines that shrink shake less, so they stay readable.
@export var shout_shake_level: int = 8
## How far the box jolts when a shouted line starts, in 1920x1080 reference pixels. 0 turns it off.
@export var shout_jolt_strength: float = 10.0
## How long the jolt takes to settle, in seconds.
@export var shout_jolt_time: float = 0.3

@export_group("Whispering")
## Speakers who whisper every line (like Goose mumbling in his sleep): their
## text is smaller and softer.
@export var whispering_speakers: PackedStringArray = ["Goose"]
## Font size for whispered lines, in box units (normal lines start at font_size).
@export var whisper_font_size: int = 12
## Text colour for whispered lines.
@export var whisper_color: Color = Color(0.3, 0.3, 0.3)
@export_group("")

const REF_SIZE := Vector2(1920, 1080)
const LAYER_SIZE := Vector2(740.7842, 407.2764)
const LAYER_SCALE := 2.2315
const ANIM_TIME := 0.3333
const NAME_Y := -15.0
const CHOICE_TIME := 0.1667
const CHOICE_SLIDE := 850.0

# Keyframes from the old dialogue_enter / dialogue_exit clips: [time, value]
# pairs in Unity canvas units (anchored to the screen centre, y up). Unity's
# flat tangents make every segment a smoothstep.
const ENTER := {
	"box_x": [[0.0, 358.2], [0.1667, -21.0]],
	"box_y": [[0.0, -0.2], [0.1667, -23.9]],
	"name_x": [[0.0, -322.5], [0.1667, -45.6]],
}
const ENTER_ICON := {
	"on": [0.1667, 99.0],
	"x": [[0.1667, -370.0], [0.25, -385.6], [0.3333, -45.6]],
	"y": [[0.1667, -356.2], [0.25, -29.447], [0.3333, -36.4]],
	"w": [[0.25, 252.5453], [0.3333, 740.7842]],
	"h": [[0.0, 407.2764], [0.1667, 34.7047], [0.25, 378.38]],
}
const EXIT := {
	"box_x": [[0.25, -21.0], [0.3333, 358.2]],
	"box_y": [[0.25, -23.9], [0.3333, -0.2]],
	"name_x": [[0.25, -45.6], [0.3333, -322.5]],
}
const EXIT_ICON := {
	"on": [-1.0, 0.25],
	"x": [[0.0, -45.6], [0.1667, -385.6], [0.25, -370.0]],
	"y": [[0.0, -36.4], [0.1667, -29.447], [0.25, -356.2]],
	"w": [[0.0, 740.7842], [0.1667, 252.5453]],
	"h": [[0.1667, 378.38], [0.25, 34.7047]],
}

var dialogue_resource: DialogueResource
var temporary_game_states: Array = []

var _box_open := false
var _waiting_for_advance := false
var _choice_open := false
var _choices_ready := false
var _portrait: Texture2D
var _box_tween: Tween
var _icon_tween: Tween
var _blink_time := 0.0
var _prompt_box_home: Vector2
var _choices_home: Vector2
var _jolt_tween: Tween
var _text_color: Color

@onready var stage: Control = %Stage
@onready var box: Control = %Box
@onready var dialogue_label: DialogueLabel = %DialogueLabel
@onready var click: TextureRect = %Click
@onready var icon: TextureRect = %Icon
@onready var namebox: Control = %Namebox
@onready var name_label: Label = %NameLabel
@onready var choice_root: Control = %Choice
@onready var prompt_box: Control = %PromptBox
@onready var prompt_label: Label = %PromptLabel
@onready var choices: HBoxContainer = %Choices
@onready var choice_template: Button = %ChoiceTemplate


func _ready() -> void:
	box.hide()
	namebox.hide()
	icon.hide()
	click.hide()
	choice_root.hide()
	choice_template.hide()
	_text_color = dialogue_label.get_theme_color(&"default_color")
	_prompt_box_home = prompt_box.position
	_choices_home = choices.position
	dialogue_label.seconds_per_step = 1.0 / characters_per_second
	dialogue_label.pause_at_characters = ""  # The old game typed at a steady pace.
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()


func _process(delta: float) -> void:
	# The old "click" mouse blinks once a second while waiting for input.
	if _waiting_for_advance:
		_blink_time = fmod(_blink_time + delta, 1.0)
		click.visible = _blink_time < 0.5
	else:
		_blink_time = 0.0
		click.visible = false


func _unhandled_input(event: InputEvent) -> void:
	# The balloon owns all unhandled input while it's open (no attacking,
	# looking around or opening other menus mid-conversation).
	get_viewport().set_input_as_handled()
	if not _is_advance_event(event):
		return
	if _choice_open:
		# Mouse and ui_accept reach the buttons directly; this covers the other keys.
		var focused := get_viewport().gui_get_focus_owner()
		if event is InputEventKey and focused is Button and focused.get_parent() == choices:
			(focused as Button).pressed.emit()
	elif dialogue_label.is_typing:
		dialogue_label.skip_typing()
	elif _waiting_for_advance:
		_advanced.emit()


## Called by Dialogue Manager to run the conversation.
func start(with_dialogue_resource: DialogueResource = null, cue: String = "", extra_game_states: Array = []) -> void:
	if is_instance_valid(with_dialogue_resource):
		dialogue_resource = with_dialogue_resource
	temporary_game_states = [self] + extra_game_states
	var line: DialogueLine = await dialogue_resource.get_next_dialogue_line(cue, temporary_game_states)
	while line != null:
		var next_id: String
		if line.responses.size() > 0:
			if _box_open:
				await _close_box()
			next_id = await _ask(line)
		else:
			await _say(line)
			next_id = line.next_id
		line = await dialogue_resource.get_next_dialogue_line(next_id, temporary_game_states)
	if _box_open:
		await _close_box()
	finished.emit()
	queue_free()


#region Dialogue box

func _say(line: DialogueLine) -> void:
	if not _box_open:
		_box_open = true
		_set_speaker(line.character, false)
		box.show()
		namebox.show()
		_box_tween = _play(_pose_box, ENTER)
		if _portrait != null:
			_icon_tween = _play(_pose_icon, ENTER_ICON)
	else:
		_set_speaker(line.character, true)

	var whispering := line.character in whispering_speakers
	dialogue_label.add_theme_color_override(&"default_color", whisper_color if whispering else _text_color)
	dialogue_label.dialogue_line = line
	var size := _fit_text(whisper_font_size if whispering else font_size)
	if line.character in shouting_speakers:
		# type_out() re-reads line.text, so wrap it there.
		var level := roundi(shout_shake_level * float(size) / font_size)
		line.text = "[shake rate=%.1f level=%d]%s[/shake]" % [shout_shake_rate, level, line.text]
		_jolt()
	dialogue_label.type_out()
	if dialogue_label.is_typing:
		await dialogue_label.finished_typing
	_waiting_for_advance = true
	await _advanced
	_waiting_for_advance = false


func _set_speaker(character: String, animate: bool) -> void:
	# Fit inside the narrowest part of the angled nameplate.
	var font := name_label.get_theme_font(&"font")
	var name_size := 21
	while name_size > 1 and font.get_string_size(character, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x > name_label.size.x - 4.0:
		name_size -= 1
	name_label.add_theme_font_size_override(&"font_size", name_size)
	name_label.text = character
	name_label.visible = not character.is_empty()
	var texture: Texture2D = speaker_portraits.get(character)
	if texture == _portrait:
		return
	var had_portrait := _portrait != null
	_portrait = texture
	if not animate:
		icon.texture = texture
		return
	if _icon_tween:
		_icon_tween.kill()
	if texture != null:
		# Pop the new portrait up from behind the name plate.
		icon.texture = texture
		_icon_tween = _play(_pose_icon, ENTER_ICON, 0.1667)
	elif had_portrait:
		# Squash the old portrait away, then forget it.
		_icon_tween = _play(_pose_icon, EXIT_ICON, 0.0, 0.25)
		_icon_tween.finished.connect(func() -> void:
			if _portrait == null:
				icon.texture = null
		)


func _close_box() -> void:
	_box_open = false
	_waiting_for_advance = false
	if _box_tween:
		_box_tween.kill()
	if _icon_tween:
		_icon_tween.kill()
	if _portrait != null:
		_icon_tween = _play(_pose_icon, EXIT_ICON)
	_box_tween = _play(_pose_box, EXIT)
	await _box_tween.finished
	box.hide()
	namebox.hide()
	icon.hide()
	icon.texture = null
	_portrait = null


## Shakes the whole balloon (box, name plate and portrait) for a moment, easing
## back to rest. Uses the CanvasLayer offset so it never fights the slide-in.
func _jolt() -> void:
	if shout_jolt_strength <= 0.0 or shout_jolt_time <= 0.0:
		return
	if _jolt_tween:
		_jolt_tween.kill()
	_jolt_tween = create_tween()
	_jolt_tween.tween_method(_jolt_step, 1.0, 0.0, shout_jolt_time)


func _jolt_step(strength: float) -> void:
	var direction := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	offset = direction * shout_jolt_strength * strength * stage.scale.x


## Starts at start_size and shrinks long lines so they stay inside the white
## box (never below min_font_size). Returns the font size used.
func _fit_text(start_size: int = font_size) -> int:
	var size := start_size
	dialogue_label.add_theme_font_size_override(&"normal_font_size", size)
	while size > min_font_size and dialogue_label.get_content_height() > max_text_height:
		size -= 1
		dialogue_label.add_theme_font_size_override(&"normal_font_size", size)
	return size

#endregion


#region Choice box

func _ask(line: DialogueLine) -> String:
	_choice_open = true
	_choices_ready = false
	prompt_label.text = line.text
	for child in choices.get_children():
		choices.remove_child(child)
		child.queue_free()
	var first: Button = null
	for response: DialogueResponse in line.responses:
		var button := choice_template.duplicate() as Button
		button.unique_name_in_owner = false
		button.name = "Choice%d" % choices.get_child_count()
		button.text = response.text
		button.disabled = not response.is_allowed
		button.show()
		button.pressed.connect(_on_choice_pressed.bind(response))
		button.mouse_entered.connect(button.grab_focus)
		button.focus_entered.connect(_on_choice_focus_changed.bind(button, true))
		button.focus_exited.connect(_on_choice_focus_changed.bind(button, false))
		choices.add_child(button)
		if first == null and response.is_allowed:
			first = button

	var mouse_mode_before := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pose_choice(0.0)
	choice_root.show()
	if first != null:
		first.grab_focus.call_deferred()
	await _play_choice(true).finished
	await get_tree().create_timer(choice_input_delay).timeout
	_choices_ready = true

	var response: DialogueResponse = await _chosen
	_choices_ready = false
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and choice_root.is_ancestor_of(focused):
		focused.release_focus()
	await _play_choice(false).finished
	choice_root.hide()
	_choice_open = false
	Input.mouse_mode = mouse_mode_before
	return response.next_id


func _on_choice_pressed(response: DialogueResponse) -> void:
	if _choices_ready:
		_chosen.emit(response)


func _on_choice_focus_changed(button: Button, focused: bool) -> void:
	button.pivot_offset = button.size * 0.5
	create_tween().tween_property(button, "scale", Vector2.ONE * (1.1 if focused else 1.0), 0.08)


func _play_choice(entering: bool) -> Tween:
	var tween := create_tween()
	tween.tween_method(_pose_choice, 0.0 if entering else 1.0, 1.0 if entering else 0.0, CHOICE_TIME)
	return tween


## 0 = slid off (box to the right, buttons to the left), 1 = in place.
func _pose_choice(shown: float) -> void:
	var away := 1.0 - _smoothstep01(shown)
	prompt_box.position = _prompt_box_home + Vector2(CHOICE_SLIDE * away, 0.0)
	choices.position = _choices_home - Vector2(CHOICE_SLIDE * away, 0.0)

#endregion


#region Layout and keyframes

func _fit_to_screen() -> void:
	# Like the old CanvasScaler: scale with the screen width, centred vertically.
	var screen := get_viewport().get_visible_rect().size
	var s := screen.x / REF_SIZE.x
	stage.scale = Vector2(s, s)
	stage.position = Vector2(0.0, (screen.y - REF_SIZE.y * s) * 0.5)


func _is_advance_event(event: InputEvent) -> bool:
	if event.is_echo():
		return false
	if event is InputEventMouseButton:
		return event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	for action in advance_actions:
		if event.is_action_pressed(action):
			return true
	return false


func _play(pose: Callable, tracks: Dictionary, from_time: float = 0.0, to_time: float = ANIM_TIME) -> Tween:
	pose.call(from_time, tracks)
	var tween := create_tween()
	tween.tween_method(pose.bind(tracks), from_time, to_time, to_time - from_time)
	return tween


func _pose_box(time: float, tracks: Dictionary) -> void:
	_place(box, Vector2(_sample(tracks["box_x"], time), _sample(tracks["box_y"], time)), LAYER_SIZE)
	_place(namebox, Vector2(_sample(tracks["name_x"], time), NAME_Y), LAYER_SIZE)


func _pose_icon(time: float, tracks: Dictionary) -> void:
	var on: Array = tracks["on"]
	icon.visible = icon.texture != null and time >= on[0] and time < on[1]
	var size := Vector2(_sample(tracks["w"], time), _sample(tracks["h"], time))
	_place(icon, Vector2(_sample(tracks["x"], time), _sample(tracks["y"], time)), size)


## Places a layer like a centred Unity RectTransform: anchored position from the
## screen centre (y up), size in layer units, scaled by LAYER_SCALE about its centre.
func _place(control: Control, anchored: Vector2, size: Vector2) -> void:
	control.size = size
	control.pivot_offset = size * 0.5
	control.scale = Vector2(LAYER_SCALE, LAYER_SCALE)
	control.position = REF_SIZE * 0.5 + Vector2(anchored.x, -anchored.y) - size * 0.5


static func _sample(track: Array, time: float) -> float:
	if time <= track[0][0]:
		return track[0][1]
	for i in range(1, track.size()):
		var key: Array = track[i]
		if time <= key[0]:
			var prev: Array = track[i - 1]
			return lerpf(prev[1], key[1], _smoothstep01((time - prev[0]) / (key[0] - prev[0])))
	return track[-1][1]


static func _smoothstep01(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)

#endregion
