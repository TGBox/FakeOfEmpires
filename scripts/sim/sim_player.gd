class_name SimPlayer
extends RefCounted

var stock: Array[int] = [0, 0, 0, 0]
var population: int = 0
var housing: int = 0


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
