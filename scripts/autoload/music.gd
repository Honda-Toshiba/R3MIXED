extends Node
## Background music (autoload "Music").
##
## Levels pick their track with a LevelMusic node; you rarely need to call this
## directly. Switching tracks crossfades, SceneTransition fades the music out
## together with the screen, and a level can ask for its music to dip a little
## while other sounds (anything on the SFX bus) are playing.
##
## The dip is done with the Amplify effect on the Music bus, so the bus's own
## volume fader stays free for a future music volume setting.

const MUSIC_BUS := &"Music"
const SFX_BUS := &"SFX"
const SILENT_DB := -80.0

@export var default_fade_in: float = 1.5
@export var default_fade_out: float = 1.0

@export_group("Ducking")
## How far the music dips (dB) while other sounds are loud.
@export var duck_amount_db: float = 4.0
## SFX bus level where the music starts to dip...
@export var duck_start_db: float = -45.0
## ...and where it has dipped the full amount.
@export var duck_full_db: float = -28.0
## Seconds to dip all the way.
@export var duck_attack: float = 0.4
## Seconds to stay dipped after the sounds go quiet (bridges gaps, e.g. between snores).
@export var duck_hold: float = 1.5
## Seconds to come all the way back up.
@export var duck_release: float = 2.0
@export_group("")

var _players: Array[AudioStreamPlayer] = []
var _gain := {}      # player -> 0..1 fade gain
var _base_db := {}   # player -> the level's volume_db for its track
var _tweens := {}    # player -> fade Tween
var _current: AudioStreamPlayer

var _duck_enabled := false
var _duck := 0.0     # 0 = full volume, 1 = fully dipped
var _hold := 0.0
var _duck_effect: AudioEffectAmplify
var _sfx_bus := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # fades/ducking keep going while paused
	var bus := MUSIC_BUS if AudioServer.get_bus_index(MUSIC_BUS) >= 0 else &"Master"
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.name = "Track%d" % (i + 1)
		player.bus = bus
		add_child(player)
		_players.append(player)
		_gain[player] = 0.0
		_base_db[player] = 0.0
	var music_bus := AudioServer.get_bus_index(MUSIC_BUS)
	if music_bus >= 0:
		for i in AudioServer.get_bus_effect_count(music_bus):
			var effect := AudioServer.get_bus_effect(music_bus, i)
			if effect is AudioEffectAmplify:
				_duck_effect = effect
				break
		if _duck_effect == null:
			_duck_effect = AudioEffectAmplify.new()
			AudioServer.add_bus_effect(music_bus, _duck_effect, 0)
	_sfx_bus = AudioServer.get_bus_index(SFX_BUS)


## Plays [param stream], crossfading from whatever is playing now. Asking for
## the track that is already playing (or was just faded out) picks it back up
## where it was unless restart is true. Pass null to fade the music out.
func play(stream: AudioStream, volume_db: float = 0.0, duck_under_sounds: bool = false,
		fade_in: float = default_fade_in, restart: bool = false) -> void:
	_duck_enabled = duck_under_sounds
	var next: AudioStreamPlayer = null
	if stream:
		for player in _players:
			if player.stream == stream and (player.playing or player.stream_paused):
				next = player
	for player in _players:
		if player != next:
			_fade(player, 0.0, default_fade_out)
	_current = next
	if stream == null:
		return
	if next == null:
		next = _free_player()
		_kill_fade(next)
		next.stop()
		next.stream = stream
		_set_gain(0.0, next)
		next.play()
		_current = next
	elif restart:
		next.play(0.0)
	_base_db[next] = volume_db
	next.stream_paused = false
	_fade(next, 1.0, fade_in)


## Fades all music out (it pauses once silent). Returns the fade length.
func fade_out(time: float = default_fade_out) -> float:
	_current = null
	for player in _players:
		_fade(player, 0.0, time)
	return time


func is_playing(stream: AudioStream) -> bool:
	return _current != null and _current.stream == stream and not _current.stream_paused


func _process(delta: float) -> void:
	if _duck_effect == null:
		return
	var target := 0.0
	if _duck_enabled and _sfx_bus >= 0:
		var level := maxf(AudioServer.get_bus_peak_volume_left_db(_sfx_bus, 0),
				AudioServer.get_bus_peak_volume_right_db(_sfx_bus, 0))
		target = clampf(inverse_lerp(duck_start_db, duck_full_db, level), 0.0, 1.0)
	if target > 0.0 and target >= _duck:
		_duck = move_toward(_duck, target, delta / maxf(duck_attack, 0.01))
		_hold = duck_hold
	elif _hold > 0.0:
		_hold -= delta
	else:
		_duck = move_toward(_duck, target, delta / maxf(duck_release, 0.01))
	_duck_effect.volume_db = -duck_amount_db * smoothstep(0.0, 1.0, _duck)


## An idle player if there is one; otherwise the quietest. The other player
## keeps its (paused) track, so going back to the previous level resumes it.
func _free_player() -> AudioStreamPlayer:
	var best: AudioStreamPlayer = null
	for player in _players:
		if player == _current:
			continue
		if not player.playing and not player.stream_paused:
			return player
		if best == null or _gain[player] < _gain[best]:
			best = player
	return best if best else _players[0]


func _fade(player: AudioStreamPlayer, to: float, time: float) -> void:
	_kill_fade(player)
	if not player.playing and not player.stream_paused:
		_set_gain(to, player)
		return
	var from: float = _gain[player]
	# A partial fade takes proportionally less time, so the speed stays the same.
	var duration := time * absf(to - from)
	if duration < 0.01:
		_set_gain(to, player)
		if to <= 0.0:
			player.stream_paused = true
		return
	var tween := create_tween()
	tween.tween_method(_set_gain.bind(player), from, to, duration) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if to <= 0.0:
		tween.tween_callback(func() -> void: player.stream_paused = true)
	_tweens[player] = tween


func _kill_fade(player: AudioStreamPlayer) -> void:
	var tween: Tween = _tweens.get(player)
	if tween and tween.is_valid():
		tween.kill()
	_tweens.erase(player)


func _set_gain(gain: float, player: AudioStreamPlayer) -> void:
	_gain[player] = gain
	player.volume_db = _base_db[player] + linear_to_db(gain) if gain > 0.0001 else SILENT_DB
