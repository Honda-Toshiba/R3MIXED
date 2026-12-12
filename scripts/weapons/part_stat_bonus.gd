class_name PartStatBonus
extends Resource

enum Stat {
	CRIT_CHANCE = 0,
	CRIT_DAMAGE = 1,
	MOVEMENT_SPEED = 2,
	ATTACK_SPEED = 3,
	ABILITY_RECOVERY_SPEED = 4,
}

@export var stat: Stat = Stat.CRIT_CHANCE
# Perfect-quality bonuses scale with each part's quality, then add before ability multipliers.
@export_range(-100.0, 1000.0, 0.1, "or_greater", "suffix:%") var bonus_percent: float = 0.0

func get_scaled_bonus(quality: float = 1.0) -> float:
	return bonus_percent * quality

func get_description(quality: float = 1.0) -> String:
	var label := ""
	match stat:
		Stat.CRIT_CHANCE:
			label = "Critical Hit Chance"
		Stat.CRIT_DAMAGE:
			label = "Critical Hit Damage"
		Stat.MOVEMENT_SPEED:
			label = "Movement Speed"
		Stat.ATTACK_SPEED:
			label = "Attack Speed"
		Stat.ABILITY_RECOVERY_SPEED:
			label = "Ability Recovery Speed (All Weapons)"
	var value := floori(get_scaled_bonus(quality))
	return "%s%d%% %s" % ["+" if value >= 0 else "", value, label]
