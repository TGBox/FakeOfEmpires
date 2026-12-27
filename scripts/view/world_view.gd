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
}
const WORK_ANIMATIONS: Dictionary = {
	GameData.TREE: &"chop",
	GameData.BERRIES: &"forage",
	GameData.GOLD_MINE: &"mine",
	GameData.STONE_MINE: &"mine",
}

var world: SimWorld
var selection: Array[int] = []

var _sprites: Dictionary[int, Sprite2D] = {}
var _alpha_images: Dictionary[Texture2D, Image] = {}
var _clock: float = 0.0
var _blend: float = 0.0

@onready var _objects: Node2D = $Objects
@onready var _ground_marks: Node2D = $GroundMarks
@onready var _status_bars: Node2D = $StatusBars


func setup(new_world: SimWorld) -> void:
	world = new_world
	_build_terrain()
	for group: Dictionary in [world.resources, world.buildings, world.units]:
		for entity: SimEntity in group.values():
			_on_entity_added(entity)
	world.entity_added.connect(_on_entity_added)
	world.entity_removed.connect(_on_entity_removed)
	world.building_completed.connect(_on_building_completed)
	_ground_marks.draw.connect(_draw_ground_marks)
	_status_bars.draw.connect(_draw_status_bars)


static func building_texture(kind: StringName) -> Texture2D:
	return load(SPRITES + "buildings/%s.png" % kind)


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
	var ground: Polygon2D = $Ground
	ground.polygon = Iso.outline(Rect2(0, 0, size, size))
	# Polygon2D divides UVs by the texture size, so a 1x1 texture keeps them 0..1.
	ground.texture = ImageTexture.create_from_image(Image.create_empty(1, 1, false, Image.FORMAT_RGB8))
	ground.uv = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	ground.material = material


# --- entities ---------------------------------------------------------------

func _on_entity_added(entity: SimEntity) -> void:
	var sprite: Sprite2D = Sprite2D.new()
	if entity is SimUnit:
		sprite.texture = unit_texture(entity.kind)
		sprite.region_enabled = true
		sprite.region_rect = UnitSprites.region(&"idle", 0, 1)
		sprite.position = Iso.to_screen((entity as SimUnit).position)
	elif entity is SimBuilding:
		var building: SimBuilding = entity as SimBuilding
		sprite.position = Iso.to_screen(building.center())
		if building.is_complete:
			sprite.texture = building_texture(building.kind)
		else:
			sprite.texture = load(SPRITES + "buildings/foundation_%d.png" % building.rect.size.x)
			var rising: Sprite2D = Sprite2D.new()
			rising.name = "Rising"
			rising.texture = building_texture(building.kind)
			rising.region_enabled = true
			rising.region_rect = Rect2()
			sprite.add_child(rising)
	else:
		var resource: SimResource = entity as SimResource
		sprite.texture = resource_texture(resource.kind, hash(resource.cell))
		sprite.position = Iso.to_screen(Vector2(resource.cell) + Vector2(0.5, 0.5))
		sprite.flip_h = false
	_objects.add_child(sprite)
	_sprites[entity.id] = sprite


func _on_entity_removed(entity: SimEntity) -> void:
	_sprites[entity.id].queue_free()
	_sprites.erase(entity.id)


func _on_building_completed(building: SimBuilding) -> void:
	if not _sprites.has(building.id):
		return
	var sprite: Sprite2D = _sprites[building.id]
	sprite.texture = building_texture(building.kind)
	for child: Node in sprite.get_children():
		child.queue_free()


## blend: progress from the previous to the current simulation tick (0..1).
func refresh(blend: float, delta: float) -> void:
	_clock += delta
	_blend = blend
	for unit: SimUnit in world.units.values():
		_refresh_unit(unit)
	for building: SimBuilding in world.buildings.values():
		if not building.is_complete:
			_refresh_construction(building)
	_ground_marks.queue_redraw()
	_status_bars.queue_redraw()


func _refresh_unit(unit: SimUnit) -> void:
	var sprite: Sprite2D = _sprites[unit.id]
	sprite.position = Iso.to_screen(unit.previous_position.lerp(unit.position, _blend))
	var animation: StringName = &"idle"
	match unit.phase:
		SimUnit.Phase.WALKING, SimUnit.Phase.RETURNING:
			if not unit.is_waiting_for_path:
				animation = &"walk"
		SimUnit.Phase.WORKING:
			animation = &"build" if unit.order == SimUnit.Order.BUILD else WORK_ANIMATIONS[unit.gather_kind]
	var frame: int = int(_clock * UnitSprites.FRAMES_PER_SECOND + unit.id * 2.7)
	sprite.region_rect = UnitSprites.region(animation, frame, UnitSprites.direction_row(unit.facing))


## Lets the finished building grow out of its foundation from the bottom up.
func _refresh_construction(building: SimBuilding) -> void:
	var rising: Sprite2D = _sprites[building.id].get_node("Rising")
	var used: Rect2i = image_of(rising.texture).get_used_rect()
	var height: float = roundf(used.size.y * building.progress)
	rising.visible = height >= 1.0
	rising.region_rect = Rect2(0.0, used.end.y - height, rising.texture.get_width(), height)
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
		var feet: Vector2 = Iso.to_screen(unit.position)
		if absf(point.x - feet.x) < 11.0 and point.y > feet.y - 38.0 and point.y < feet.y + 6.0 and feet.y > best_depth:
			best = unit.id
			best_depth = feet.y
	if best != 0:
		return best
	var tile: Vector2i = Vector2i(Iso.to_tile(point).floor())
	for x: int in range(-1, 5):
		for y: int in range(-1, 5):
			var id: int = world.map.occupant_at(tile + Vector2i(x, y))
			if id == 0 or not _sprites.has(id):
				continue
			var sprite: Sprite2D = _sprites[id]
			if sprite.position.y > best_depth and _is_opaque(sprite, point):
				best = id
				best_depth = sprite.position.y
	return best


func _is_opaque(sprite: Sprite2D, point: Vector2) -> bool:
	var image: Image = image_of(sprite.texture)
	var pixel: Vector2i = Vector2i(point - sprite.position) + image.get_size() / 2
	if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel):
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
		var points: PackedVector2Array
		if entity is SimUnit:
			var spot: Vector2 = (entity as SimUnit).previous_position.lerp((entity as SimUnit).position, _blend)
			points = Iso.outline(Rect2(spot - Vector2(0.24, 0.24), Vector2(0.48, 0.48)))
		elif entity is SimBuilding:
			points = Iso.outline(Rect2((entity as SimBuilding).rect))
		elif entity is SimResource:
			points = Iso.outline(Rect2((entity as SimResource).cell, Vector2.ONE))
		else:
			continue
		points.append(points[0])
		_ground_marks.draw_polyline(points, Color.WHITE, 1.5)


func _draw_status_bars() -> void:
	for id: int in selection:
		var entity: SimEntity = world.get_entity(id)
		if entity == null or entity is SimResource:
			continue
		var width: float = 26.0
		var spot: Vector2 = _sprites[id].position - Vector2(0.0, 42.0)
		if entity is SimBuilding:
			width = 60.0
			spot.y = _sprites[id].position.y - 26.0 * (entity as SimBuilding).rect.size.x - 24.0
		var bar: Rect2 = Rect2(spot - Vector2(width * 0.5, 0.0), Vector2(width, 4.0))
		_status_bars.draw_rect(bar.grow(1.0), Color.BLACK)
		_status_bars.draw_rect(bar, Color(0.7, 0.1, 0.08))
		_status_bars.draw_rect(Rect2(bar.position, Vector2(width * entity.hp / entity.max_hp, 4.0)), Color(0.2, 0.8, 0.2))
