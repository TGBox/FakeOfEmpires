class_name CivData
extends RefCounted

## The twelve civilizations: bonuses in the form of technology effects and
## everything their technology tree lacks. Values follow published AoE1
## tables; lines marked "approx." are estimates.

const RANDOM: StringName = &"random"

## Building style of a civilization.
enum Style { EGYPTIAN, GREEK, BABYLONIAN, ASIAN }

const CIVS: Dictionary = {
	&"assyrian": {
		"style": Style.BABYLONIAN, "wonder": Style.EGYPTIAN,
		"effects": [
			{"kinds": [&"bowman", &"improved_bowman", &"composite_bowman", &"chariot_archer", &"horse_archer", &"heavy_horse_archer"], "multiply": {"reload": 1.0 / 1.4}},
			{"tags": [&"villager"], "multiply": {"speed": 1.3}},
		],
		"missing": [
			&"phalanx_tech", &"centurion_tech", &"improved_bow", &"composite_bow", &"elephant_archer", &"heavy_horse_archer_tech", &"war_elephant",
			&"heavy_transport_tech", &"catapult_trireme_tech", &"juggernaut_tech", &"architecture", &"bronze_shield", &"nobility", &"alchemy",
			&"aristocracy", &"chain_infantry", &"chain_archers", &"chain_cavalry", &"engineering", &"iron_shield",
		],
	},
	&"babylonian": {
		"style": Style.BABYLONIAN, "wonder": Style.BABYLONIAN,
		"effects": [
			{"tags": [&"wall", &"tower"], "multiply": {"hp": 2.0}},
			{"player": {"faith_rate": 0.6}},
			{"gather": GameData.Res.STONE, "rate": 0.3, "carry": 0},
		],
		"missing": [
			&"phalanx_tech", &"centurion_tech", &"elephant_archer", &"heavy_horse_archer_tech", &"heavy_cavalry_tech", &"cataphract_tech", &"war_elephant",
			&"ballista", &"helepolis_tech", &"heavy_transport_tech", &"trireme_tech", &"catapult_trireme_tech", &"juggernaut_tech",
			&"chain_infantry", &"chain_archers", &"chain_cavalry", &"iron_shield", &"metallurgy",
		],
	},
	&"choson": {
		"style": Style.ASIAN, "wonder": Style.ASIAN,
		"effects": [
			{"kinds": [&"long_swordsman", &"legion"], "add": {"hp": 80}},
			{"tags": [&"tower"], "add": {"range": 2.0}},
			{"tags": [&"priest"], "multiply": {"cost": 0.7}},
		],
		"missing": [
			&"phalanx_tech", &"centurion_tech", &"chariot_archer", &"composite_bow", &"elephant_archer", &"heavy_horse_archer_tech", &"chariot", &"war_elephant",
			&"catapult_tech", &"heavy_catapult_tech", &"heavy_transport_tech", &"catapult_trireme_tech", &"juggernaut_tech", &"nobility", &"alchemy",
			&"aristocracy", &"chain_infantry", &"chain_archers", &"chain_cavalry", &"engineering", &"iron_shield",
		],
	},
	&"egyptian": {
		"style": Style.EGYPTIAN, "wonder": Style.EGYPTIAN,
		"effects": [
			{"gather": GameData.Res.GOLD, "rate": 0.2, "carry": 0},
			{"tags": [&"chariot"], "multiply": {"hp": 1.33}},
			{"tags": [&"priest"], "add": {"range": 3.0}},
		],
		"missing": [
			&"broadsword", &"longsword", &"legion_tech", &"phalanx_tech", &"centurion_tech", &"horse_archer", &"heavy_horse_archer_tech",
			&"cavalry", &"heavy_cavalry_tech", &"cataphract_tech", &"ballista", &"helepolis_tech", &"catapult_tech", &"heavy_catapult_tech",
			&"bronze_shield", &"coinage", &"iron_shield", &"siegecraft",
		],
	},
	&"greek": {
		"style": Style.GREEK, "wonder": Style.GREEK,
		"effects": [
			{"tags": [&"academy", &"warship"], "multiply": {"speed": 1.3}},
		],
		"missing": [
			&"broadsword", &"longsword", &"legion_tech", &"chariot_archer", &"improved_bow", &"composite_bow", &"elephant_archer", &"horse_archer",
			&"heavy_horse_archer_tech", &"chariot", &"cataphract_tech", &"war_elephant", &"jihad", &"metallurgy", &"monotheism",
		],
	},
	&"hittite": {
		"style": Style.BABYLONIAN, "wonder": Style.BABYLONIAN,
		"effects": [
			{"kinds": [&"stone_thrower", &"catapult", &"heavy_catapult"], "multiply": {"hp": 2.0}},
			{"tags": [&"archer"], "add": {"attack": 1}},
			{"tags": [&"warship"], "add": {"range": 4.0}},
		],
		"missing": [
			&"longsword", &"legion_tech", &"improved_bow", &"composite_bow", &"heavy_cavalry_tech", &"cataphract_tech", &"ballista", &"helepolis_tech",
			&"fishing_ship_tech", &"trireme_tech", &"heavy_transport_tech", &"catapult_trireme_tech", &"juggernaut_tech",
			&"mysticism", &"polytheism", &"afterlife", &"fanaticism", &"jihad", &"monotheism",
		],
	},
	&"minoan": {
		"style": Style.GREEK, "wonder": Style.GREEK,
		"effects": [
			{"tags": [&"ship"], "multiply": {"cost": 0.7}},
			{"kinds": [&"composite_bowman"], "add": {"range": 2.0}},
			# A quarter of a plain farm (approx.).
			{"player": {"farm_food": 63}},
		],
		"missing": [
			&"legion_tech", &"chariot_archer", &"elephant_archer", &"horse_archer", &"heavy_horse_archer_tech", &"heavy_cavalry_tech", &"cataphract_tech",
			&"fortification_tech", &"guard_tower_tech", &"ballista_tower_tech", &"astrology", &"mysticism", &"afterlife", &"fanaticism", &"jihad", &"monotheism",
		],
	},
	&"persian": {
		"style": Style.BABYLONIAN, "wonder": Style.BABYLONIAN,
		"effects": [
			{"player": {"hunt_rate": 0.3, "farm_food": -75}},
			{"tags": [&"elephant"], "multiply": {"speed": 1.5}},
			{"kinds": [&"trireme"], "multiply": {"reload": 1.0 / 1.5}},
		],
		"missing": [
			&"academy", &"phalanx_tech", &"centurion_tech", &"chariot_archer", &"chariot", &"ballista", &"helepolis_tech", &"heavy_catapult_tech",
			&"ballista_tower_tech", &"artisanship", &"plow", &"wheel", &"aristocracy", &"ballistics", &"coinage", &"craftsmanship", &"irrigation", &"siegecraft",
		],
	},
	&"phoenician": {
		"style": Style.GREEK, "wonder": Style.GREEK,
		"effects": [
			{"tags": [&"elephant"], "multiply": {"cost": 0.75}},
			{"kinds": [&"catapult_trireme", &"juggernaut"], "multiply": {"reload": 1.0 / 1.65}},
			# "+2 woodcutting" is read as three tenths faster work (approx.).
			{"gather": GameData.Res.WOOD, "rate": 0.3, "carry": 0},
		],
		"missing": [
			&"horse_archer", &"heavy_horse_archer_tech", &"heavy_cavalry_tech", &"cataphract_tech", &"ballista", &"helepolis_tech", &"catapult_tech",
			&"heavy_catapult_tech", &"architecture", &"chain_infantry", &"chain_archers", &"chain_cavalry", &"metallurgy", &"siegecraft",
		],
	},
	&"shang": {
		"style": Style.ASIAN, "wonder": Style.ASIAN,
		"effects": [
			{"tags": [&"villager"], "multiply": {"cost": 0.7}},
			{"tags": [&"wall"], "multiply": {"hp": 2.0}},
		],
		"missing": [
			&"longsword", &"legion_tech", &"phalanx_tech", &"centurion_tech", &"elephant_archer", &"war_elephant", &"heavy_catapult_tech",
			&"heavy_transport_tech", &"trireme_tech", &"catapult_trireme_tech", &"juggernaut_tech", &"ballista_tower_tech",
			&"alchemy", &"aristocracy", &"ballistics", &"coinage", &"engineering", &"siegecraft",
		],
	},
	&"sumerian": {
		"style": Style.EGYPTIAN, "wonder": Style.EGYPTIAN,
		"effects": [
			{"tags": [&"villager"], "add": {"hp": 15}},
			{"kinds": [&"stone_thrower", &"catapult", &"heavy_catapult"], "multiply": {"reload": 1.0 / 1.5}},
			{"player": {"farm_food": GameData.FARM_FOOD}},
		],
		"missing": [
			&"legion_tech", &"improved_bow", &"composite_bow", &"elephant_archer", &"cavalry", &"heavy_cavalry_tech", &"cataphract_tech", &"ballista", &"helepolis_tech",
			&"merchant_ship_tech", &"heavy_transport_tech", &"catapult_trireme_tech", &"juggernaut_tech", &"astrology", &"afterlife", &"coinage",
			&"craftsmanship", &"fanaticism", &"iron_shield", &"jihad", &"metallurgy", &"monotheism",
		],
	},
	&"yamato": {
		"style": Style.ASIAN, "wonder": Style.ASIAN,
		"effects": [
			{"kinds": [&"horse_archer", &"heavy_horse_archer", &"scout", &"cavalry", &"heavy_cavalry", &"cataphract"], "multiply": {"cost": 0.75}},
			{"tags": [&"villager"], "multiply": {"speed": 1.3}},
			{"tags": [&"ship"], "multiply": {"hp": 1.3}},
		],
		"missing": [
			&"broadsword", &"longsword", &"legion_tech", &"chariot_archer", &"elephant_archer", &"chariot", &"war_elephant", &"ballista", &"helepolis_tech",
			&"catapult_tech", &"heavy_catapult_tech", &"fortification_tech", &"guard_tower_tech", &"ballista_tower_tech",
			&"astrology", &"mysticism", &"fanaticism", &"jihad", &"monotheism",
		],
	},
}


static func style_of(civ: StringName) -> int:
	return CIVS[civ]["style"] if CIVS.has(civ) else Style.BABYLONIAN


static func wonder_style_of(civ: StringName) -> int:
	return CIVS[civ]["wonder"] if CIVS.has(civ) else Style.BABYLONIAN
