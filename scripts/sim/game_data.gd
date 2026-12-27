class_name GameData
extends RefCounted

## Static rules and balance values, kept as close to Age of Empires 1 as possible.
## Costs, hit points, attack, speed, build, training and research times follow
## published AoE1 tables. Lines marked "approx." are estimates.
## Costs are always [food, wood, stone, gold].

enum Res { FOOD, WOOD, STONE, GOLD }
enum Age { STONE, TOOL, BRONZE, IRON }
## Ways a technology or entity can move or be blocked.
enum Layer { LAND, WATER }

const RESOURCE_COUNT: int = 4
const POPULATION_CAP: int = 50
const START_STOCK: Array[int] = [200, 200, 150, 0]
const START_VILLAGERS: int = 3
const NATURE: int = -1

const VILLAGER: StringName = &"villager"
const PRIEST: StringName = &"priest"
const HOUSE: StringName = &"house"
const TOWN_CENTER: StringName = &"town_center"
const GRANARY: StringName = &"granary"
const STORAGE_PIT: StringName = &"storage_pit"
const DOCK: StringName = &"dock"
const FARM: StringName = &"farm"
const WONDER: StringName = &"wonder"
const ARTIFACT: StringName = &"artifact"
const RUINS: StringName = &"ruins"
const SMALL_WALL: StringName = &"small_wall"

const RELICS: Array[StringName] = [ARTIFACT, RUINS]

const TREE: StringName = &"tree"
const BERRIES: StringName = &"berries"
const STONE_MINE: StringName = &"stone"
const GOLD_MINE: StringName = &"gold"
const FISH: StringName = &"fish"
const CARCASS: StringName = &"carcass"

## Everything a unit entry may leave out.
const UNIT_DEFAULTS: Dictionary = {
	"cost": [0, 0, 0, 0], "hp": 1, "attack": 0, "reload": 1.5, "armor": 0, "pierce": 0,
	"range": 0.0, "min_range": 0.0, "speed": 1.2, "train_time": 30.0, "los": 6.0,
	"tags": [], "age": Age.STONE, "requires": &"", "missile": &"", "area": 0.0,
	"bonus": {}, "multiplier": {}, "carry": 0, "capacity": 0, "layer": Layer.LAND,
}

## bonus adds and multiplier scales the attack against targets with that tag.
const UNITS: Dictionary = {
	&"villager": {"cost": [50, 0, 0, 0], "hp": 25, "attack": 3, "speed": 1.1, "train_time": 20.0, "carry": 10, "tags": [&"villager"]},
	# Barracks
	&"clubman": {"cost": [50, 0, 0, 0], "hp": 40, "attack": 3, "train_time": 27.0, "tags": [&"infantry", &"barracks", &"melee"]},
	&"axeman": {"cost": [50, 0, 0, 0], "hp": 50, "attack": 5, "train_time": 27.0, "tags": [&"infantry", &"barracks", &"melee"]},
	&"short_swordsman": {"cost": [35, 0, 0, 15], "hp": 60, "attack": 7, "armor": 1, "train_time": 27.0, "age": Age.BRONZE, "requires": &"shortsword", "tags": [&"infantry", &"barracks", &"melee"]},
	&"broad_swordsman": {"cost": [35, 0, 0, 15], "hp": 70, "attack": 9, "armor": 1, "train_time": 27.0, "tags": [&"infantry", &"barracks", &"melee"]},
	&"long_swordsman": {"cost": [35, 0, 0, 15], "hp": 80, "attack": 11, "armor": 2, "train_time": 27.0, "tags": [&"infantry", &"barracks", &"melee"]},
	&"legion": {"cost": [35, 0, 0, 15], "hp": 160, "attack": 13, "armor": 2, "train_time": 27.0, "tags": [&"infantry", &"barracks", &"melee"], "multiplier": {&"priest": 3.0}},
	# Academy
	&"hoplite": {"cost": [60, 0, 0, 40], "hp": 120, "attack": 17, "armor": 5, "speed": 0.9, "train_time": 36.0, "age": Age.BRONZE, "tags": [&"infantry", &"academy", &"melee"]},
	&"phalanx": {"cost": [60, 0, 0, 40], "hp": 120, "attack": 20, "armor": 7, "speed": 0.9, "train_time": 36.0, "tags": [&"infantry", &"academy", &"melee"]},
	&"centurion": {"cost": [60, 0, 0, 40], "hp": 160, "attack": 30, "armor": 8, "speed": 0.9, "train_time": 36.0, "tags": [&"infantry", &"academy", &"melee"]},
	# Archery range
	&"bowman": {"cost": [40, 20, 0, 0], "hp": 35, "attack": 3, "reload": 1.4, "range": 5.0, "missile": &"arrow", "age": Age.TOOL, "tags": [&"archer", &"missile"]},
	&"improved_bowman": {"cost": [40, 0, 0, 20], "hp": 40, "attack": 4, "reload": 1.4, "range": 6.0, "missile": &"arrow", "age": Age.BRONZE, "requires": &"improved_bow", "tags": [&"archer", &"missile"]},
	&"composite_bowman": {"cost": [40, 0, 0, 20], "hp": 45, "attack": 5, "reload": 1.4, "range": 7.0, "missile": &"arrow", "tags": [&"archer", &"missile"]},
	&"chariot_archer": {"cost": [40, 70, 0, 0], "hp": 70, "attack": 4, "range": 7.0, "speed": 2.0, "train_time": 40.0, "missile": &"arrow", "age": Age.BRONZE, "requires": &"wheel", "tags": [&"archer", &"missile", &"mounted", &"chariot"], "multiplier": {&"priest": 3.0}},
	&"horse_archer": {"cost": [50, 0, 0, 70], "hp": 60, "attack": 7, "pierce": 2, "range": 7.0, "speed": 2.2, "train_time": 40.0, "missile": &"arrow", "age": Age.IRON, "tags": [&"archer", &"missile", &"mounted"]},
	&"heavy_horse_archer": {"cost": [50, 0, 0, 70], "hp": 90, "attack": 8, "pierce": 2, "range": 7.0, "speed": 2.5, "train_time": 40.0, "missile": &"arrow", "tags": [&"archer", &"missile", &"mounted"]},
	&"elephant_archer": {"cost": [180, 0, 0, 60], "hp": 600, "attack": 5, "range": 7.0, "speed": 0.9, "train_time": 50.0, "missile": &"arrow", "age": Age.IRON, "tags": [&"archer", &"missile", &"elephant"]},
	# Stable
	&"scout": {"cost": [100, 0, 0, 0], "hp": 60, "attack": 3, "reload": 0.9, "speed": 2.0, "los": 8.0, "age": Age.TOOL, "tags": [&"cavalry", &"mounted", &"melee"]},
	&"chariot": {"cost": [40, 60, 0, 0], "hp": 100, "attack": 7, "reload": 1.4, "speed": 2.0, "train_time": 40.0, "age": Age.BRONZE, "requires": &"wheel", "tags": [&"cavalry", &"mounted", &"melee", &"chariot"], "multiplier": {&"priest": 2.0}},
	&"cavalry": {"cost": [70, 0, 0, 80], "hp": 150, "attack": 8, "reload": 1.3, "speed": 2.0, "train_time": 40.0, "age": Age.BRONZE, "tags": [&"cavalry", &"mounted", &"melee"], "bonus": {&"barracks": 5}},
	&"heavy_cavalry": {"cost": [70, 0, 0, 80], "hp": 150, "attack": 10, "armor": 1, "pierce": 1, "reload": 1.3, "speed": 2.0, "train_time": 40.0, "tags": [&"cavalry", &"mounted", &"melee"], "bonus": {&"barracks": 5}},
	&"cataphract": {"cost": [70, 0, 0, 80], "hp": 180, "attack": 12, "armor": 3, "pierce": 1, "reload": 1.3, "speed": 2.0, "train_time": 40.0, "tags": [&"cavalry", &"mounted", &"melee"], "bonus": {&"barracks": 5}},
	&"war_elephant": {"cost": [170, 0, 0, 40], "hp": 600, "attack": 15, "reload": 1.0, "speed": 0.9, "train_time": 50.0, "age": Age.IRON, "area": 0.9, "tags": [&"cavalry", &"elephant"]},
	# Siege workshop
	&"stone_thrower": {"cost": [0, 180, 0, 80], "hp": 75, "attack": 50, "reload": 5.0, "range": 10.0, "min_range": 2.0, "speed": 0.8, "train_time": 60.0, "los": 12.0, "missile": &"stone", "area": 0.5, "age": Age.BRONZE, "tags": [&"siege"]},
	&"catapult": {"cost": [0, 180, 0, 80], "hp": 75, "attack": 60, "reload": 5.0, "range": 12.0, "min_range": 2.0, "speed": 0.8, "train_time": 60.0, "los": 14.0, "missile": &"stone", "area": 1.0, "tags": [&"siege"]},
	&"heavy_catapult": {"cost": [0, 180, 0, 80], "hp": 150, "attack": 60, "reload": 5.0, "range": 13.0, "min_range": 2.0, "speed": 0.8, "train_time": 60.0, "los": 15.0, "missile": &"stone", "area": 1.5, "tags": [&"siege"]},
	&"ballista": {"cost": [0, 100, 0, 80], "hp": 55, "attack": 40, "reload": 3.0, "range": 9.0, "min_range": 3.0, "speed": 0.8, "train_time": 50.0, "los": 11.0, "missile": &"bolt", "age": Age.IRON, "tags": [&"siege"]},
	&"helepolis": {"cost": [0, 100, 0, 80], "hp": 55, "attack": 40, "reload": 1.5, "range": 10.0, "min_range": 3.0, "speed": 0.8, "train_time": 50.0, "los": 12.0, "missile": &"bolt", "tags": [&"siege"]},
	# Temple
	&"priest": {"cost": [0, 0, 0, 125], "hp": 25, "range": 10.0, "speed": 0.8, "train_time": 50.0, "los": 12.0, "age": Age.BRONZE, "tags": [&"priest"]},
	# Dock
	&"fishing_boat": {"cost": [0, 50, 0, 0], "hp": 45, "speed": 1.45, "train_time": 20.0, "carry": 15, "layer": Layer.WATER, "tags": [&"ship", &"fisher"]},
	&"fishing_ship": {"cost": [0, 50, 0, 0], "hp": 75, "speed": 2.1, "train_time": 20.0, "carry": 20, "layer": Layer.WATER, "tags": [&"ship", &"fisher"]},
	&"light_transport": {"cost": [0, 150, 0, 0], "hp": 150, "speed": 1.45, "train_time": 38.0, "capacity": 5, "age": Age.TOOL, "layer": Layer.WATER, "tags": [&"ship", &"transport"]},
	&"heavy_transport": {"cost": [0, 150, 0, 0], "hp": 200, "speed": 1.8, "train_time": 38.0, "capacity": 10, "layer": Layer.WATER, "tags": [&"ship", &"transport"]},
	&"trade_boat": {"cost": [0, 100, 0, 0], "hp": 200, "speed": 1.45, "train_time": 25.0, "carry": 20, "layer": Layer.WATER, "tags": [&"ship", &"trader"]},
	&"merchant_ship": {"cost": [0, 100, 0, 0], "hp": 250, "speed": 1.8, "train_time": 25.0, "carry": 20, "layer": Layer.WATER, "tags": [&"ship", &"trader"]},
	&"scout_ship": {"cost": [0, 135, 0, 0], "hp": 120, "attack": 5, "reload": 1.4, "range": 5.0, "speed": 1.8, "los": 7.0, "missile": &"arrow", "age": Age.TOOL, "layer": Layer.WATER, "tags": [&"ship", &"warship", &"missile"]},
	&"war_galley": {"cost": [0, 135, 0, 0], "hp": 160, "attack": 8, "range": 6.0, "speed": 1.8, "los": 8.0, "missile": &"arrow", "layer": Layer.WATER, "tags": [&"ship", &"warship", &"missile"]},
	&"trireme": {"cost": [0, 135, 0, 0], "hp": 200, "attack": 12, "reload": 2.0, "range": 7.0, "speed": 1.8, "los": 9.0, "missile": &"bolt", "layer": Layer.WATER, "tags": [&"ship", &"warship", &"missile"]},
	&"catapult_trireme": {"cost": [0, 135, 0, 75], "hp": 120, "attack": 35, "reload": 5.0, "range": 9.0, "speed": 1.4, "train_time": 45.0, "los": 11.0, "missile": &"stone", "area": 0.5, "age": Age.IRON, "requires": &"catapult_trireme_tech", "layer": Layer.WATER, "tags": [&"ship", &"warship", &"siege"]},
	&"juggernaut": {"cost": [0, 135, 0, 75], "hp": 200, "attack": 35, "reload": 5.0, "range": 10.0, "speed": 1.4, "train_time": 45.0, "los": 12.0, "missile": &"stone", "area": 1.0, "layer": Layer.WATER, "tags": [&"ship", &"warship", &"siege"]},
	# Neither can be hurt; whoever stands beside them owns them.
	&"artifact": {"hp": 1, "speed": 0.8, "los": 2.0, "tags": [&"relic"]},
	# Animals: attack values and speeds are approx., food and hits to kill are not.
	&"gazelle": {"hp": 8, "speed": 1.7, "tags": [&"animal"], "food": 150, "decay": 0.25, "flees_at": 2.0},
	&"elephant": {"hp": 45, "attack": 10, "reload": 2.0, "speed": 0.9, "tags": [&"animal"], "food": 300, "decay": 0.2},
	&"lion": {"hp": 20, "attack": 2, "speed": 1.5, "tags": [&"animal"], "food": 100, "decay": 1.0, "hunts_at": 3.0},
	&"alligator": {"hp": 20, "attack": 2, "speed": 0.7, "tags": [&"animal"], "food": 100, "decay": 1.0, "hunts_at": 5.0},
}

## Spears used by hunting villagers (range approx.).
const HUNTING: Dictionary = {"attack": 4, "range": 3.0, "reload": 1.5, "missile": &"spear"}
## Gold for one load of traded goods grows with the length of the trip (approx.).
const TRADE_LOAD: int = 20
const TRADE_GOLD_PER_TILE: float = 0.75
const TRADE_GOLD_LIMITS: Vector2i = Vector2i(6, 75)
## Share of a tribute that gets lost without coinage.
const TRIBUTE_FEE: float = 0.25
const HUNT_RATE: float = 0.4725
const FARM_FOOD: int = 250
const FARM_RATE: float = 0.45

const BUILDING_DEFAULTS: Dictionary = {
	"cost": [0, 0, 0, 0], "hp": 350, "size": 3, "build_time": 30.0, "population": 0,
	"accepts": [], "trains": [], "age": Age.STONE, "needs": &"", "requires": &"",
	"attack": 0, "range": 0.0, "min_range": 0.0, "reload": 1.5, "missile": &"", "area": 0.0,
	"armor": 0, "pierce": 0, "tags": [], "bonus": {}, "multiplier": {}, "los": 5.0,
}

## accepts: kinds of sources whose goods can be dropped off here.
## needs: building the player must own first, requires: technology.
const BUILDINGS: Dictionary = {
	&"town_center": {"cost": [0, 200, 0, 0], "hp": 600, "build_time": 60.0, "los": 7.0, "population": 4, "accepts": [TREE, BERRIES, STONE_MINE, GOLD_MINE, FISH, CARCASS, FARM], "trains": [&"villager"]},
	&"house": {"cost": [0, 30, 0, 0], "hp": 75, "size": 2, "build_time": 20.0, "population": 4},
	&"granary": {"cost": [0, 120, 0, 0], "accepts": [BERRIES, FARM]},
	&"storage_pit": {"cost": [0, 120, 0, 0], "accepts": [TREE, STONE_MINE, GOLD_MINE, FISH, CARCASS]},
	&"barracks": {"cost": [0, 125, 0, 0], "trains": [&"clubman", &"short_swordsman"]},
	&"dock": {"cost": [0, 100, 0, 0], "build_time": 50.0, "accepts": [FISH], "trains": [&"fishing_boat", &"trade_boat", &"light_transport", &"scout_ship", &"catapult_trireme"]},
	&"market": {"cost": [0, 150, 0, 0], "build_time": 40.0, "age": Age.TOOL, "needs": &"granary"},
	&"farm": {"cost": [0, 75, 0, 0], "hp": 50, "age": Age.TOOL, "needs": &"market"},
	&"archery_range": {"cost": [0, 150, 0, 0], "build_time": 40.0, "age": Age.TOOL, "needs": &"barracks", "trains": [&"bowman", &"improved_bowman", &"chariot_archer", &"horse_archer", &"elephant_archer"]},
	&"stable": {"cost": [0, 150, 0, 0], "build_time": 40.0, "age": Age.TOOL, "needs": &"barracks", "trains": [&"scout", &"chariot", &"cavalry", &"war_elephant"]},
	&"government_center": {"cost": [0, 175, 0, 0], "build_time": 60.0, "age": Age.BRONZE, "needs": &"market"},
	&"temple": {"cost": [0, 200, 0, 0], "build_time": 60.0, "age": Age.BRONZE, "needs": &"market", "trains": [&"priest"]},
	&"academy": {"cost": [0, 200, 0, 0], "build_time": 60.0, "age": Age.BRONZE, "needs": &"stable", "trains": [&"hoplite"]},
	&"siege_workshop": {"cost": [0, 200, 0, 0], "build_time": 60.0, "age": Age.BRONZE, "needs": &"archery_range", "trains": [&"stone_thrower", &"ballista"]},
	&"wonder": {"cost": [0, 1000, 1000, 1000], "hp": 500, "size": 5, "build_time": 7200.0, "age": Age.IRON},
	&"ruins": {"hp": 1, "size": 2, "los": 3.0, "tags": [&"relic"]},
	&"small_wall": {"cost": [0, 0, 5, 0], "hp": 200, "size": 1, "build_time": 8.0, "age": Age.TOOL, "requires": &"small_wall_tech", "tags": [&"wall"]},
	&"medium_wall": {"cost": [0, 0, 5, 0], "hp": 300, "size": 1, "build_time": 8.0, "tags": [&"wall"]},
	&"fortification": {"cost": [0, 0, 5, 0], "hp": 400, "size": 1, "build_time": 8.0, "tags": [&"wall"]},
	&"watch_tower": {"cost": [0, 0, 150, 0], "hp": 100, "size": 2, "build_time": 80.0, "attack": 3, "range": 5.0, "los": 8.0, "missile": &"arrow", "age": Age.TOOL, "requires": &"watch_tower_tech", "tags": [&"tower", &"missile"]},
	&"sentry_tower": {"cost": [0, 0, 150, 0], "hp": 150, "size": 2, "build_time": 80.0, "attack": 4, "range": 6.0, "los": 9.0, "missile": &"arrow", "tags": [&"tower", &"missile"]},
	&"guard_tower": {"cost": [0, 0, 150, 0], "hp": 200, "size": 2, "build_time": 80.0, "attack": 6, "range": 7.0, "los": 10.0, "missile": &"arrow", "tags": [&"tower", &"missile"]},
	&"ballista_tower": {"cost": [0, 0, 150, 0], "hp": 200, "size": 2, "build_time": 80.0, "attack": 20, "range": 7.0, "los": 10.0, "reload": 3.0, "missile": &"bolt", "tags": [&"tower", &"missile"]},
}

## rate: resource units per second and villager.
const RESOURCES: Dictionary = {
	TREE: {"type": Res.WOOD, "amount": 75, "rate": 0.55},
	BERRIES: {"type": Res.FOOD, "amount": 150, "rate": 0.45},
	STONE_MINE: {"type": Res.STONE, "amount": 250, "rate": 0.5175},
	GOLD_MINE: {"type": Res.GOLD, "amount": 400, "rate": 0.5175},
	FISH: {"type": Res.FOOD, "amount": 250, "rate": 0.6},
	CARCASS: {"type": Res.FOOD, "amount": 150, "rate": HUNT_RATE},
}

## Two finished buildings from the list are needed to advance to an age.
const AGE_BUILDINGS: Dictionary = {
	Age.TOOL: [&"barracks", &"dock", &"granary", &"storage_pit"],
	Age.BRONZE: [&"archery_range", &"market", &"stable"],
	Age.IRON: [&"academy", &"government_center", &"siege_workshop", &"temple"],
}

## Effects:
##   advance: new age            upgrade: {old kind: new kind}
##   tags / kinds + add / multiply: change stats of all units and buildings with
##   a tag or of the given kinds
##   gather + rate / carry: change gathering of a resource type
##   player: {field: value} sets or adds a field of SimPlayer
const TECHS: Dictionary = {
	&"tool_age": {"at": &"town_center", "age": Age.STONE, "cost": [500, 0, 0, 0], "time": 120.0, "effects": [{"advance": Age.TOOL}]},
	&"bronze_age": {"at": &"town_center", "age": Age.TOOL, "cost": [800, 0, 0, 0], "time": 140.0, "effects": [{"advance": Age.BRONZE}]},
	&"iron_age": {"at": &"town_center", "age": Age.BRONZE, "cost": [1000, 0, 0, 800], "time": 160.0, "effects": [{"advance": Age.IRON}]},
	# Granary
	&"small_wall_tech": {"at": &"granary", "age": Age.TOOL, "cost": [50, 0, 0, 0], "time": 10.0, "effects": []},
	&"medium_wall_tech": {"at": &"granary", "age": Age.BRONZE, "cost": [180, 0, 50, 0], "time": 60.0, "needs": &"small_wall_tech", "effects": [{"upgrade": {&"small_wall": &"medium_wall"}}]},
	&"fortification_tech": {"at": &"granary", "age": Age.IRON, "cost": [300, 0, 175, 0], "time": 75.0, "needs": &"medium_wall_tech", "effects": [{"upgrade": {&"medium_wall": &"fortification"}}]},
	&"watch_tower_tech": {"at": &"granary", "age": Age.TOOL, "cost": [50, 0, 0, 0], "time": 10.0, "effects": []},
	&"sentry_tower_tech": {"at": &"granary", "age": Age.BRONZE, "cost": [120, 0, 50, 0], "time": 30.0, "needs": &"watch_tower_tech", "effects": [{"upgrade": {&"watch_tower": &"sentry_tower"}}]},
	&"guard_tower_tech": {"at": &"granary", "age": Age.IRON, "cost": [300, 0, 100, 0], "time": 75.0, "needs": &"sentry_tower_tech", "effects": [{"upgrade": {&"sentry_tower": &"guard_tower"}}]},
	&"ballista_tower_tech": {"at": &"granary", "age": Age.IRON, "cost": [1800, 0, 750, 0], "time": 150.0, "needs": &"guard_tower_tech", "also": &"ballistics", "effects": [{"upgrade": {&"guard_tower": &"ballista_tower"}}]},
	# Storage pit
	&"toolworking": {"at": &"storage_pit", "age": Age.TOOL, "cost": [100, 0, 0, 0], "time": 30.0, "effects": [{"tags": [&"melee"], "add": {"attack": 2}}]},
	&"metalworking": {"at": &"storage_pit", "age": Age.BRONZE, "cost": [200, 0, 0, 120], "time": 85.0, "needs": &"toolworking", "effects": [{"tags": [&"melee"], "add": {"attack": 2}}]},
	&"metallurgy": {"at": &"storage_pit", "age": Age.IRON, "cost": [300, 0, 0, 180], "time": 100.0, "needs": &"metalworking", "effects": [{"tags": [&"melee"], "add": {"attack": 3}}]},
	&"leather_infantry": {"at": &"storage_pit", "age": Age.TOOL, "cost": [75, 0, 0, 0], "time": 30.0, "effects": [{"tags": [&"infantry"], "add": {"armor": 2}}]},
	&"scale_infantry": {"at": &"storage_pit", "age": Age.BRONZE, "cost": [100, 0, 0, 50], "time": 60.0, "needs": &"leather_infantry", "effects": [{"tags": [&"infantry"], "add": {"armor": 2}}]},
	&"chain_infantry": {"at": &"storage_pit", "age": Age.IRON, "cost": [125, 0, 0, 100], "time": 75.0, "needs": &"scale_infantry", "effects": [{"tags": [&"infantry"], "add": {"armor": 2}}]},
	&"leather_archers": {"at": &"storage_pit", "age": Age.TOOL, "cost": [100, 0, 0, 0], "time": 30.0, "effects": [{"tags": [&"archer"], "add": {"armor": 2}}]},
	&"scale_archers": {"at": &"storage_pit", "age": Age.BRONZE, "cost": [125, 0, 0, 50], "time": 60.0, "needs": &"leather_archers", "effects": [{"tags": [&"archer"], "add": {"armor": 2}}]},
	&"chain_archers": {"at": &"storage_pit", "age": Age.IRON, "cost": [150, 0, 0, 100], "time": 75.0, "needs": &"scale_archers", "effects": [{"tags": [&"archer"], "add": {"armor": 2}}]},
	&"leather_cavalry": {"at": &"storage_pit", "age": Age.TOOL, "cost": [125, 0, 0, 0], "time": 30.0, "effects": [{"tags": [&"cavalry"], "add": {"armor": 2}}]},
	&"scale_cavalry": {"at": &"storage_pit", "age": Age.BRONZE, "cost": [150, 0, 0, 50], "time": 60.0, "needs": &"leather_cavalry", "effects": [{"tags": [&"cavalry"], "add": {"armor": 2}}]},
	&"chain_cavalry": {"at": &"storage_pit", "age": Age.IRON, "cost": [175, 0, 0, 100], "time": 75.0, "needs": &"scale_cavalry", "effects": [{"tags": [&"cavalry"], "add": {"armor": 2}}]},
	&"bronze_shield": {"at": &"storage_pit", "age": Age.BRONZE, "cost": [150, 0, 0, 180], "time": 50.0, "effects": [{"tags": [&"infantry"], "add": {"pierce": 1}}]},
	&"iron_shield": {"at": &"storage_pit", "age": Age.IRON, "cost": [200, 0, 0, 320], "time": 75.0, "needs": &"bronze_shield", "effects": [{"tags": [&"infantry"], "add": {"pierce": 1}}]},
	# Market
	&"woodworking": {"at": &"market", "age": Age.TOOL, "cost": [120, 75, 0, 0], "time": 60.0, "effects": [{"gather": Res.WOOD, "rate": 0.2, "carry": 2}, {"tags": [&"missile"], "add": {"range": 1.0}}]},
	&"artisanship": {"at": &"market", "age": Age.BRONZE, "cost": [170, 150, 0, 0], "time": 80.0, "needs": &"woodworking", "effects": [{"gather": Res.WOOD, "rate": 0.2, "carry": 2}, {"tags": [&"missile"], "add": {"range": 1.0}}]},
	&"craftsmanship": {"at": &"market", "age": Age.IRON, "cost": [240, 200, 0, 0], "time": 100.0, "needs": &"artisanship", "effects": [{"gather": Res.WOOD, "rate": 0.2, "carry": 2}, {"tags": [&"missile"], "add": {"range": 1.0}}]},
	&"stone_mining": {"at": &"market", "age": Age.TOOL, "cost": [100, 0, 50, 0], "time": 30.0, "effects": [{"gather": Res.STONE, "rate": 0.3, "carry": 3}]},
	&"siegecraft": {"at": &"market", "age": Age.IRON, "cost": [190, 0, 100, 0], "time": 60.0, "needs": &"stone_mining", "effects": [{"gather": Res.STONE, "rate": 0.3, "carry": 3}, {"player": {"has_siegecraft": true}}]},
	&"gold_mining": {"at": &"market", "age": Age.TOOL, "cost": [120, 100, 0, 0], "time": 50.0, "effects": [{"gather": Res.GOLD, "rate": 0.3, "carry": 3}]},
	&"coinage": {"at": &"market", "age": Age.IRON, "cost": [200, 0, 0, 120], "time": 60.0, "needs": &"gold_mining", "effects": [{"gather": Res.GOLD, "rate": 0.25, "carry": 0}, {"player": {"has_coinage": true}}]},
	&"domestication": {"at": &"market", "age": Age.TOOL, "cost": [200, 50, 0, 0], "time": 40.0, "effects": [{"player": {"farm_food": 75}}]},
	&"plow": {"at": &"market", "age": Age.BRONZE, "cost": [250, 75, 0, 0], "time": 75.0, "needs": &"domestication", "effects": [{"player": {"farm_food": 75}}]},
	&"irrigation": {"at": &"market", "age": Age.IRON, "cost": [300, 100, 0, 0], "time": 100.0, "needs": &"plow", "effects": [{"player": {"farm_food": 75}}]},
	&"wheel": {"at": &"market", "age": Age.BRONZE, "cost": [175, 75, 0, 0], "time": 75.0, "effects": [{"tags": [&"villager"], "add": {"speed": 0.7}}]},
	# Government center
	&"writing": {"at": &"government_center", "age": Age.BRONZE, "cost": [200, 0, 0, 75], "time": 60.0, "effects": [{"player": {"has_writing": true}}]},
	&"architecture": {"at": &"government_center", "age": Age.BRONZE, "cost": [150, 175, 0, 0], "time": 50.0, "effects": [{"player": {"build_speed": 0.5}}, {"tags": [&"building"], "multiply": {"hp": 1.2}}]},
	&"nobility": {"at": &"government_center", "age": Age.BRONZE, "cost": [175, 0, 0, 120], "time": 70.0, "effects": [{"tags": [&"mounted"], "multiply": {"hp": 1.15}}]},
	&"aristocracy": {"at": &"government_center", "age": Age.IRON, "cost": [175, 0, 0, 150], "time": 60.0, "effects": [{"tags": [&"academy"], "multiply": {"speed": 1.25}}]},
	&"alchemy": {"at": &"government_center", "age": Age.IRON, "cost": [250, 0, 0, 200], "time": 100.0, "effects": [{"tags": [&"missile", &"siege"], "add": {"attack": 1}}]},
	&"ballistics": {"at": &"government_center", "age": Age.IRON, "cost": [200, 0, 0, 50], "time": 60.0, "effects": [{"player": {"has_ballistics": true}}]},
	&"engineering": {"at": &"government_center", "age": Age.IRON, "cost": [200, 100, 0, 0], "time": 70.0, "effects": [{"tags": [&"siege"], "add": {"range": 2.0}}]},
	# Barracks
	&"axe": {"at": &"barracks", "age": Age.TOOL, "cost": [100, 0, 0, 0], "time": 40.0, "effects": [{"upgrade": {&"clubman": &"axeman"}}]},
	&"shortsword": {"at": &"barracks", "age": Age.BRONZE, "cost": [120, 0, 0, 50], "time": 50.0, "needs": &"axe", "effects": []},
	&"broadsword": {"at": &"barracks", "age": Age.BRONZE, "cost": [140, 0, 0, 50], "time": 80.0, "needs": &"shortsword", "effects": [{"upgrade": {&"short_swordsman": &"broad_swordsman"}}]},
	&"longsword": {"at": &"barracks", "age": Age.IRON, "cost": [160, 0, 0, 50], "time": 90.0, "needs": &"broadsword", "effects": [{"upgrade": {&"broad_swordsman": &"long_swordsman"}}]},
	&"legion_tech": {"at": &"barracks", "age": Age.IRON, "cost": [1400, 0, 0, 600], "time": 150.0, "needs": &"longsword", "also": &"fanaticism", "effects": [{"upgrade": {&"long_swordsman": &"legion"}}]},
	# Archery range
	&"improved_bow": {"at": &"archery_range", "age": Age.BRONZE, "cost": [140, 80, 0, 0], "time": 60.0, "effects": []},
	&"composite_bow": {"at": &"archery_range", "age": Age.BRONZE, "cost": [180, 100, 0, 0], "time": 85.0, "needs": &"improved_bow", "effects": [{"upgrade": {&"improved_bowman": &"composite_bowman"}}]},
	&"heavy_horse_archer_tech": {"at": &"archery_range", "age": Age.IRON, "cost": [1750, 0, 0, 800], "time": 150.0, "also": &"chain_archers", "effects": [{"upgrade": {&"horse_archer": &"heavy_horse_archer"}}]},
	# Stable
	&"heavy_cavalry_tech": {"at": &"stable", "age": Age.IRON, "cost": [350, 0, 0, 125], "time": 90.0, "effects": [{"upgrade": {&"cavalry": &"heavy_cavalry"}}]},
	&"cataphract_tech": {"at": &"stable", "age": Age.IRON, "cost": [2000, 0, 0, 850], "time": 150.0, "needs": &"heavy_cavalry_tech", "also": &"metallurgy", "effects": [{"upgrade": {&"heavy_cavalry": &"cataphract"}}]},
	# Siege workshop
	&"catapult_tech": {"at": &"siege_workshop", "age": Age.IRON, "cost": [300, 250, 0, 0], "time": 100.0, "effects": [{"upgrade": {&"stone_thrower": &"catapult"}}]},
	&"heavy_catapult_tech": {"at": &"siege_workshop", "age": Age.IRON, "cost": [1800, 900, 0, 0], "time": 150.0, "needs": &"catapult_tech", "also": &"siegecraft", "effects": [{"upgrade": {&"catapult": &"heavy_catapult"}}]},
	&"helepolis_tech": {"at": &"siege_workshop", "age": Age.IRON, "cost": [1500, 1000, 0, 0], "time": 150.0, "also": &"craftsmanship", "effects": [{"upgrade": {&"ballista": &"helepolis"}}]},
	# Academy
	&"phalanx_tech": {"at": &"academy", "age": Age.IRON, "cost": [300, 0, 0, 100], "time": 90.0, "effects": [{"upgrade": {&"hoplite": &"phalanx"}}]},
	&"centurion_tech": {"at": &"academy", "age": Age.IRON, "cost": [1800, 0, 0, 700], "time": 150.0, "needs": &"phalanx_tech", "also": &"aristocracy", "effects": [{"upgrade": {&"phalanx": &"centurion"}}]},
	# Dock
	&"fishing_ship_tech": {"at": &"dock", "age": Age.BRONZE, "cost": [50, 100, 0, 0], "time": 15.0, "effects": [{"upgrade": {&"fishing_boat": &"fishing_ship"}}]},
	&"merchant_ship_tech": {"at": &"dock", "age": Age.BRONZE, "cost": [200, 75, 0, 0], "time": 30.0, "effects": [{"upgrade": {&"trade_boat": &"merchant_ship"}}]},
	&"war_galley_tech": {"at": &"dock", "age": Age.BRONZE, "cost": [150, 75, 0, 0], "time": 38.0, "effects": [{"upgrade": {&"scout_ship": &"war_galley"}}]},
	&"trireme_tech": {"at": &"dock", "age": Age.IRON, "cost": [250, 100, 0, 0], "time": 40.0, "needs": &"war_galley_tech", "effects": [{"upgrade": {&"war_galley": &"trireme"}}]},
	&"heavy_transport_tech": {"at": &"dock", "age": Age.IRON, "cost": [150, 125, 0, 0], "time": 38.0, "effects": [{"upgrade": {&"light_transport": &"heavy_transport"}}]},
	&"catapult_trireme_tech": {"at": &"dock", "age": Age.IRON, "cost": [300, 100, 0, 0], "time": 50.0, "needs": &"trireme_tech", "effects": []},
	&"juggernaut_tech": {"at": &"dock", "age": Age.IRON, "cost": [2000, 900, 0, 0], "time": 150.0, "needs": &"catapult_trireme_tech", "also": &"engineering", "effects": [{"upgrade": {&"catapult_trireme": &"juggernaut"}}]},
	# Temple
	&"astrology": {"at": &"temple", "age": Age.BRONZE, "cost": [0, 0, 0, 150], "time": 50.0, "effects": [{"player": {"conversion_bonus": 0.3}}]},
	&"mysticism": {"at": &"temple", "age": Age.BRONZE, "cost": [0, 0, 0, 120], "time": 50.0, "effects": [{"tags": [&"priest"], "multiply": {"hp": 2.0}}]},
	&"polytheism": {"at": &"temple", "age": Age.BRONZE, "cost": [0, 0, 0, 120], "time": 50.0, "effects": [{"tags": [&"priest"], "multiply": {"speed": 1.4}}]},
	&"fanaticism": {"at": &"temple", "age": Age.IRON, "cost": [0, 0, 0, 150], "time": 60.0, "effects": [{"player": {"faith_rate": 1.0}}]},
	&"monotheism": {"at": &"temple", "age": Age.IRON, "cost": [0, 0, 0, 350], "time": 75.0, "effects": [{"player": {"has_monotheism": true}}]},
	&"afterlife": {"at": &"temple", "age": Age.IRON, "cost": [0, 0, 0, 275], "time": 75.0, "effects": [{"tags": [&"priest"], "add": {"range": 3.0}}]},
	&"jihad": {"at": &"temple", "age": Age.IRON, "cost": [0, 0, 0, 120], "time": 60.0, "effects": [{"tags": [&"villager"], "add": {"hp": 40, "attack": 7, "speed": 0.32, "carry": -8}}]},
}
