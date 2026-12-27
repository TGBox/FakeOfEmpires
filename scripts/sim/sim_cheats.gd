class_name SimCheats
extends RefCounted

## The secret words of the original game. They only work when playing alone.

const COMMAND: StringName = &"cheat"
const AMOUNT: int = 1000
const GIFTS: Dictionary = {
	"pepperoni pizza": GameData.Res.FOOD, "woodstock": GameData.Res.WOOD, "quarry": GameData.Res.STONE, "coinage": GameData.Res.GOLD,
}
const WORDS: Array[String] = ["reveal map", "no fog", "steroids", "home run", "resign", "diediedie", "hoyohoyo"]


## Written words without regard to upper and lower case, or "" for other text.
static func recognise(text: String) -> String:
	text = text.strip_edges().to_lower()
	return text if GIFTS.has(text) or text in WORDS else ""


static func apply(world: SimWorld, index: int, code: String) -> void:
	var player: SimPlayer = world.players[index]
	if GIFTS.has(code):
		player.stock[GIFTS[code]] += AMOUNT
		return
	match code:
		"reveal map":
			if player.vision != null:
				player.vision.explore_all()
		"no fog":
			if player.vision != null:
				player.vision.is_unlimited = true
		"steroids":
			player.is_hurried = not player.is_hurried
		"home run":
			world.finish(player.team, &"cheat")
		"resign":
			_destroy(world, func(other: int) -> bool: return other == index)
		"diediedie":
			_destroy(world, func(other: int) -> bool: return world.is_hostile(index, other))
		"hoyohoyo":
			var priest: Dictionary = player.stats(GameData.PRIEST)
			priest["speed"] *= 2.0
			priest["hp"] += 600
			for unit: SimUnit in world.units.values():
				if unit.player == index and unit.kind == GameData.PRIEST:
					unit.max_hp += 600
					unit.hp += 600


static func _destroy(world: SimWorld, is_target: Callable) -> void:
	for entity: SimEntity in world.units.values() + world.buildings.values():
		if entity.player >= 0 and not entity.kind in GameData.RELICS and is_target.call(entity.player) and world.get_entity(entity.id) != null:
			world.kill(entity)
