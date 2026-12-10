class_name SleepZzz
extends Node3D
## Keeps puffing "Z" letters up from this point, like a cartoon snore: each one
## pops in small, drifts up and sideways while it grows, then fades out. Put it
## just above a sleeping character's head.

## Seconds between letters.
@export var interval: float = 0.85
## How long each letter floats before it's gone.
@export var lifetime: float = 2.6
## How far a letter rises over its life, in metres (before the parent's scale).
@export var rise_height: float = 1.4
## How far letters drift sideways (+X) while rising, and how much they sway.
@export var drift: float = 0.55
@export var sway: float = 0.12
## Letter look: white with a thick black outline, like the rest of the HUD text.
@export var font: Font = preload("res://assets/fonts/font_takeover.ttf")
@export var font_size: int = 76
@export var outline_size: int = 18
@export var color: Color = Color.WHITE
## Letters only float while this is on.
@export var active: bool = true

var _timer := 0.0
var _count := 0


func _process(delta: float) -> void:
	if not active or not is_visible_in_tree():
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = interval
		_spawn()


func _spawn() -> void:
	var label := Label3D.new()
	# Every third letter is a capital, so they come out "z z Z".
	label.text = "Z" if _count % 3 == 2 else "z"
	_count += 1
	label.font = font
	label.font_size = font_size
	label.outline_size = outline_size
	label.modulate = color
	label.outline_modulate = Color.BLACK
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.scale = Vector3.ONE * 0.35
	add_child(label)
	_float(0.0, label, 0.0)

	var side := randf_range(0.8, 1.2) * drift
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "scale", Vector3.ONE, lifetime * 0.6) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_method(_float.bind(label, side), 0.0, 1.0, lifetime)
	tween.chain().tween_callback(label.queue_free)


## Moves a letter along its path (t = 0..1 over its life): up, drifting
## sideways and swaying a little, fading in at the start and out at the end.
func _float(t: float, label: Label3D, side: float) -> void:
	label.position = Vector3(side * t + sin(t * TAU * 1.5) * sway, rise_height * t, 0.0)
	var alpha := minf(clampf(t / 0.1, 0.0, 1.0), clampf((1.0 - t) / 0.35, 0.0, 1.0))
	label.modulate.a = color.a * alpha
	label.outline_modulate.a = alpha
