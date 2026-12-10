@tool
class_name QuestCheckbox
extends Control
## A hand-drawn style checkbox for quest objectives: a thick slanted square that
## gets a chunky tick when done. Matches the black-outline look of the HUD art.

@export var checked: bool = false:
	set(value):
		checked = value
		queue_redraw()
@export var box_color: Color = Color.BLACK
@export var fill_color: Color = Color.WHITE
@export var tick_color: Color = Color(0.16, 0.62, 0.2)
@export_range(1.0, 10.0, 0.5) var line_width: float = 4.0
## Horizontal lean of the box, as a fraction of its height (matches the panels).
@export_range(-0.5, 0.5, 0.01) var slant: float = 0.12


func _draw() -> void:
	var s := size
	var lean := s.y * slant
	var box := PackedVector2Array([
		Vector2(lean, 0), Vector2(s.x, 0), Vector2(s.x - lean, s.y), Vector2(0, s.y),
	])
	draw_colored_polygon(box, fill_color)
	box.append(box[0])
	draw_polyline(box, box_color, line_width, true)
	if checked:
		# A tick that breaks out of the box, like a quick pen mark.
		var tick := PackedVector2Array([
			Vector2(s.x * 0.12, s.y * 0.5),
			Vector2(s.x * 0.42, s.y * 0.85),
			Vector2(s.x * 1.12, s.y * -0.2),
		])
		draw_polyline(tick, Color(0, 0, 0, 0.9), line_width * 2.2, true)
		draw_polyline(tick, tick_color, line_width * 1.3, true)
