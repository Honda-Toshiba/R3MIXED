class_name WeaponPart
extends Resource

@export var id: StringName = &""
@export var name: String = ""
@export var rarity: int
@export var model: PackedScene

# Base damage at perfect part quality.
@export var damage: int

# Passive bonuses at perfect quality, scaled per weapon instance when evaluated.
@export var passives: Array[PartStatBonus] = []

# Additional descriptive effects not represented by passive stat bonuses.
@export var info_buffs: Array[String]
@export var info_debuffs: Array[String]

func get_passive_bonus(stat: PartStatBonus.Stat, quality: float = 1.0) -> float:
	var bonus_percent := 0.0
	for passive in passives:
		if passive != null and passive.stat == stat:
			bonus_percent += passive.get_scaled_bonus(quality)
	return bonus_percent
