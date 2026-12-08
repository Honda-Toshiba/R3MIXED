class_name PartStatBonus
extends Resource

enum Stat {
	CRIT_CHANCE = 0,
	CRIT_DAMAGE = 1,
}

@export var stat: Stat = Stat.CRIT_CHANCE
# Percent increases from equipped parts add together before ability multipliers.
@export_range(-100.0, 1000.0, 0.1, "or_greater", "suffix:%") var bonus_percent: float = 0.0
