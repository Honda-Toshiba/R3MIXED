class_name LevelMusic
extends Node
## Drop one into a level to give it background music. When the level loads it
## asks the Music autoload for this track, which crossfades from the previous
## one (or picks it back up if it's already the one playing).

@export var stream: AudioStream
## Loudness of this track in the mix.
@export_range(-40.0, 12.0, 0.5, "suffix:dB") var volume_db: float = -10.0
## Dip the music a little while other sounds (the SFX bus) are playing, so they
## come through. How much and how fast is set on the Music autoload.
@export var duck_under_sounds: bool = false
@export_range(0.0, 10.0, 0.1, "suffix:s") var fade_in_time: float = 1.5


func _ready() -> void:
	Music.play(stream, volume_db, duck_under_sounds, fade_in_time)
