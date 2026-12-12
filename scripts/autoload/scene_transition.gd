extends CanvasLayer
## Fades to black, swaps the level and fades back in (autoload "SceneTransition").
## Call SceneTransition.change_scene("res://...tscn") instead of
## get_tree().change_scene_to_file() so level changes don't pop.

## Emitted just before the old level is freed (screen already black), so things
## like PlayerState can take what they need from it.
signal scene_leaving(path: String)
## The swap succeeded and the incoming scene has yet to enter the tree.
signal scene_committed(path: String)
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
var _warmed_effects: Dictionary[Script, bool] = {}


func _ready() -> void:
	get_tree().scene_changed.connect(_on_direct_scene_entry)
	_on_direct_scene_entry.call_deferred()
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
		scene_committed.emit(path)
		await get_tree().scene_changed
		scene_entered.emit(path)
		await _warm_combat_effects(_pending_combat_effects())
	else:
		push_error("SceneTransition: couldn't load '%s' (error %d)." % [path, error])
	await _finish_transition()
	get_tree().paused = false if error == OK else was_paused
	return error == OK


func _on_direct_scene_entry() -> void:
	if _busy:
		return
	var effects := _pending_combat_effects()
	if effects.is_empty():
		return
	_busy = true
	_black.modulate.a = 1.0
	_black.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading.show()
	show()
	await _warm_combat_effects(effects)
	await _finish_transition()


func _pending_combat_effects() -> Array[Node]:
	var pending: Array[Node] = []
	if DisplayServer.get_name() != "headless":
		for effects in get_tree().get_nodes_in_group(&"combat_effects_warmup"):
			if not _warmed_effects.has(effects.get_script()):
				pending.append(effects)
	return pending


func _warm_combat_effects(pending: Array[Node]) -> void:
	if pending.is_empty():
		return
	await RenderingServer.frame_post_draw
	var shown: Array[Node] = []
	for effects in pending:
		if is_instance_valid(effects) and not _warmed_effects.has(effects.get_script()) and effects.show_samples():
			shown.append(effects)
			_warmed_effects[effects.get_script()] = true
	if shown.is_empty():
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for effects in shown:
		if is_instance_valid(effects):
			effects.clear_samples()
	# Let the render queue settle. Slower systems still leave the loading screen.
	var previous_draw := Time.get_ticks_usec()
	var deadline := previous_draw + 250_000
	var settled_frames := 0
	while settled_frames < 3 and previous_draw < deadline:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		settled_frames = settled_frames + 1 if now - previous_draw <= 16_667 else 0
		previous_draw = now


func _finish_transition() -> void:
	_loading.hide()
	await _fade(0.0, fade_in_time)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()
	_busy = false


func _fade(alpha: float, time: float) -> Signal:
	var tween := create_tween()
	tween.tween_property(_black, "modulate:a", alpha, time)
	return tween.finished
