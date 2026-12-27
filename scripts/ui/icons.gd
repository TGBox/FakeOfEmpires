class_name Icons
extends RefCounted

## Pictures for buttons, cut from the sprites of the game.

static var _icons: Dictionary[String, Texture2D] = {}


static func unit(kind: StringName) -> Texture2D:
	var texture: Texture2D = WorldView.unit_texture(kind)
	return _cut(texture, Rect2i(UnitSprites.region(kind, &"idle", 0, 1)))


static func building(kind: StringName, age: int = GameData.Age.STONE, civ: StringName = &"") -> Texture2D:
	return whole(WorldView.building_texture(kind, age, civ))


static func whole(texture: Texture2D) -> Texture2D:
	return _cut(texture, Rect2i(Vector2i.ZERO, Vector2i(texture.get_size())))


## The part of a frame that is not empty. Soft shadows do not count for units.
static func _cut(texture: Texture2D, frame: Rect2i) -> Texture2D:
	var key: String = texture.resource_path + str(frame)
	if _icons.has(key):
		return _icons[key]
	var image: Image = texture.get_image()
	if image.is_compressed():
		image.decompress()
	image = image.get_region(frame)
	var body: Rect2i = image.get_used_rect()
	if frame.size != Vector2i(texture.get_size()):
		body = Rect2i()
		for y: int in image.get_height():
			for x: int in image.get_width():
				if image.get_pixel(x, y).a > 0.6:
					var pixel: Rect2i = Rect2i(x, y, 1, 1)
					body = pixel if body.size == Vector2i.ZERO else body.merge(pixel)
	var icon: AtlasTexture = AtlasTexture.new()
	icon.atlas = texture
	icon.region = Rect2(frame.position + body.position, body.size)
	_icons[key] = icon
	return icon
