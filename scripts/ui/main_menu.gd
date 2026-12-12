extends Control

const TUTORIAL := "res://scenes/game-scenes/Tutorial.tscn"
# Frame the painted title and buttons with room for both hover strokes.
const ARTWORK_FRAME := Rect2(-16.0, -73.0, 1136.0, 856.0)

@onready var _artwork: Control = $Artwork
@onready var _play: TextureButton = $Artwork/Play
@onready var _quit: TextureButton = $Artwork/Quit
@onready var _settings: TextureButton = $Artwork/SettingsArtwork/Settings

var _next_scratch_ms := 0
var _brush_tweens: Dictionary[TextureRect, Tween] = {}


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	resized.connect(_fit_artwork)
	_fit_artwork()
	_connect_brush(_play, $Artwork/PlayPaint)
	_connect_brush(_quit, $Artwork/QuitPaint)
	_connect_brush(_settings, $Artwork/SettingsArtwork/SettingsPaint)
	_settings.mouse_entered.connect(_set_settings_ink.bind(true))
	_settings.mouse_exited.connect(func(): _set_settings_ink(_settings.has_focus()))
	_settings.focus_entered.connect(_set_settings_ink.bind(true))
	_settings.focus_exited.connect(func(): _set_settings_ink(_settings.is_hovered()))
	_settings.pressed.connect(GameMenu.open_title_settings)
	_play.pressed.connect(_play_level)
	_quit.pressed.connect(_quit_game)


func _fit_artwork() -> void:
	var fit := minf(size.x / ARTWORK_FRAME.size.x, size.y / ARTWORK_FRAME.size.y)
	_artwork.scale = Vector2.ONE * fit
	_artwork.position = size * 0.5 - ARTWORK_FRAME.get_center() * fit


func _set_settings_ink(bold: bool) -> void:
	var ink := _settings.material as ShaderMaterial
	ink.set_shader_parameter(&"stroke_width", 6.0 if bold else 0.0)


func _connect_brush(button: TextureButton, brush: TextureRect) -> void:
	button.mouse_entered.connect(_play_scratch)
	button.mouse_entered.connect(_animate_brush.bind(brush, true))
	button.mouse_exited.connect(_animate_brush.bind(brush, false))


func _animate_brush(brush: TextureRect, hovered: bool) -> void:
	var previous: Tween = _brush_tweens.get(brush)
	if previous:
		previous.kill()

	brush.show()
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_brush_tweens[brush] = tween
	var progress := 1.0 if hovered else 0.0
	var duration := 0.34 if hovered else 0.18
	tween.tween_property(brush.material, "shader_parameter/progress", progress, duration)
	if not hovered:
		tween.tween_callback(brush.hide)


func _play_scratch() -> void:
	var now := Time.get_ticks_msec()
	if now >= _next_scratch_ms and not SceneTransition.is_busy():
		_next_scratch_ms = now + 90
		$HoverScratch.play()


func _play_level() -> void:
	SceneTransition.change_scene(TUTORIAL)


func _quit_game() -> void:
	if not SceneTransition.is_busy():
		get_tree().quit()
