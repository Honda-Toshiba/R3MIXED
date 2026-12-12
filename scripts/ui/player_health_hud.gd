extends Control

const HEAL_FLASH_SHADER := preload("res://assets/shaders/ui/health_heal_flash.gdshader")

@export var player: Player
@export_range(0.05, 2.0, 0.05, "suffix:s") var heal_flash_duration: float = 0.4

@onready var health_number: RichTextLabel = $ui_hud_health_num
@onready var health_bar: TextureProgressBar = $ui_hud_health_fg

var _number_format: String
var _heal_flash_material: ShaderMaterial
var _heal_flash_tween: Tween

func _ready() -> void:
	_heal_flash_material = ShaderMaterial.new()
	_heal_flash_material.shader = HEAL_FLASH_SHADER
	_heal_flash_material.set_shader_parameter("heal_flash", 0.0)
	health_bar.material = _heal_flash_material

	# Preserve the label's existing font, size, alignment, and BBCode tags.
	var original_number := health_number.get_parsed_text().strip_edges()
	var number_start := health_number.text.rfind(original_number)
	if not original_number.is_empty() and number_start >= 0:
		_number_format = health_number.text.substr(0, number_start) + "{health}"
		_number_format += health_number.text.substr(number_start + original_number.length())
	else:
		_number_format = health_number.text + "{health}"

	player.health_changed.connect(_update_health)
	player.healed.connect(_flash_healing)
	_update_health(player.health, player.max_health)

func _flash_healing(amount: int) -> void:
	if amount <= 0:
		return
	if _heal_flash_tween != null:
		_heal_flash_tween.kill()
	_heal_flash_material.set_shader_parameter("heal_flash", 1.0)
	_heal_flash_tween = create_tween()
	_heal_flash_tween.tween_interval(heal_flash_duration * 0.15)
	_heal_flash_tween.tween_property(_heal_flash_material, "shader_parameter/heal_flash", 0.0, heal_flash_duration * 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _update_health(current_health: int, maximum_health: int) -> void:
	health_number.text = _number_format.replace("{health}", str(current_health))
	health_bar.max_value = maximum_health
	health_bar.value = current_health
	health_bar.visible = current_health > 0 and maximum_health > 0
