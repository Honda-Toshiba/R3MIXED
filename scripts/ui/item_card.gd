class_name ItemCard
extends Node

const PartPresentation = preload("res://scripts/ui/weapon_part_presentation.gd")
const BASE_CARD_HEIGHT := 1167
const BASE_STATS_TOP := 293.0
const BASE_STATS_HEIGHT := 273.0
const BASE_DAMAGE_TOP := 980.0
const HEADER_STATS_GAP := 64.0
const STATS_ABILITY_GAP := 60.0
const ICON_NAME_GAP := 24.0
const NAME_DESCRIPTION_GAP := 24.0
const BASE_DESCRIPTION_HEIGHT := 255.0
const DESCRIPTION_DAMAGE_GAP := 60.0

@export var card_viewport: SubViewport
@export var background: NinePatchRect
@export var foreground: NinePatchRect
@export var head_icon: TextureRect
@export var tail_icon: TextureRect
@export var weapon_name: RichTextLabel 
@export var stats_head: RichTextLabel
@export var stats_tail: RichTextLabel
@export var base_damage: RichTextLabel
@export var head_ability_icon: TextureRect
@export var tail_ability_icon: TextureRect
@export var head_ability_name: RichTextLabel
@export var tail_ability_name: RichTextLabel
@export var head_ability_description: RichTextLabel
@export var tail_ability_description: RichTextLabel

var _ability_info_cache: Dictionary[PackedScene, Dictionary] = {}

func display_weapon(w: Weapon) -> void:
	background.modulate = w.get_color()
	head_icon.modulate = w.rarity_to_color(w.head.rarity)
	tail_icon.modulate = w.rarity_to_color(w.tail.rarity)
	
	# Multi-color name
	#weapon_name.text = "[font=res://assets/fonts/font_cute.ttf][font_size=150][color=#" \
	#					+ w.rarity_to_color(w.head.rarity).to_html() + "]" + w.head.name +  " [color=#" \
	#					+ w.rarity_to_color(w.tail.rarity).to_html() + "]" + w.tail.name
	
	# Single-color name
	weapon_name.text = "[font=res://assets/fonts/font_cute.ttf][font_size=150][color=#" \
						+ w.get_color().to_html() + "]" + w.name

	# Part buffs/debuffs
	stats_head.text = _get_part_stats_text(w.head, w.head_quality)
	stats_tail.text = _get_part_stats_text(w.tail, w.tail_quality)
	_display_part_ability(w.head, head_ability_icon, head_ability_name, head_ability_description)
	_display_part_ability(w.tail, tail_ability_icon, tail_ability_name, tail_ability_description)
	
	# Damage
	base_damage.text = "[font=res://assets/fonts/font_cute.ttf][font_size=150]" + str(w.damage)
	_layout_content()

func _layout_content() -> void:
	# Fixed column widths keep wrapping independent of the card's changing height.
	var header_height := float(weapon_name.get_content_height())
	weapon_name.size.y = header_height
	var stats_top := maxf(BASE_STATS_TOP, weapon_name.position.y + header_height + HEADER_STATS_GAP)
	var stats_height := maxf(BASE_STATS_HEIGHT, maxf(stats_head.get_content_height(), stats_tail.get_content_height()))
	for stats in [stats_head, stats_tail]:
		stats.position.y = stats_top
		stats.size.y = stats_height

	var icon_top := stats_top + stats_height + STATS_ABILITY_GAP
	var icon_height := 0.0
	for icon in [head_ability_icon, tail_ability_icon]:
		icon.position.y = icon_top
		if icon.visible:
			icon_height = maxf(icon_height, icon.size.y)
	var content_bottom := stats_top + stats_height
	if icon_height > 0.0:
		content_bottom = icon_top + icon_height
	var name_top := content_bottom + ICON_NAME_GAP
	var name_height := 0.0
	for ability_name in [head_ability_name, tail_ability_name]:
		if ability_name.visible:
			name_height = maxf(name_height, ability_name.get_content_height())
	if head_ability_name.visible or tail_ability_name.visible:
		content_bottom = name_top + name_height
	for ability_name in [head_ability_name, tail_ability_name]:
		ability_name.position.y = name_top
		ability_name.size.y = name_height
	var description_top := content_bottom + NAME_DESCRIPTION_GAP
	var description_height := 0.0
	for description in [head_ability_description, tail_ability_description]:
		if description.visible:
			description_height = maxf(description_height, description.get_content_height())
	if head_ability_description.visible or tail_ability_description.visible:
		description_height = maxf(BASE_DESCRIPTION_HEIGHT, description_height)
		content_bottom = description_top + description_height
	for description in [head_ability_description, tail_ability_description]:
		description.position.y = description_top
		description.size.y = description_height

	var damage_top := maxf(BASE_DAMAGE_TOP, content_bottom + DESCRIPTION_DAMAGE_GAP)
	var extension := ceili(damage_top - BASE_DAMAGE_TOP)
	var card_height := BASE_CARD_HEIGHT + extension
	if card_viewport.size.y != card_height:
		card_viewport.size = Vector2i(card_viewport.size.x, card_height)
	background.size.y = card_height
	foreground.size.y = card_height
	base_damage.offset_transform_position.y = BASE_DAMAGE_TOP + extension
	# Keep the part emblems centered on the inserted rectangular section.
	head_icon.offset_transform_position.y = extension * 0.5
	tail_icon.offset_transform_position.y = extension * 0.5

func _get_part_stats_text(part: WeaponPart, quality: float) -> String:
	return PartPresentation.stats_text(part, quality)

func _display_part_ability(part: WeaponPart, icon: TextureRect, ability_name: RichTextLabel, description: RichTextLabel) -> void:
	var info := _get_ability_info(part.model)
	icon.texture = info.get("icon")
	icon.visible = icon.texture != null
	ability_name.text = info.get("name", "")
	ability_name.visible = not ability_name.text.is_empty()
	description.text = info.get("description", "")
	description.visible = not description.text.is_empty()

func _get_ability_info(model: PackedScene) -> Dictionary:
	if model == null:
		return {}
	if _ability_info_cache.has(model):
		return _ability_info_cache[model]
	var info := PartPresentation.ability_info(model)
	_ability_info_cache[model] = info
	return info
