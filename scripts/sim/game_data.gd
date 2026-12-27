class_name GameData
extends RefCounted

## Static rules and balance values, kept as close to Age of Empires 1 as possible.
## Costs, hit points, gather rates and speed follow published AoE1 tables.
## Values marked "approx." are estimates and still need checking in the original.

enum Res { FOOD, WOOD, STONE, GOLD }

const RESOURCE_COUNT: int = 4
const POPULATION_CAP: int = 50
const START_STOCK: Array[int] = [200, 200, 150, 0]
const START_VILLAGERS: int = 3

const VILLAGER: StringName = &"villager"
const HOUSE: StringName = &"house"
const TOWN_CENTER: StringName = &"town_center"
const GRANARY: StringName = &"granary"
const STORAGE_PIT: StringName = &"storage_pit"

const TREE: StringName = &"tree"
const BERRIES: StringName = &"berries"
const STONE_MINE: StringName = &"stone"
const GOLD_MINE: StringName = &"gold"

## speed: tiles per second, train_time: seconds (approx.).
const UNITS: Dictionary = {
	VILLAGER: {
		"cost": [50, 0, 0, 0], "hp": 25, "speed": 1.1, "train_time": 20.0, "carry": 10,
	},
}

## build_time: seconds for a single villager (approx.).
const BUILDINGS: Dictionary = {
	HOUSE: {
		"cost": [0, 30, 0, 0], "hp": 75, "size": 2, "build_time": 20.0,
		"population": 4, "accepts": [], "trains": [],
	},
	GRANARY: {
		"cost": [0, 120, 0, 0], "hp": 350, "size": 3, "build_time": 30.0,
		"population": 0, "accepts": [Res.FOOD], "trains": [],
	},
	STORAGE_PIT: {
		"cost": [0, 120, 0, 0], "hp": 350, "size": 3, "build_time": 30.0,
		"population": 0, "accepts": [Res.WOOD, Res.STONE, Res.GOLD], "trains": [],
	},
	TOWN_CENTER: {
		"cost": [0, 200, 0, 0], "hp": 600, "size": 3, "build_time": 60.0,
		"population": 4, "accepts": [Res.FOOD, Res.WOOD, Res.STONE, Res.GOLD], "trains": [VILLAGER],
	},
}

## rate: resource units per second and villager.
const RESOURCES: Dictionary = {
	TREE: {"type": Res.WOOD, "amount": 75, "rate": 0.55},
	BERRIES: {"type": Res.FOOD, "amount": 150, "rate": 0.45},
	STONE_MINE: {"type": Res.STONE, "amount": 250, "rate": 0.5175},
	GOLD_MINE: {"type": Res.GOLD, "amount": 400, "rate": 0.5175},
}
