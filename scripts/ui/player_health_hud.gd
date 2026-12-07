extends Control

@export var player: Player

@onready var health_number: RichTextLabel = $ui_hud_health_num
@onready var health_bar: TextureProgressBar = $ui_hud_health_fg

var _number_format: String

func _ready() -> void:
	# Preserve the label's existing font, size, alignment, and BBCode tags.
	var original_number := health_number.get_parsed_text().strip_edges()
	var number_start := health_number.text.rfind(original_number)
	if not original_number.is_empty() and number_start >= 0:
		_number_format = health_number.text.substr(0, number_start) + "{health}"
		_number_format += health_number.text.substr(number_start + original_number.length())
	else:
		_number_format = health_number.text + "{health}"

	player.health_changed.connect(_update_health)
	_update_health(player.health, player.max_health)

func _update_health(current_health: int, maximum_health: int) -> void:
	health_number.text = _number_format.replace("{health}", str(current_health))
	health_bar.max_value = maximum_health
	health_bar.value = current_health
	health_bar.visible = current_health > 0 and maximum_health > 0
