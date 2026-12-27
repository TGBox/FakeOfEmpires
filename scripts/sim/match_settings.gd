class_name MatchSettings
extends RefCounted

## Everything that is chosen before a match starts.

enum MapType { INLAND, COASTAL, CONTINENTAL, MEDITERRANEAN, DESERT, HIGHLAND, LARGE_ISLANDS, SMALL_ISLANDS }
enum Victory { STANDARD, CONQUEST }
enum Stock { LOW, MEDIUM, HIGH, DEATHMATCH }
enum Difficulty { EASIEST, EASY, MEDIUM, HARD, HARDEST }

const SIZES: Array[int] = [72, 96, 120, 144]
const MAX_PLAYERS: int = 8
## Medium and high are approx., the others follow the original.
const STOCKS: Array = [[200, 200, 150, 0], [500, 500, 300, 200], [1000, 1000, 600, 500], [20000, 20000, 20000, 10000]]

var map_seed: int = 1
var map_size: int = 96
var map_type: MapType = MapType.COASTAL
var victory: Victory = Victory.STANDARD
var stock: Stock = Stock.LOW
var start_age: int = GameData.Age.STONE
var difficulty: Difficulty = Difficulty.EASY
## Campaign mission this match belongs to, if any.
var campaign: StringName = &""
var mission: int = 0
## Name of the scenario file, if any.
var scenario: String = ""
## Players of an edited scenario, see ScenarioBuilder.
var roster: Array[Dictionary] = []
## Title and introduction of a scenario.
var title: String = ""
var briefing: String = ""
var hint: String = ""
var is_nomad: bool = false
var is_map_revealed: bool = false
## One team number per player; player 0 is the person at the screen.
var teams: Array[int] = [0, 1]
## The first players are people, the others are controlled by the computer.
var humans: int = 1
## Names of the people in a network match.
var names: Array[String] = []
## Player who sits at this computer. The only value that differs between
## computers in a network match.
var person: int = 0
## One civilization per player. Players without an entry get the complete
## technology tree.
var civs: Array[StringName] = []


func has_islands() -> bool:
	return map_type == MapType.LARGE_ISLANDS or map_type == MapType.SMALL_ISLANDS


static func single_player(new_seed: int, size: int = 96) -> MatchSettings:
	var settings: MatchSettings = MatchSettings.new()
	settings.map_seed = new_seed
	settings.map_size = size
	settings.teams = [0]
	return settings
