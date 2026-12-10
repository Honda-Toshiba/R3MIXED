class_name Radio
extends StaticBody3D
## A radio that plays like the one in Ebebebebe 3: it starts on a random track,
## moves on to another random one whenever a track ends (never the same one
## twice in a row), and switches to a new one when the player looks at it and
## presses interact.

@export var tracks: Array[AudioStream] = []
## If on, the same track can come up again right after it finishes.
@export var allow_immediate_repeats: bool = false
## The 3D sound source the tracks play from.
@export var speaker: AudioStreamPlayer3D

var _current: AudioStream


func _ready() -> void:
	if speaker == null:
		push_warning("Radio '%s' has no speaker set." % name)
		return
	speaker.finished.connect(play_next_track)
	play_next_track()


## Switches to another random track right away.
func play_next_track() -> void:
	if speaker == null:
		return
	var choices: Array[AudioStream] = []
	for track in tracks:
		if track != null and (allow_immediate_repeats or track != _current or tracks.size() < 2):
			choices.append(track)
	if choices.is_empty():
		return
	_current = choices.pick_random()
	speaker.stream = _current
	speaker.play()


## Called by PlayerInteract. Returns no UI, so it's an instant action.
func interact(_interactor: Node) -> Node:
	play_next_track()
	return null
