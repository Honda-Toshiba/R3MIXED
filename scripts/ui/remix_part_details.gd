extends ScrollContainer

const Presentation := preload("res://scripts/ui/weapon_part_presentation.gd")
const FONT := preload("res://assets/fonts/font_denk_one.ttf")

var part_name: Label
var quality_damage: Label
var stats: RichTextLabel
var ability_icon: TextureRect
var ability_name: Label
var ability_description: RichTextLabel
var _info_cache: Dictionary[PackedScene, Dictionary] = {}

func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	part_name = _label(column, 28)
	quality_damage = _label(column, 18)
	stats = _rich_text(column, 22)
	stats.bbcode_enabled = true
	ability_icon = TextureRect.new()
	ability_icon.custom_minimum_size = Vector2(120, 70)
	ability_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ability_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	column.add_child(ability_icon)
	ability_name = _label(column, 24)
	ability_name.modulate = Color(1, 0.85, 0.15)
	ability_description = _rich_text(column, 19)

func _label(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _rich_text(parent: Control, font_size: int) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.add_theme_font_override("normal_font", FONT)
	label.add_theme_font_size_override("normal_font_size", font_size)
	label.fit_content = true
	label.scroll_active = false
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label

func set_part(part: WeaponPart, quality: float = 1.0) -> void:
	visible = part != null
	if part == null:
		return
	part_name.text = part.name
	part_name.modulate = Weapon.rarity_to_color(part.rarity).lightened(0.25)
	quality_damage.text = "Damage: %d    Quality: %d%%" % [roundi(part.damage * quality), floori(quality * 100.0)]
	stats.text = Presentation.stats_text(part, quality, 22)
	stats.visible = not stats.get_parsed_text().strip_edges().is_empty()
	if part.model != null and not _info_cache.has(part.model):
		_info_cache[part.model] = Presentation.ability_info(part.model)
	var info: Dictionary = _info_cache.get(part.model, {}) if part.model != null else {}
	ability_icon.texture = info.get("icon")
	ability_icon.visible = ability_icon.texture != null
	ability_name.text = info.get("name", "")
	ability_name.visible = not ability_name.text.is_empty()
	ability_description.text = info.get("description", "")
	ability_description.visible = not ability_description.text.is_empty()
	scroll_vertical = 0
