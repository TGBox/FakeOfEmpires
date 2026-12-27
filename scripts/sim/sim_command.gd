class_name SimCommand
extends RefCounted

## Checks commands that arrive from other computers before they are executed.

const FIELDS: Dictionary = {
	&"move": {"units": TYPE_ARRAY, "position": TYPE_VECTOR2},
	&"interact": {"units": TYPE_ARRAY, "target": TYPE_INT},
	&"build": {"units": TYPE_ARRAY, "kind": TYPE_STRING_NAME, "cells": TYPE_ARRAY},
	&"stop": {"units": TYPE_ARRAY},
	&"hold": {"units": TYPE_ARRAY},
	&"goods": {"units": TYPE_ARRAY, "resource": TYPE_INT},
	&"tribute": {"receiver": TYPE_INT, "resource": TYPE_INT, "amount": TYPE_INT},
	&"train": {"building": TYPE_INT, "kind": TYPE_STRING_NAME},
	&"research": {"building": TYPE_INT, "tech": TYPE_STRING_NAME},
	&"cancel": {"building": TYPE_INT},
	&"delete": {"target": TYPE_INT},
}


static func is_valid(world: SimWorld, command: Dictionary) -> bool:
	var fields: Dictionary = FIELDS.get(command.get("type"), {})
	if fields.is_empty():
		return false
	for field: String in fields:
		if typeof(command.get(field)) != fields[field]:
			return false
	if command.has("units") and not command["units"].all(func(id: Variant) -> bool: return id is int):
		return false
	if command.has("cells") and not command["cells"].all(func(cell: Variant) -> bool: return cell is Vector2i and world.map.in_bounds(cell)):
		return false
	match command["type"]:
		&"move":
			return Rect2(Vector2.ZERO, Vector2.ONE * world.map.size).has_point(command["position"])
		&"build":
			return GameData.BUILDINGS.has(command["kind"])
		&"train":
			return GameData.UNITS.has(command["kind"])
		&"research":
			return GameData.TECHS.has(command["tech"])
		&"goods":
			return command["resource"] >= 0 and command["resource"] < GameData.RESOURCE_COUNT
		&"tribute":
			return command["receiver"] >= 0 and command["receiver"] < world.players.size() and command["resource"] >= 0 \
				and command["resource"] < GameData.RESOURCE_COUNT and command["amount"] > 0
	return true
