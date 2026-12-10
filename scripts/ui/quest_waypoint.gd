class_name QuestWaypoint
extends Control
## The small HUD version of a QuestMarker's red arrow, drawn by QuestHUD when the
## marker's spot can't be seen: over the spot when something is in the way, or
## clamped to the screen edge and turned toward it when it's off screen. Shows
## the distance under it.

const FILL := Color(0.95, 0.1, 0.08)
const ICON_SIZE := Vector2(40, 44)

## Rotation of the arrow. 0 points straight down.
var angle: float = 0.0:
	set(value):
		angle = value
		queue_redraw()

var _label: Label


func setup(font: Font) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = ICON_SIZE
	pivot_offset = ICON_SIZE * 0.5
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override(&"font", font)
	_label.add_theme_font_size_override(&"font_size", 18)
	_label.add_theme_color_override(&"font_color", Color.WHITE)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 7)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(-30, ICON_SIZE.y)
	_label.size = Vector2(ICON_SIZE.x + 60, 24)
	add_child(_label)


func set_distance(metres: float) -> void:
	_label.text = "%d m" % roundi(metres)


func _draw() -> void:
	draw_set_transform(ICON_SIZE * 0.5, angle, Vector2.ONE)
	# A chunky downward arrow, tip at the bottom, like the 3D one.
	var points := PackedVector2Array([
		Vector2(0, 19), Vector2(-16, 1), Vector2(-7, 1), Vector2(-7, -19),
		Vector2(7, -19), Vector2(7, 1), Vector2(16, 1),
	])
	draw_colored_polygon(points, FILL)
	points.append(points[0])
	draw_polyline(points, Color.BLACK, 3.5, true)
