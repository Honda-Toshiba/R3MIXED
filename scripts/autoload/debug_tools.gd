extends Node
## Debug-only shortcuts (autoload "DebugTools"). Does nothing in release exports.
##
## "debug_mute_sfx" (M): mutes/unmutes the Gameplay bus, i.e. the player and
## enemy sound effects. Music, the radio and other world sounds keep playing.
## Works while the game is paused too (e.g. with the remix window open).

const SFX_BUS := &"Gameplay"
const FONT := preload("res://assets/fonts/font_denk_one.ttf")

var _toast: Label
var _toast_tween: Tween


func _ready() -> void:
	if not OS.is_debug_build():
		set_process_input(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 128
	add_child(layer)
	_toast = Label.new()
	_toast.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toast.offset_top = 24.0
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_font_override("font", FONT)
	_toast.add_theme_font_size_override("font_size", 22)
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.hide()
	layer.add_child(_toast)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_mute_sfx") and not event.is_echo():
		toggle_sfx_mute()


## Flips the Gameplay bus mute and returns the new state (true = muted).
func toggle_sfx_mute() -> bool:
	var bus := AudioServer.get_bus_index(SFX_BUS)
	if bus < 0:
		push_warning("DebugTools: no '%s' audio bus to mute." % SFX_BUS)
		return false
	var muted := not AudioServer.is_bus_mute(bus)
	AudioServer.set_bus_mute(bus, muted)
	_show_toast("[debug] Sound effects muted (M)" if muted else "[debug] Sound effects on (M)")
	return muted


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	_toast.show()
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.2)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)
	_toast_tween.tween_callback(_toast.hide)
