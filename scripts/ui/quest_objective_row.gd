class_name QuestObjectiveRow
extends HBoxContainer
## One objective line (checkbox + text + counter), used by the HUD tracker and
## the quest start menu. Call setup() once, then refresh() when progress changes.

const DONE_COLOR := Color(0.47, 0.47, 0.47)
const FLASH_COLOR := Color(0.85, 0.42, 0.0)

var quest: QuestData
var objective: QuestObjective
var text_color := Color.BLACK

var _checkbox: QuestCheckbox
var _label: Label
var preview_from_start := false
var _was_done := false
var _last_count := -1


## text_width: width the text wraps at. Wrapping labels need a known width,
## or they report a huge height before their container has laid them out.
func setup(p_quest: QuestData, p_objective: QuestObjective, font: Font, font_size: int, text_width: float, p_text_color: Color = Color.BLACK) -> void:
	quest = p_quest
	objective = p_objective
	text_color = p_text_color
	add_theme_constant_override(&"separation", int(font_size * 0.6))
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_checkbox = QuestCheckbox.new()
	_checkbox.custom_minimum_size = Vector2.ONE * font_size * 0.95
	_checkbox.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_checkbox.line_width = maxf(2.0, font_size * 0.16)
	_checkbox.pivot_offset = _checkbox.custom_minimum_size * 0.5
	_checkbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Line the box up with the first line of text.
	var box_holder := MarginContainer.new()
	box_holder.add_theme_constant_override(&"margin_top", int(font_size * 0.12))
	box_holder.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box_holder.add_child(_checkbox)
	add_child(box_holder)

	_label = Label.new()
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.custom_minimum_size.x = text_width - _checkbox.custom_minimum_size.x - get_theme_constant(&"separation")
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_override(&"font", font)
	_label.add_theme_font_size_override(&"font_size", font_size)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	refresh(false)


## Updates the text and tick. With animate, a count change flashes the text and
## a finished objective pops its tick.
func refresh(animate: bool = true) -> void:
	var count := 0 if preview_from_start else QuestManager.get_progress(quest.id, objective.id)
	var done := count >= objective.count
	var text := objective.text
	if objective.optional:
		text = "(Optional) " + text
	if objective.count > 1:
		text += "  %d/%d" % [count, objective.count]
	_label.text = text
	_checkbox.checked = done
	_label.add_theme_color_override(&"font_color", DONE_COLOR if done else text_color)
	if animate and done and not _was_done:
		_pop(_checkbox, 1.6)
	elif animate and count != _last_count and _last_count != -1:
		_flash()
	_was_done = done
	_last_count = count


func _pop(node: Control, amount: float) -> void:
	node.scale = Vector2.ONE * amount
	create_tween().tween_property(node, "scale", Vector2.ONE, 0.35) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _flash() -> void:
	var tween := create_tween()
	tween.tween_method(_set_text_color, FLASH_COLOR, text_color, 0.6)
	_pop(_checkbox, 1.25)


func _set_text_color(color: Color) -> void:
	_label.add_theme_color_override(&"font_color", color)
