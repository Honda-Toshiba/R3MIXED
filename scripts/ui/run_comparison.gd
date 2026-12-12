extends GridContainer
## Compares the preceding finish and fastest finish of this level.

const FONT := preload("res://assets/fonts/font_takeover.ttf")

func fill(records: Dictionary) -> void:
	for cell in get_children():
		remove_child(cell)
		cell.queue_free()
	visible = not records.is_empty()
	if not visible:
		return
	_add_row("Run", "Previous", "Best (fastest)")
	_stat_row("Time", "ms", records)
	_stat_row("Enemies killed", "kills", records)
	_stat_row("Damage dealt", "dealt", records)
	_stat_row("Damage taken", "taken", records)
	_stat_row("Deaths", "deaths", records)


func _stat_row(caption: String, key: String, records: Dictionary) -> void:
	_add_row(caption, _value(records.previous, key), _value(records.best, key))


func _value(run: Dictionary, key: String) -> String:
	if run.is_empty():
		return "–"
	if key == "ms":
		return RunStats.time_text(run.ms, true)
	return str(run[key])


func _add_row(caption: String, previous: String, best: String) -> void:
	for value in [caption, previous, best]:
		var cell := Label.new()
		cell.text = value
		cell.add_theme_font_override(&"font", FONT)
		cell.add_theme_font_size_override(&"font_size", 19)
		cell.add_theme_color_override(&"font_color", Color(0.12, 0.12, 0.14))
		if get_child_count() % 3 != 0:
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(cell)
