class_name WorldView
extends Node2D

## Shows a SimWorld. It reads the simulation but never changes it.

const SPRITES: String = "res://assets/sprites/"
const TERRAIN_SHADER: Shader = preload("res://assets/materials/terrain.gdshader")
const VARIANTS: Dictionary = {
	GameData.TREE: ["tree_0", "tree_1", "tree_2", "tree_3", "tree_4"],
	GameData.BERRIES: ["berries_0", "berries_1"],
	GameData.GOLD_MINE: ["gold_0", "gold_1"],
	GameData.STONE_MINE: ["stone_0", "stone_1"],
	GameData.FISH: ["fish_0", "fish_1"],
}
const WORK_ANIMATIONS: Dictionary = {
	GameData.TREE: &"chop",
	GameData.BERRIES: &"forage",
	GameData.GOLD_MINE: &"mine",
	GameData.STONE_MINE: &"mine",
	GameData.FISH: &"forage",
	GameData.CARCASS: &"forage",
	GameData.FARM: &"farm",
}
const TEAM_SHADER: Shader = preload("res://assets/materials/team_color.gdshader")
const FOG_SHADER: Shader = preload("res://assets/materials/fog.gdshader")
const PLAYER_COLORS: Array[Color] = [
	Color(0.25, 0.42, 1.0), Color(0.85, 0.12, 0.1), Color(0.95, 0.85, 0.15), Color(0.55, 0.33, 0.14),
	Color(0.98, 0.52, 0.08), Color(0.2, 0.7, 0.2), Color(0.62, 0.62, 0.62), Color(0.1, 0.75, 0.75),
]
## Buildings that look different from the Bronze Age on.
const LATE_BUILDINGS: Array[StringName] = [GameData.HOUSE, GameData.TOWN_CENTER]
const STYLED_BUILDINGS: Array[String] = [
	"house_late", "town_center_late", "barracks", "dock", "market", "archery_range", "stable", "government_center", "temple",
	"academy", "siege_workshop", "wonder",
]
const STYLE_SUFFIXES: Dictionary = {
	CivData.Style.EGYPTIAN: "_egyptian", CivData.Style.GREEK: "_greek", CivData.Style.BABYLONIAN: "", CivData.Style.ASIAN: "_asian",
}
const STRIKE_SECONDS: float = 0.55
const CORPSE_SECONDS: float = 12.0
const BURNING_BELOW: float = 0.5

var world: SimWorld
var selection: Array[int] = []

## What the person at the screen knows, or null when everything is shown.
var vision: SimVision = null
var fog_texture: ImageTexture = null
var _vision_version: int = -1
## Foreign buildings that have been seen, and sprites of those that were torn
## down out of sight.
var _seen: Dictionary[int, bool] = {}
var _ghosts: Array[Sprite2D] = []
var _team_materials: Array[ShaderMaterial] = []
var _sprites: Dictionary[int, Sprite2D] = {}
var _alpha_images: Dictionary[Texture2D, Image] = {}
var _clock: float = 0.0
var _blend: float = 0.0

@onready var _objects: Node2D = $Objects
@onready var _flat: Node2D = $Flat
@onready var _ground: MeshInstance2D = $Ground
@onready var _fog: MeshInstance2D = $Fog
@onready var _missiles: Node2D = $Missiles
@onready var _ground_marks: Node2D = $GroundMarks
@onready var _status_bars: Node2D = $StatusBars


func setup(new_world: SimWorld) -> void:
	world = new_world
	Iso.ground = world.map
	_build_terrain()
	vision = world.players[PlayerInput.local_player].vision
	_build_fog()
	for player: int in world.players.size():
		var material: ShaderMaterial = null
		if player > 0:
			material = ShaderMaterial.new()
			material.shader = TEAM_SHADER
			material.set_shader_parameter("team_color", PLAYER_COLORS[player])
		_team_materials.append(material)
	for group: Dictionary in [world.resources, world.buildings, world.units]:
		for entity: SimEntity in group.values():
			_on_entity_added(entity)
	world.entity_added.connect(_on_entity_added)
	world.entity_removed.connect(_on_entity_removed)
	world.building_completed.connect(_on_building_completed)
	world.entity_changed.connect(_on_entity_changed)
	world.entity_died.connect(_on_entity_died)
	world.tech_completed.connect(_on_tech_completed)
	_missiles.draw.connect(_draw_missiles)
	_ground_marks.draw.connect(_draw_ground_marks)
	_status_bars.draw.connect(_draw_status_bars)


static func building_texture(kind: StringName, age: int = GameData.Age.STONE, civ: StringName = &"") -> Texture2D:
	var name: String = kind
	if age >= GameData.Age.BRONZE and kind in LATE_BUILDINGS:
		name += "_late"
	var style: int = CivData.wonder_style_of(civ) if kind == GameData.WONDER else CivData.style_of(civ)
	if name in STYLED_BUILDINGS:
		name += STYLE_SUFFIXES[style]
	return load(SPRITES + "buildings/%s.png" % name)


static func unit_texture(kind: StringName) -> Texture2D:
	return load(SPRITES + "units/%s.png" % kind)


static func resource_texture(kind: StringName, variant: int) -> Texture2D:
	var names: Array = VARIANTS[kind]
	return load(SPRITES + "resources/%s.png" % names[variant % names.size()])


func _build_terrain() -> void:
	var size: int = world.map.size
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	for y: int in size:
		for x: int in size:
			var type: int = world.map.terrain_at(Vector2i(x, y))
			image.set_pixel(x, y, [Color(1, 0, 0), Color(0, 1, 0), Color(0, 0, 1)][type])
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = TERRAIN_SHADER
	material.set_shader_parameter("weights", ImageTexture.create_from_image(image))
	material.set_shader_parameter("map_size", float(size))
	for texture_name: String in ["grass", "desert", "water"]:
		material.set_shader_parameter(texture_name, load(SPRITES + "terrain/%s.png" % texture_name))
	_ground.mesh = _ground_mesh()
	_ground.material = material


## One quad per tile, bent over the hills. Colours hold the light on slopes.
func _ground_mesh() -> ArrayMesh:
	var width: int = world.map.size + 1
	var points: PackedVector2Array = PackedVector2Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()
	for y: int in width:
		for x: int in width:
			points.append(Iso.to_screen(Vector2(x, y)))
			uvs.append(Vector2(x, y) / world.map.size)
			# The sun stands in the upper left.
			var before: float = world.map.height_at(Vector2(x - 1, y + 1))
			var after: float = world.map.height_at(Vector2(x + 1, y - 1))
			var facing: float = world.map.height_at(Vector2(x - 0.5, y - 0.5)) - world.map.height_at(Vector2(x + 0.5, y + 0.5))
			colors.append(Color.WHITE * clampf(0.5 + (after - before) * 0.16 - facing * 0.1, 0.1, 0.9))
			if x < world.map.size and y < world.map.size:
				var first: int = y * width + x
				indices.append_array([first, first + 1, first + width + 1, first, first + width + 1, first + width])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Call this after the terrain or the hills have been edited.
func refresh_ground() -> void:
	_build_terrain()
	for group: Dictionary in [world.resources, world.buildings, world.units]:
		for entity: SimEntity in group.values():
			_on_entity_changed(entity)
	for id: int in _sprites:
		var entity: SimEntity = world.get_entity(id)
		if not entity is SimUnit:
			_place(_sprites[id], Iso.from_flat(_sprites[id].position))


func _build_fog() -> void:
	_fog.visible = vision != null
	if vision == null:
		return
	_fog.mesh = _ground.mesh
	fog_texture = ImageTexture.create_from_image(_vision_image())
	_fog.material = fog_material(fog_texture)


static func fog_material(texture: Texture2D) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = FOG_SHADER
	material.set_shader_parameter("vision", texture)
	return material


func _vision_image() -> Image:
	return Image.create_from_data(vision.size, vision.size, false, Image.FORMAT_L8, vision.state)


## Hides what others do out of sight and uncovers what has been found.
func _refresh_vision() -> void:
	if vision == null:
		return
	if vision.version != _vision_version:
		_vision_version = vision.version
		fog_texture.update(_vision_image())
		for building: SimBuilding in world.buildings.values():
			if not _seen.has(building.id) and (not _is_foreign(building) or vision.can_see(building)):
				_seen[building.id] = true
			_sprites[building.id].visible = _seen.has(building.id)
		for ghost: Sprite2D in _ghosts.duplicate():
			if vision.is_visible(Vector2i(Iso.from_flat(ghost.position).floor())):
				_ghosts.erase(ghost)
				ghost.queue_free()
	for unit: SimUnit in world.units.values():
		_sprites[unit.id].visible = not _is_foreign(unit) or vision.is_visible(unit.cell())


## False for things that are hidden in the fog.
func is_shown(id: int) -> bool:
	return _sprites.has(id) and _sprites[id].visible


func _is_foreign(entity: SimEntity) -> bool:
	return entity.player != PlayerInput.local_player


## True when the person at the screen can currently see this spot on the map.
func is_in_sight(tile: Vector2) -> bool:
	return vision == null or vision.is_visible(Vector2i(tile.floor()))


# --- entities ---------------------------------------------------------------

func _on_entity_added(entity: SimEntity) -> void:
	var sprite: Sprite2D = Sprite2D.new()
	if entity is SimUnit:
		sprite.region_enabled = true
		_place(sprite, (entity as SimUnit).position)
	elif entity is SimBuilding:
		var building: SimBuilding = entity as SimBuilding
		_place(sprite, building.center())
		if not building.is_complete:
			var rising: Sprite2D = Sprite2D.new()
			rising.name = "Rising"
			rising.region_enabled = true
			rising.region_rect = Rect2()
			rising.use_parent_material = true
			sprite.add_child(rising)
	else:
		_place(sprite, Vector2((entity as SimResource).cell) + Vector2(0.5, 0.5))
	# People walk across farms, so farms lie below everything else.
	(_flat if entity.kind == GameData.FARM else _objects).add_child(sprite)
	_sprites[entity.id] = sprite
	_on_entity_changed(entity)


## Sets picture and team colour for the current kind and owner.
func _on_entity_changed(entity: SimEntity) -> void:
	if not _sprites.has(entity.id):
		return
	var sprite: Sprite2D = _sprites[entity.id]
	if entity.player > GameData.NATURE:
		sprite.material = _team_materials[entity.player]
	if entity is SimUnit:
		var unit: SimUnit = entity as SimUnit
		sprite.texture = unit_texture(unit.kind)
		_place(sprite, unit.position, UnitSprites.ground_offset(unit.kind))
		sprite.region_rect = UnitSprites.region(unit.kind, &"idle", 0, UnitSprites.direction_row(unit.facing))
	elif entity is SimBuilding:
		var building: SimBuilding = entity as SimBuilding
		var finished: Texture2D = building_texture(building.kind, world.owner_of(building).age, world.owner_of(building).civ)
		if building.is_complete:
			sprite.texture = finished
		else:
			sprite.texture = load(SPRITES + "buildings/foundation_%d.png" % building.rect.size.x)
			(sprite.get_node("Rising") as Sprite2D).texture = finished
	elif entity.kind == GameData.CARCASS:
		_show_corpse(sprite, (entity as SimResource).animal, entity.id % UnitSprites.DIRECTIONS)
	else:
		sprite.texture = resource_texture(entity.kind, hash((entity as SimResource).cell))


## Sprites stand on the flat ground, so that they are sorted correctly, and are
## only drawn higher up on hills.
func _place(sprite: Sprite2D, tile: Vector2, offset: Vector2 = Vector2.ZERO) -> void:
	sprite.position = Iso.to_flat(tile)
	sprite.offset = offset - Vector2(0.0, Iso.lift(tile))


## Where a sprite touches the ground on screen.
func _foot_of(sprite: Sprite2D) -> Vector2:
	return Iso.to_screen(Iso.from_flat(sprite.position))


func _show_corpse(sprite: Sprite2D, kind: StringName, row: int) -> void:
	if kind == &"":
		return
	sprite.texture = unit_texture(kind)
	_place(sprite, Iso.from_flat(sprite.position), UnitSprites.ground_offset(kind))
	sprite.region_enabled = true
	sprite.region_rect = UnitSprites.region(kind, &"dead", 0, row)


func _on_entity_removed(entity: SimEntity) -> void:
	var sprite: Sprite2D = _sprites[entity.id]
	_sprites.erase(entity.id)
	if vision != null and entity is SimBuilding and _seen.has(entity.id) and _is_foreign(entity) and not vision.can_see(entity):
		# Nobody has noticed yet that this building is gone.
		_ghosts.append(sprite)
	else:
		sprite.queue_free()
	_seen.erase(entity.id)


## Fallen people and ruins stay on the ground for a while.
func _on_entity_died(entity: SimEntity) -> void:
	if entity.player == GameData.NATURE or not _sprites.has(entity.id):
		return
	if vision != null and not vision.can_see(entity):
		return
	var remains: Sprite2D = Sprite2D.new()
	remains.position = _sprites[entity.id].position
	remains.offset = _sprites[entity.id].offset
	remains.material = _sprites[entity.id].material
	if entity is SimUnit:
		_show_corpse(remains, entity.kind, UnitSprites.direction_row((entity as SimUnit).facing))
	else:
		remains.texture = load(SPRITES + "buildings/foundation_%d.png" % (entity as SimBuilding).rect.size.x)
		remains.modulate = Color(0.45, 0.4, 0.38)
	_flat.add_child(remains)
	var fading: Tween = remains.create_tween()
	fading.tween_interval(CORPSE_SECONDS * 0.6)
	fading.tween_property(remains, "modulate:a", 0.0, CORPSE_SECONDS * 0.4)
	fading.tween_callback(remains.queue_free)


func _on_building_completed(building: SimBuilding) -> void:
	if not _sprites.has(building.id):
		return
	for child: Node in _sprites[building.id].get_children():
		child.queue_free()
	_on_entity_changed(building)


func _on_tech_completed(player: int, _tech: StringName) -> void:
	for building: SimBuilding in world.buildings.values():
		if building.player == player and building.kind in LATE_BUILDINGS:
			_on_entity_changed(building)


## blend: progress from the previous to the current simulation tick (0..1).
func refresh(blend: float, delta: float) -> void:
	_clock += delta
	_blend = blend
	_refresh_vision()
	for unit: SimUnit in world.units.values():
		_refresh_unit(unit)
	for building: SimBuilding in world.buildings.values():
		if not building.is_complete:
			_refresh_construction(building)
	_ground_marks.queue_redraw()
	_missiles.queue_redraw()
	_status_bars.queue_redraw()


func _refresh_unit(unit: SimUnit) -> void:
	var sprite: Sprite2D = _sprites[unit.id]
	_place(sprite, unit.previous_position.lerp(unit.position, _blend), UnitSprites.ground_offset(unit.kind))
	var animation: StringName = &"idle"
	var frame: int = int(_clock * UnitSprites.FRAMES_PER_SECOND + unit.id * 2.7)
	match unit.phase:
		SimUnit.Phase.WALKING, SimUnit.Phase.RETURNING:
			if not unit.is_waiting_for_path:
				animation = &"walk"
		SimUnit.Phase.WORKING:
			animation = &"build" if unit.order == SimUnit.Order.BUILD else WORK_ANIMATIONS.get(unit.gather_kind, &"idle")
		SimUnit.Phase.FIGHTING:
			var strike: int = _strike_frame(unit)
			if strike >= 0:
				animation = &"hunt" if unit.order == SimUnit.Order.GATHER else &"attack"
				frame = strike
	if not UnitSprites.animations(unit.kind).has(animation):
		animation = &"idle"
	sprite.region_rect = UnitSprites.region(unit.kind, animation, frame, UnitSprites.direction_row(unit.facing))


## Frame of the current blow, or -1 while the unit waits for the next one.
func _strike_frame(unit: SimUnit) -> int:
	if unit.kind == GameData.PRIEST:
		return int(_clock * 5.0)
	var stats: Dictionary = world.stats_of(unit)
	var reload: float = GameData.HUNTING["reload"] if unit.order == SimUnit.Order.GATHER else stats["reload"]
	# People swing before the blow lands, engines recoil after the shot.
	var is_engine: bool = &"siege" in stats["tags"]
	var time: float = reload - unit.cooldown if is_engine else STRIKE_SECONDS - unit.cooldown
	var progress: float = time / (1.2 if is_engine else STRIKE_SECONDS)
	return int(progress * 6.0) if progress >= 0.0 and progress < 1.0 else (5 if unit.cooldown <= 0.0 and not is_engine else -1)


## Lets the finished building grow out of its foundation from the bottom up.
func _refresh_construction(building: SimBuilding) -> void:
	var rising: Sprite2D = _sprites[building.id].get_node("Rising")
	var used: Rect2i = image_of(rising.texture).get_used_rect()
	var height: float = roundf(used.size.y * building.progress)
	rising.visible = height >= 1.0
	rising.region_rect = Rect2(0.0, used.end.y - height, rising.texture.get_width(), height)
	rising.offset = _sprites[building.id].offset
	rising.position.y = used.end.y - height * 0.5 - rising.texture.get_height() * 0.5


# --- picking ----------------------------------------------------------------

func image_of(texture: Texture2D) -> Image:
	if not _alpha_images.has(texture):
		var image: Image = texture.get_image()
		if image.is_compressed():
			image.decompress()
		_alpha_images[texture] = image
	return _alpha_images[texture]


## Topmost entity under a point given in this node's coordinates, or 0.
func pick(point: Vector2) -> int:
	var best: int = 0
	var best_depth: float = -INF
	for unit: SimUnit in world.units.values():
		if not _sprites[unit.id].visible:
			continue
		var feet: Vector2 = Iso.to_screen(unit.position)
		var cell: float = UnitSprites.cell_size(unit.kind)
		if absf(point.x - feet.x) < cell * 0.14 and point.y > feet.y - cell * 0.48 and point.y < feet.y + 6.0 and feet.y > best_depth:
			best = unit.id
			best_depth = feet.y
	if best != 0:
		return best
	var tile: Vector2i = Vector2i(Iso.to_tile(point).floor())
	for x: int in range(-1, 7):
		for y: int in range(-1, 7):
			var id: int = world.map.occupant_at(tile + Vector2i(x, y))
			if id == 0 or not _sprites.has(id):
				continue
			var sprite: Sprite2D = _sprites[id]
			if sprite.visible and sprite.position.y > best_depth and _is_opaque(sprite, point):
				best = id
				best_depth = sprite.position.y
	return best


func _is_opaque(sprite: Sprite2D, point: Vector2) -> bool:
	var image: Image = image_of(sprite.texture)
	var frame: Rect2 = sprite.region_rect if sprite.region_enabled else Rect2(Vector2.ZERO, image.get_size())
	var pixel: Vector2i = Vector2i(point - sprite.position - sprite.offset + frame.get_center())
	if not Rect2i(frame).has_point(pixel):
		return false
	return image.get_pixelv(pixel).a > 0.5


## Own units whose feet or body lie inside a rectangle in local coordinates.
func units_in_rect(rect: Rect2, player: int) -> Array[int]:
	var result: Array[int] = []
	for unit: SimUnit in world.units.values():
		if unit.player == player and rect.grow_individual(4, 0, 4, 16).has_point(Iso.to_screen(unit.position)):
			result.append(unit.id)
	return result


# --- overlays ---------------------------------------------------------------

func _draw_ground_marks() -> void:
	for id: int in selection:
		var entity: SimEntity = world.get_entity(id)
		if entity == null or not _sprites[id].visible:
			continue
		var points: PackedVector2Array
		if entity is SimUnit:
			var spot: Vector2 = (entity as SimUnit).previous_position.lerp((entity as SimUnit).position, _blend)
			var extent: float = 0.24 * UnitSprites.cell_size(entity.kind) / UnitSprites.FOOT_CELL
			points = Iso.outline(Rect2(spot - Vector2.ONE * extent, Vector2.ONE * extent * 2.0))
		elif entity is SimBuilding:
			points = Iso.outline(Rect2((entity as SimBuilding).rect))
		elif entity is SimResource:
			points = Iso.outline(Rect2((entity as SimResource).cell, Vector2.ONE))
		else:
			continue
		points.append(points[0])
		var is_hostile: bool = entity.player >= 0 and world.is_hostile(PlayerInput.local_player, entity.player)
		_ground_marks.draw_polyline(points, Color(1.0, 0.35, 0.3) if is_hostile else Color.WHITE, 1.5)


## Flag at the place where units of a scenario have to go.
func _draw_goal_spots() -> void:
	for goal: Dictionary in world.goals:
		if goal["type"] != &"reach" or goal.get("is_met", false):
			continue
		var foot: Vector2 = Iso.to_screen(goal["spot"])
		var wave: float = sin(_clock * 4.0) * 4.0
		_status_bars.draw_line(foot, foot - Vector2(0.0, 70.0), Color(0.3, 0.2, 0.1), 4.0)
		_status_bars.draw_colored_polygon(PackedVector2Array([foot - Vector2(0.0, 70.0), foot + Vector2(34.0, -60.0 + wave), foot - Vector2(0.0, 46.0)]), Color(1.0, 0.8, 0.2))


func _draw_missiles() -> void:
	for missile: SimProjectile in world.projectiles:
		if not is_in_sight(missile.origin) and not is_in_sight(missile.goal):
			continue
		var progress: float = clampf((missile.elapsed + _blend * SimWorld.TICK) / missile.duration, 0.0, 1.0)
		var from: Vector2 = Iso.to_screen(missile.origin) - Vector2(0.0, 24.0)
		var to: Vector2 = Iso.to_screen(missile.goal) - Vector2(0.0, 10.0)
		var height: float = missile.origin.distance_to(missile.goal) * (14.0 if missile.kind == &"stone" else 5.0)
		if missile.kind == &"bolt":
			height *= 0.4
		var spot: Vector2 = from.lerp(to, progress) - Vector2(0.0, height * 4.0 * progress * (1.0 - progress))
		if missile.kind == &"stone":
			_missiles.draw_circle(Iso.to_screen(missile.origin.lerp(missile.goal, progress)), 3.0, Color(0.0, 0.0, 0.0, 0.3))
			_missiles.draw_circle(spot, 4.5, Color(0.35, 0.33, 0.3))
			_missiles.draw_circle(spot - Vector2(1.0, 1.0), 3.0, Color(0.68, 0.66, 0.62))
			continue
		var heading: Vector2 = (to - from - Vector2(0.0, height * 4.0 * (1.0 - 2.0 * progress))).normalized()
		var length: float = {&"arrow": 11.0, &"spear": 20.0, &"bolt": 18.0}[missile.kind]
		_missiles.draw_line(spot - heading * length, spot, Color(0.32, 0.2, 0.1), 2.6 if missile.kind == &"bolt" else 1.6)
		_missiles.draw_line(spot - heading * 3.5, spot, Color(0.92, 0.92, 0.95), 2.0)


func _draw_flames(building: SimBuilding) -> void:
	var damage: float = 1.0 - building.hp / building.max_hp
	var center: Vector2 = _foot_of(_sprites[building.id])
	for index: int in int(damage * 3.0 * building.rect.size.x):
		var spread: float = fposmod(hash(building.id * 31 + index) * 0.001, 1.0) - 0.5
		var spot: Vector2 = center + Vector2(spread * 40.0 * building.rect.size.x, -8.0 - fposmod(index * 17.0, 14.0 * building.rect.size.x))
		var flicker: float = 9.0 + 4.0 * sin(_clock * 11.0 + index * 2.1)
		for layer: Array in [[1.0, Color(0.95, 0.35, 0.05, 0.9)], [0.55, Color(1.0, 0.85, 0.3, 0.95)]]:
			var reach: float = flicker * layer[0]
			var tip: Vector2 = spot + Vector2(sin(_clock * 7.0 + index) * 2.0, -reach * 1.5)
			_status_bars.draw_colored_polygon(PackedVector2Array([spot + Vector2(-reach * 0.45, 0.0), tip, spot + Vector2(reach * 0.45, 0.0)]), layer[1])


func _draw_status_bars() -> void:
	_draw_goal_spots()
	for building: SimBuilding in world.buildings.values():
		if building.is_complete and _sprites[building.id].visible and building.hp < building.max_hp * BURNING_BELOW and building.kind != GameData.FARM:
			_draw_flames(building)
	for id: int in selection:
		var entity: SimEntity = world.get_entity(id)
		if entity == null or entity is SimResource or not _sprites[id].visible or entity.kind in GameData.RELICS:
			continue
		var width: float = 26.0
		var foot: Vector2 = _foot_of(_sprites[id])
		var spot: Vector2 = foot - Vector2(0.0, 42.0)
		if entity is SimUnit:
			spot.y = foot.y - UnitSprites.cell_size(entity.kind) * 0.56
		if entity is SimBuilding:
			width = 60.0
			spot.y = foot.y - 26.0 * (entity as SimBuilding).rect.size.x - 24.0
		var bar: Rect2 = Rect2(spot - Vector2(width * 0.5, 0.0), Vector2(width, 4.0))
		_status_bars.draw_rect(bar.grow(1.0), Color.BLACK)
		_status_bars.draw_rect(bar, Color(0.7, 0.1, 0.08))
		_status_bars.draw_rect(Rect2(bar.position, Vector2(width * entity.hp / entity.max_hp, 4.0)), Color(0.2, 0.8, 0.2))
