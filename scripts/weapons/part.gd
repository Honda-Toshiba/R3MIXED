class_name WeaponPart
extends Resource

@export var id: StringName = &""
@export var name: String = ""
@export var rarity: int
@export var model: PackedScene

# Base damage at perfect part quality.
@export var damage: int

# Fixed passive bonuses, shared by all instances of this part.
@export var passives: Array[PartStatBonus] = []

# Info
@export var info_buffs: Array[String]
@export var info_debuffs: Array[String]
