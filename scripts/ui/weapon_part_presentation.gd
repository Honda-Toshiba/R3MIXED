extends RefCounted

static func stats_text(part: WeaponPart, quality: float, font_size: int = 90) -> String:
	var text := "[center][font=res://assets/fonts/font_cute.ttf][font_size=%d]" % font_size
	for passive in part.passives:
		if passive == null:
			continue
		var color := "#3aff26" if passive.get_scaled_bonus(quality) >= 0.0 else "#ff5252"
		text += "[color=%s]%s[/color]\n" % [color, passive.get_description(quality)]
	for buff in part.info_buffs:
		text += "[color=#3aff26]" + buff + "[/color]\n"
	for debuff in part.info_debuffs:
		text += "[color=#ff5252]" + debuff + "[/color]\n"
	return text

static func ability_info(model: PackedScene) -> Dictionary:
	if model == null:
		return {}
	var instance := model.instantiate()
	var ability := instance as PartAbility
	var info := {}
	if ability != null:
		info = {"name": ability.ability_name, "icon": cropped_icon(ability.ability_icon),
			"description": ability.ability_description}
	instance.free()
	return info

static func cropped_icon(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var image := texture.get_image()
	if image == null:
		return texture
	if image.is_compressed():
		image.decompress()
	var bounds := image.get_used_rect()
	if not bounds.has_area():
		return texture
	var cropped := AtlasTexture.new()
	cropped.atlas = texture
	cropped.region = Rect2(bounds)
	return cropped
