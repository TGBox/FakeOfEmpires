class_name SimTrade
extends RefCounted

## Trade ships that carry goods to foreign docks for gold, and tributes.

const GOODS: StringName = &"goods"
const GOLD: StringName = &"trade_gold"


static func can_trade(world: SimWorld, ship: SimUnit, target: SimEntity) -> bool:
	return world.has_tag(ship, &"trader") and target.kind == GameData.DOCK and (target as SimBuilding).is_complete \
			and target.player >= 0 and target.player != ship.player


## Starts the route between the closest own dock and a foreign one.
static func order(world: SimWorld, ship: SimUnit, foreign: SimBuilding) -> void:
	var home: SimBuilding = null
	for building: SimBuilding in world.buildings.values():
		if building.kind == GameData.DOCK and building.player == ship.player and building.is_complete:
			if home == null or building.center().distance_to(ship.position) < home.center().distance_to(ship.position):
				home = building
	if home == null:
		world.notice.emit(ship.player, &"no_dock")
		return
	world._reset_order(ship)
	ship.order = SimUnit.Order.TRADE
	ship.trade_home = home.id
	ship.trade_goal = foreign.id
	_sail(world, ship, ship.carry_kind == GOODS and ship.carry_amount > 0)


static func _sail(world: SimWorld, ship: SimUnit, is_outbound: bool) -> void:
	ship.target_id = ship.trade_goal if is_outbound else ship.trade_home
	var dock: SimBuilding = world.buildings.get(ship.target_id)
	if dock == null:
		world.stop(ship)
	elif not world._walk_to_target(ship, dock.rect):
		world.give_up(ship)


## The ship lies beside one of its two docks.
static func arrive(world: SimWorld, ship: SimUnit) -> void:
	var owner: SimPlayer = world.owner_of(ship)
	if ship.target_id == ship.trade_goal:
		var home: SimBuilding = world.buildings.get(ship.trade_home)
		if home == null:
			world.stop(ship)
			return
		ship.carry_amount = load_value(home, world.buildings[ship.trade_goal])
		ship.carry_type = GameData.Res.GOLD
		ship.carry_kind = GOLD
		_sail(world, ship, false)
		return
	if ship.carry_kind == GOLD:
		owner.stock[GameData.Res.GOLD] += ship.carry_amount
		owner.gathered[GameData.Res.GOLD] += ship.carry_amount
	ship.carry_amount = 0
	if owner.stock[ship.trade_type] < GameData.TRADE_LOAD:
		world.notice.emit(ship.player, &"no_goods")
		world.stop(ship)
		return
	owner.stock[ship.trade_type] -= GameData.TRADE_LOAD
	ship.carry_type = ship.trade_type
	ship.carry_kind = GOODS
	ship.carry_amount = GameData.TRADE_LOAD
	_sail(world, ship, true)


## Gold for one load between two docks.
static func load_value(home: SimBuilding, foreign: SimBuilding) -> int:
	var distance: float = home.center().distance_to(foreign.center())
	return clampi(roundi(distance * GameData.TRADE_GOLD_PER_TILE), GameData.TRADE_GOLD_LIMITS.x, GameData.TRADE_GOLD_LIMITS.y)


static func pay_tribute(world: SimWorld, player: int, receiver: int, type: int, amount: int) -> void:
	var owner: SimPlayer = world.players[player]
	if receiver == player or receiver < 0 or receiver >= world.players.size() or amount <= 0 or not world.has_building(&"market", player):
		return
	var fee: int = 0 if owner.has_coinage else ceili(amount * GameData.TRIBUTE_FEE)
	if world.players[receiver].is_defeated or owner.stock[type] < amount + fee:
		return
	owner.stock[type] -= amount + fee
	world.players[receiver].stock[type] += amount
	world.notice.emit(receiver, &"tribute_received")
