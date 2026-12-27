class_name SimPlayer
extends RefCounted

## Stock, age, technologies and the resulting stats of one player.

var stock: Array[int] = [0, 0, 0, 0]
## Players of the same team never fight each other.
var team: int = 0
## Empty for a player with the complete technology tree.
var civ: StringName = &""
## Units, buildings and technologies the civilization does not have.
var missing: Dictionary[StringName, bool] = {}
var is_computer: bool = false
var is_defeated: bool = false
## Only kept for people, not for computer players.
var vision: SimVision = null

var kills: int = 0
var losses: int = 0
var razed: int = 0
var conversions: int = 0
var gathered: Array[int] = [0, 0, 0, 0]

var population: int = 0
var housing: int = 0
var age: int = GameData.Age.STONE
var techs: Dictionary[StringName, bool] = {}
## Technologies being researched right now.
var researching: Dictionary[StringName, bool] = {}

var gather_rate: Array[float] = [1.0, 1.0, 1.0, 1.0]
var gather_carry: Array[int] = [0, 0, 0, 0]
var farm_food: int = GameData.FARM_FOOD
var build_speed: float = 1.0
var faith_rate: float = 2.0
var conversion_bonus: float = 0.0
## Hunting speed on top of the usual food rate.
var hunt_rate: float = 1.0
var has_coinage: bool = false
var has_writing: bool = false
var has_ballistics: bool = false
var has_siegecraft: bool = false
var has_monotheism: bool = false
## Builds, trains and researches at once.
var is_hurried: bool = false
## Tick from which on the next attack is reported.
var next_alarm: int = 0

var _stats: Dictionary[StringName, Dictionary] = {}
var _upgrades: Dictionary[StringName, StringName] = {}


func _init() -> void:
	for kind: StringName in GameData.UNITS:
		_stats[kind] = GameData.UNITS[kind].merged(GameData.UNIT_DEFAULTS)
	for kind: StringName in GameData.BUILDINGS:
		_stats[kind] = GameData.BUILDINGS[kind].merged(GameData.BUILDING_DEFAULTS)
		_stats[kind]["tags"] = _stats[kind]["tags"] + [&"building"]


## Current values of a unit or building kind, including all technologies.
func stats(kind: StringName) -> Dictionary:
	return _stats[kind]


## The version of a kind this player builds after upgrades.
func current_kind(kind: StringName) -> StringName:
	while _upgrades.has(kind):
		kind = _upgrades[kind]
	return kind


func apply_tech(tech: StringName) -> void:
	techs[tech] = true
	researching.erase(tech)
	for effect: Dictionary in GameData.TECHS[tech]["effects"]:
		_apply_effect(effect)


func choose_civ(new_civ: StringName) -> void:
	civ = new_civ
	if not CivData.CIVS.has(civ):
		return
	for item: StringName in CivData.CIVS[civ]["missing"]:
		missing[item] = true
	for effect: Dictionary in CivData.CIVS[civ]["effects"]:
		_apply_effect(effect)


func _apply_effect(effect: Dictionary) -> void:
	if effect.has("advance"):
		age = effect["advance"]
	if effect.has("upgrade"):
		_upgrades.merge(effect["upgrade"])
	if effect.has("gather"):
		gather_rate[effect["gather"]] += effect["rate"]
		gather_carry[effect["gather"]] += effect["carry"]
	if effect.has("player"):
		for field: String in effect["player"]:
			var value: Variant = effect["player"][field]
			set(field, value if value is bool else get(field) + value)
	if effect.has("tags") or effect.has("kinds"):
		_change_stats(effect)


func _change_stats(effect: Dictionary) -> void:
	for kind: StringName in _stats:
		var entry: Dictionary = _stats[kind]
		var is_affected: bool = kind in effect.get("kinds", [])
		for tag: StringName in effect.get("tags", []):
			is_affected = is_affected or tag in entry["tags"]
		if not is_affected:
			continue
		for key: String in effect.get("add", {}):
			# Unarmed units do not gain an attack or range.
			if entry.has(key) and (key != "attack" or entry["attack"] > 0):
				entry[key] += effect["add"][key]
		for key: String in effect.get("multiply", {}):
			if key == "cost":
				# The table itself is shared by all players.
				entry[key] = entry[key].map(func(amount: int) -> int: return roundi(amount * effect["multiply"][key]))
				continue
			var value: float = entry[key] * effect["multiply"][key]
			entry[key] = roundi(value) if key == "hp" else value


func population_limit() -> int:
	return mini(housing, GameData.POPULATION_CAP)


func can_afford(cost: Array) -> bool:
	for type: int in GameData.RESOURCE_COUNT:
		if stock[type] < cost[type]:
			return false
	return true


func pay(cost: Array) -> void:
	for type: int in GameData.RESOURCE_COUNT:
		stock[type] -= cost[type]


func refund(cost: Array) -> void:
	for type: int in GameData.RESOURCE_COUNT:
		stock[type] += cost[type]
