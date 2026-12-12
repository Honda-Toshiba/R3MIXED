extends Node

const FILE := "user://menu_settings.cfg"
const AUDIO_BUSES := {&"Master": [&"Master"], &"Music": [&"Music"], &"Effects": [&"SFX", &"Gameplay"]}
var config := ConfigFile.new()
var _dirty := false
var _windowed_mode := Window.MODE_WINDOWED
var _want_fullscreen := false

func _ready() -> void:
	var error := config.load(FILE)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		push_warning("Could not read menu settings: %s" % error_string(error))
	for key: StringName in AUDIO_BUSES:
		var slider := get_node("%" + String(key)) as HSlider
		var volume := clampi(int(config.get_value("audio", key, 100)), 0, 100)
		slider.set_value_no_signal(volume)
		_volume_changed(volume, key, false)
		slider.value_changed.connect(_volume_changed.bind(key, true))
	var window := get_window()
	_want_fullscreen = _fullscreen()
	if not _want_fullscreen:
		_windowed_mode = window.mode
	if config.has_section_key("video", "fullscreen"):
		_set_fullscreen(bool(config.get_value("video", "fullscreen")))
	if config.has_section_key("video", "vsync"):
		_set_vsync(bool(config.get_value("video", "vsync")))
	var scale_percent := clampi(int(config.get_value("video", "scale", roundi(window.scaling_3d_scale * 100))), 50, 100)
	%RenderScale.set_value_no_signal(scale_percent)
	_scale_changed(scale_percent, false)
	%RenderScale.value_changed.connect(_scale_changed.bind(true))
	%DisplayMode.pressed.connect(_toggle_display)
	%VSync.pressed.connect(_toggle_vsync)
	_refresh_video()

func _volume_changed(value: float, key: StringName, remember: bool) -> void:
	get_node("%" + String(key) + "Value").text = "%d%%" % roundi(value)
	var db := linear_to_db(value / 100.0) if value > 0.0 else -80.0
	for bus: StringName in AUDIO_BUSES[key]:
		var index := AudioServer.get_bus_index(bus)
		if index >= 0:
			AudioServer.set_bus_volume_db(index, db)
	if remember:
		_remember("audio", key, roundi(value))

func _scale_changed(value: float, remember: bool) -> void:
	get_window().scaling_3d_scale = value / 100.0
	%RenderScaleValue.text = "%d%%" % roundi(value)
	if remember:
		_remember("video", "scale", roundi(value))

func _fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]

func _toggle_display() -> void:
	_set_fullscreen(not _want_fullscreen)
	_remember("video", "fullscreen", _want_fullscreen)
	_refresh_video()

func _set_fullscreen(enabled: bool) -> void:
	_want_fullscreen = enabled # Window managers can acknowledge this asynchronously.
	if DisplayServer.get_name() == "headless":
		return
	if enabled and not _fullscreen():
		_windowed_mode = get_window().mode
	get_window().mode = Window.MODE_FULLSCREEN if enabled else _windowed_mode

func _toggle_vsync() -> void:
	var enabled := DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED
	_set_vsync(enabled)
	_remember("video", "vsync", DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED)
	_refresh_video()

func _set_vsync(enabled: bool) -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if enabled else DisplayServer.VSYNC_DISABLED)

func _refresh_video() -> void:
	%DisplayMode.text = "Fullscreen  ·  " + ("On" if _want_fullscreen else "Off")
	%VSync.text = "VSync  ·  " + ("Off" if DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED else "On")

func _remember(section: String, key: String, value: Variant) -> void:
	config.set_value(section, key, value)
	_dirty = true

func save_changes() -> void:
	if _dirty:
		var error := config.save(FILE)
		if error == OK:
			_dirty = false
		else:
			push_warning("Could not save menu settings: %s" % error_string(error))

func _exit_tree() -> void:
	save_changes()
