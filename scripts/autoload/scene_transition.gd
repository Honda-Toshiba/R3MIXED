extends CanvasLayer
## Fades to black, swaps the level and fades back in (autoload "SceneTransition").
## Call SceneTransition.change_scene("res://...tscn") instead of
## get_tree().change_scene_to_file() so level changes don't pop.

## Emitted just before the old level is freed (screen already black), so things
## like PlayerState can take what they need from it.
signal scene_leaving(path: String)
## Emitted once the new level is in the tree, while the screen is still black.
signal scene_entered(path: String)

@export var fade_out_time: float = 0.35
@export var fade_in_time: float = 0.45
## The music fades out alongside the screen; if this is longer than
## fade_out_time the screen stays black until the music is silent. The next
## level's music then fades in as it appears (see LevelMusic).
@export var music_fade_out_time: float = 0.6

@onready var _black: ColorRect = %Black
@onready var _loading: Label = %Loading

var _busy := false


func _ready() -> void:
	_black.modulate.a = 0.0
	_loading.hide()
	hide()


func is_busy() -> bool:
	return _busy


## Awaitable. Returns whether the new level loaded, after fading back in.
func change_scene(path: String) -> bool:
	if _busy:
		return false
	if not ResourceLoader.exists(path):
		push_error("SceneTransition: no scene at '%s'." % path)
		return false
	var was_paused := get_tree().paused
	_busy = true
	# Freeze both levels during the fades, including normal travel into a level.
	get_tree().paused = true
	show()
	_black.mouse_filter = Control.MOUSE_FILTER_STOP
	Music.fade_out(music_fade_out_time)
	await _fade(1.0, fade_out_time)
	if music_fade_out_time > fade_out_time:
		await get_tree().create_timer(music_fade_out_time - fade_out_time, true).timeout
	_loading.show()
	# Let the black frame reach the screen before the load hitch.
	await get_tree().process_frame
	scene_leaving.emit(path)
	var error := get_tree().change_scene_to_file(path)
	if error == OK:
		await get_tree().scene_changed
		scene_entered.emit(path)
	else:
		push_error("SceneTransition: couldn't load '%s' (error %d)." % [path, error])
	_loading.hide()
	await _fade(0.0, fade_in_time)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()
	_busy = false
	get_tree().paused = false if error == OK else was_paused
	return error == OK


func _fade(alpha: float, time: float) -> Signal:
	var tween := create_tween()
	tween.tween_property(_black, "modulate:a", alpha, time)
	return tween.finished
