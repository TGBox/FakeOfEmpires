class_name SimProjectile
extends RefCounted

## An arrow, spear, bolt or stone in flight.

var kind: StringName = &"arrow"
var origin: Vector2 = Vector2.ZERO
var goal: Vector2 = Vector2.ZERO
var duration: float = 1.0
var elapsed: float = 0.0
var shooter_id: int = 0
var player: int = 0
var target_id: int = 0
var attack: int = 0
var area: float = 0.0
var bonus: Dictionary = {}
var multiplier: Dictionary = {}
