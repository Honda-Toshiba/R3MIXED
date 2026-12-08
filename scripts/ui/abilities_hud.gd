extends Control

const ICON_CONTENT_RECT := Rect2(15, 13, 108, 56)

@export var player: Player

@onready var head_icon: TextureRect = $HeadAbilityIcon
@onready var tail_icon: TextureRect = $TailAbilityIcon

var _head_ability: PartAbility
var _tail_ability: PartAbility

func _ready() -> void:
	head_icon.resized.connect(_configure_icon.bind(head_icon))
	tail_icon.resized.connect(_configure_icon.bind(tail_icon))
	player.slot_changed.connect(_refresh_abilities)
	player.inventory.weapons_changed.connect(_refresh_abilities)
	_refresh_abilities()

func _refresh_abilities(_slot: int = -1) -> void:
	var held_weapon := player.get_current_weapon() != null
	_head_ability = player.head_ability if held_weapon else null
	_tail_ability = player.tail_ability if held_weapon else null
	_set_icon(head_icon, _head_ability)
	_set_icon(tail_icon, _tail_ability)

func _process(_delta: float) -> void:
	_update_icon_state(head_icon, _head_ability)
	_update_icon_state(tail_icon, _tail_ability)

func _set_icon(icon: TextureRect, ability: PartAbility) -> void:
	var texture := ability.ability_icon if is_instance_valid(ability) else null
	if icon.texture != texture:
		icon.texture = texture
		_configure_icon(icon)
	icon.visible = icon.texture != null
	_update_icon_state(icon, ability)

func _configure_icon(icon: TextureRect) -> void:
	var icon_material := icon.material as ShaderMaterial
	var display_size := icon.size.max(Vector2.ONE)
	icon_material.set_shader_parameter("icon_pixel_size", Vector2.ONE / display_size)
	if icon.texture == null:
		return
	var image := icon.texture.get_image()
	if image == null:
		return
	if image.is_compressed():
		image.decompress()
	var bounds := image.get_used_rect()
	if bounds.size.x <= 0 or bounds.size.y <= 0:
		return
	# Fit visible artwork, not the source canvas, into the existing panel inset.
	# Keep the original high-resolution texture and map it in the shader.
	var source_size := Vector2(bounds.size)
	var factor := minf(ICON_CONTENT_RECT.size.x / source_size.x, ICON_CONTENT_RECT.size.y / source_size.y)
	var fitted_size := source_size * factor
	var fitted_position := ICON_CONTENT_RECT.position + (ICON_CONTENT_RECT.size - fitted_size) * 0.5
	var source_rect := Vector4(
		float(bounds.position.x) / image.get_width(), float(bounds.position.y) / image.get_height(),
		float(bounds.size.x) / image.get_width(), float(bounds.size.y) / image.get_height()
	)
	var destination := Vector4(
		fitted_position.x / display_size.x, fitted_position.y / display_size.y,
		fitted_size.x / display_size.x, fitted_size.y / display_size.y
	)
	icon_material.set_shader_parameter("source_region", source_rect)
	icon_material.set_shader_parameter("icon_region", destination)
	icon_material.set_shader_parameter("fill_top", fitted_position.y / display_size.y)
	icon_material.set_shader_parameter("fill_bottom", (fitted_position.y + fitted_size.y) / display_size.y)

func _update_icon_state(icon: TextureRect, ability: PartAbility) -> void:
	if not is_instance_valid(ability):
		icon.visible = false
		return
	if icon.texture == null:
		return
	var icon_material := icon.material as ShaderMaterial
	var fill := ability.get_duration_progress() if ability.is_active else ability.get_cooldown_progress()
	icon_material.set_shader_parameter("cooldown_progress", fill)
	icon_material.set_shader_parameter("ready_glow", 1.0 if ability.can_activate else 0.0)
