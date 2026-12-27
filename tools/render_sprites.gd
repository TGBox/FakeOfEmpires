extends SceneTree

## Pre-renders all placeholder sprites from simple 3D primitives, using the
## same 2:1 projection as the in-game isometric view (1 tile = 64x32 px).
## Every image is centred on the ground point the sprite stands on.
##
## Needs a real renderer, so do not pass --headless:
##   godot --path . --rendering-method gl_compatibility --script res://tools/render_sprites.gd
## Names after "--" limit the run to these sprites, for example "-- legion temple".

const PIXELS_PER_UNIT: float = 45.2548
const SUPERSAMPLE: int = 3
const OUT: String = "res://assets/sprites/"
const TEAM: Color = Color(0.16, 0.3, 0.78)
const SKIN: Color = Color(0.72, 0.48, 0.32)
const WOOD: Color = Color(0.42, 0.28, 0.16)
const THATCH: Color = Color(0.72, 0.57, 0.3)
const HIDE: Color = Color(0.66, 0.5, 0.35)
const MUD: Color = Color(0.7, 0.55, 0.38)
const STONE: Color = Color(0.58, 0.57, 0.54)

## Rendered once per building style; Babylonian is the plain file name.
const STYLED: Array[String] = [
	"house_late", "town_center_late", "barracks", "dock", "market", "archery_range", "stable", "government_center", "temple",
	"academy", "siege_workshop", "wonder",
]
const STYLE_SUFFIXES: Dictionary = {CivData.Style.EGYPTIAN: "_egyptian", CivData.Style.GREEK: "_greek", CivData.Style.ASIAN: "_asian"}

var _style: int = CivData.Style.BABYLONIAN
var _viewport: SubViewport
var _camera: Camera3D
var _light: DirectionalLight3D
var _fill: DirectionalLight3D
var _environment: Environment
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _noise_texture: Texture2D


func _initialize() -> void:
	_run()


func _run() -> void:
	_build_stage()
	await process_frame
	if _is_wanted("terrain"):
		_render_terrain()
	await _render_statics()
	for kind: StringName in GameData.UNITS:
		if _is_wanted(kind):
			await _render_unit(kind)
	print("Sprites gerendert.")
	quit(0)


func _is_wanted(sprite: String) -> bool:
	var names: PackedStringArray = OS.get_cmdline_user_args()
	return names.is_empty() or sprite in names


func _build_stage() -> void:
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 0.1
	_camera.far = 100.0
	_viewport.add_child(_camera)
	var direction: Vector3 = Vector3(1.0, sqrt(2.0) * tan(deg_to_rad(30.0)), 1.0).normalized()
	_camera.look_at_from_position(direction * 40.0, Vector3.ZERO)
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_CLEAR_COLOR
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color(0.75, 0.8, 1.0)
	_environment.ambient_light_energy = 0.55
	_camera.environment = _environment
	_light = DirectionalLight3D.new()
	_light.light_color = Color(1.0, 0.94, 0.8)
	_light.light_energy = 1.25
	_viewport.add_child(_light)
	_light.look_at_from_position(Vector3(-2.0, 5.0, 4.0), Vector3.ZERO)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.06
	noise.fractal_octaves = 4
	var image: Image = noise.get_seamless_image(128, 128)
	for y: int in 128:
		for x: int in 128:
			var value: float = clampf(0.62 + image.get_pixel(x, y).r * 0.7, 0.0, 1.0)
			image.set_pixel(x, y, Color(value, value, value))
	_noise_texture = ImageTexture.create_from_image(image)


# --- primitives -------------------------------------------------------------

func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.albedo_texture = _noise_texture
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * 1.7
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _add(parent: Node3D, mesh: Mesh, color: Color, position: Vector3, rotation_deg: Vector3 = Vector3.ZERO, scale: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material(color)
	node.position = position
	node.rotation_degrees = rotation_deg
	node.scale = scale
	parent.add_child(node)
	return node


func _box(size: Vector3) -> BoxMesh:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return mesh


func _cone(bottom: float, top: float, height: float, sides: int = 14) -> CylinderMesh:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = sides
	return mesh


func _ball(radius: float, segments: int = 12) -> SphereMesh:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = maxi(3, segments / 2)
	return mesh


func _tint(color: Color, amount: float = 0.08) -> Color:
	var shift: float = _rng.randf_range(-amount, amount)
	return Color(clampf(color.r + shift, 0.0, 1.0), clampf(color.g + shift, 0.0, 1.0), clampf(color.b + shift, 0.0, 1.0))


# --- rendering --------------------------------------------------------------

## Renders a model once as it is and once flattened onto the ground as shadow.
## models: nodes that stand on the ground at their own position.
func _capture(models: Array[Node3D], size: Vector2i) -> Image:
	_viewport.size = size * SUPERSAMPLE
	_camera.size = float(size.y) / PIXELS_PER_UNIT
	for model: Node3D in models:
		_viewport.add_child(model)
	await _settle()
	var body: Image = _viewport.get_texture().get_image()
	for model: Node3D in models:
		model.transform = Transform3D(Basis(Vector3.RIGHT, Vector3(0.55, 0.002, -0.35), Vector3.BACK), model.position)
		_flatten(model)
	await _settle()
	var shadow: Image = _viewport.get_texture().get_image()
	for model: Node3D in models:
		model.queue_free()
	body.convert(Image.FORMAT_RGBA8)
	shadow.convert(Image.FORMAT_RGBA8)
	body.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	shadow.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	var pixels: PackedByteArray = shadow.get_data()
	for index: int in range(3, pixels.size(), 4):
		if pixels[index] != 0:
			pixels[index - 3] = 13
			pixels[index - 2] = 10
			pixels[index - 1] = 26
			pixels[index] = int(pixels[index] * 0.38)
	var result: Image = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, pixels)
	result.blend_rect(body, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
	return result


func _settle() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func _flatten(node: Node) -> void:
	if node is MeshInstance3D:
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color.BLACK
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		(node as MeshInstance3D).material_override = material
	for child: Node in node.get_children():
		_flatten(child)


func _save(image: Image, path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path((OUT + path).get_base_dir()))
	var error: Error = image.save_png(ProjectSettings.globalize_path(OUT + path))
	if error != OK:
		push_error("Sprite konnte nicht gespeichert werden: %s" % path)


# --- terrain ----------------------------------------------------------------

func _render_terrain() -> void:
	var specs: Array = [
		["grass", Color(0.36, 0.45, 0.16), Color(0.5, 0.56, 0.24), 0.05],
		["desert", Color(0.68, 0.54, 0.32), Color(0.82, 0.69, 0.45), 0.03],
		["water", Color(0.1, 0.27, 0.45), Color(0.2, 0.42, 0.58), 0.02],
	]
	for spec: Array in specs:
		var noise: FastNoiseLite = FastNoiseLite.new()
		noise.seed = hash(spec[0])
		noise.frequency = spec[3]
		noise.fractal_octaves = 5
		noise.fractal_gain = 0.7
		var image: Image = noise.get_seamless_image(256, 256)
		image.convert(Image.FORMAT_RGB8)
		for y: int in 256:
			for x: int in 256:
				image.set_pixel(x, y, (spec[1] as Color).lerp(spec[2], image.get_pixel(x, y).r))
		_save(image, "terrain/%s.png" % spec[0])


# --- buildings and resources ------------------------------------------------

func _render_statics() -> void:
	var jobs: Array = [
		["buildings/house", _house, 0, Vector2i(192, 192)],
		["buildings/town_center", _town_center, 0, Vector2i(256, 256)],
		["buildings/granary", _granary, 0, Vector2i(256, 256)],
		["buildings/storage_pit", _storage_pit, 0, Vector2i(256, 256)],
		["buildings/foundation_2", _foundation, 2, Vector2i(192, 192)],
		["buildings/foundation_3", _foundation, 3, Vector2i(256, 256)],
		["buildings/foundation_1", _foundation, 1, Vector2i(96, 96)],
		["buildings/foundation_5", _foundation, 5, Vector2i(384, 320)],
		["buildings/house_late", _house_late, 0, Vector2i(192, 192)],
		["buildings/town_center_late", _town_center_late, 0, Vector2i(256, 256)],
		["buildings/barracks", _barracks, 0, Vector2i(256, 256)],
		["buildings/dock", _dock, 0, Vector2i(256, 256)],
		["buildings/market", _market, 0, Vector2i(256, 256)],
		["buildings/farm", _farm, 0, Vector2i(256, 192)],
		["buildings/archery_range", _archery_range, 0, Vector2i(256, 256)],
		["buildings/stable", _stable, 0, Vector2i(256, 256)],
		["buildings/government_center", _government_center, 0, Vector2i(256, 256)],
		["buildings/temple", _temple, 0, Vector2i(256, 256)],
		["buildings/academy", _academy, 0, Vector2i(256, 256)],
		["buildings/siege_workshop", _siege_workshop, 0, Vector2i(256, 256)],
		["buildings/wonder", _wonder, 0, Vector2i(384, 512)],
		["buildings/ruins", _ruins, 0, Vector2i(192, 192)],
		["buildings/small_wall", _wall, 0, Vector2i(96, 128)],
		["buildings/medium_wall", _wall, 1, Vector2i(96, 128)],
		["buildings/fortification", _wall, 2, Vector2i(96, 128)],
		["buildings/watch_tower", _tower, 0, Vector2i(192, 256)],
		["buildings/sentry_tower", _tower, 1, Vector2i(192, 256)],
		["buildings/guard_tower", _tower, 2, Vector2i(192, 256)],
		["buildings/ballista_tower", _tower, 3, Vector2i(192, 256)],
		["icons/sword", _icon, 0, Vector2i(64, 64)],
		["icons/shield", _icon, 1, Vector2i(64, 64)],
		["icons/axe", _icon, 2, Vector2i(64, 64)],
		["icons/pick", _icon, 3, Vector2i(64, 64)],
		["icons/hammer", _icon, 4, Vector2i(64, 64)],
		["icons/wheel", _icon, 5, Vector2i(64, 64)],
		["icons/flame", _icon, 6, Vector2i(64, 64)],
		["icons/arrow", _icon, 7, Vector2i(64, 64)],
		["resources/fish_0", _fish, 0, Vector2i(96, 96)],
		["resources/fish_1", _fish, 1, Vector2i(96, 96)],
		["resources/berries_0", _berries, 0, Vector2i(96, 96)],
		["resources/berries_1", _berries, 1, Vector2i(96, 96)],
		["resources/gold_0", _mine, 0, Vector2i(96, 96)],
		["resources/gold_1", _mine, 1, Vector2i(96, 96)],
		["resources/stone_0", _mine, 2, Vector2i(96, 96)],
		["resources/stone_1", _mine, 3, Vector2i(96, 96)],
	]
	for variant: int in 5:
		jobs.append(["resources/tree_%d" % variant, _tree, variant, Vector2i(128, 192)])
	for job: Array in jobs.duplicate():
		if (job[0] as String).get_file() in STYLED:
			for style: int in STYLE_SUFFIXES:
				jobs.append([job[0] + STYLE_SUFFIXES[style], job[1], job[2], job[3], style])
	for job: Array in jobs:
		if not _is_wanted((job[0] as String).get_file()):
			continue
		_rng.seed = hash(job[0])
		_style = job[4] if job.size() > 4 else CivData.Style.BABYLONIAN
		var model: Node3D = Node3D.new()
		(job[1] as Callable).call(model, job[2])
		_save(await _capture([model], job[3]), job[0] + ".png")


func _hut(parent: Node3D, at: Vector3, radius: float, wall: float, roof: float, roof_color: Color) -> void:
	var hut: Node3D = Node3D.new()
	hut.position = at
	parent.add_child(hut)
	_add(hut, _cone(radius, radius * 0.94, wall), MUD, Vector3(0.0, wall * 0.5, 0.0))
	_add(hut, _cone(radius * 1.25, 0.05, roof), roof_color, Vector3(0.0, wall + roof * 0.5 - 0.04, 0.0))
	_add(hut, _cone(radius * 0.8, 0.04, roof * 0.6), _tint(roof_color.lightened(0.12)), Vector3(0.0, wall + roof * 0.74, 0.0))
	for index: int in 3:
		_add(hut, _cone(0.018, 0.018, 0.34, 5), WOOD, Vector3(0.0, wall + roof, 0.0), Vector3(25.0, index * 120.0, 0.0))
	_add(hut, _box(Vector3(radius * 0.55, wall * 0.85, 0.06)), Color(0.12, 0.08, 0.05), Vector3(0.0, wall * 0.42, radius * 0.97))
	for side: float in [-1.0, 1.0]:
		_add(hut, _box(Vector3(0.05, wall * 0.95, 0.1)), WOOD, Vector3(side * radius * 0.32, wall * 0.47, radius * 0.98))


func _fence_post(parent: Node3D, at: Vector3, height: float) -> void:
	_add(parent, _cone(0.04, 0.03, height, 6), _tint(WOOD), at + Vector3(0.0, height * 0.5, 0.0))


func _banner(parent: Node3D, at: Vector3, height: float) -> void:
	_fence_post(parent, at, height)
	_add(parent, _box(Vector3(0.03, 0.3, 0.42)), TEAM, at + Vector3(0.0, height - 0.2, 0.22))


func _jar(parent: Node3D, at: Vector3, radius: float) -> void:
	_add(parent, _ball(radius), Color(0.62, 0.33, 0.2), at + Vector3(0.0, radius * 0.95, 0.0), Vector3.ZERO, Vector3(1.0, 1.15, 1.0))
	_add(parent, _cone(radius * 0.5, radius * 0.6, radius * 0.5), Color(0.5, 0.26, 0.16), at + Vector3(0.0, radius * 2.1, 0.0))


func _pad(parent: Node3D, size: float, color: Color) -> void:
	_add(parent, _cone(size * 0.5, size * 0.47, 0.03, 20), color, Vector3(0.0, 0.015, 0.0))


func _house(model: Node3D, _variant: int) -> void:
	_pad(model, 1.95, Color(0.6, 0.48, 0.32))
	_hut(model, Vector3(-0.1, 0.0, -0.12), 0.58, 0.5, 0.78, THATCH)
	_jar(model, Vector3(0.72, 0.0, 0.28), 0.1)
	_jar(model, Vector3(0.62, 0.0, 0.52), 0.08)
	_banner(model, Vector3(-0.7, 0.0, 0.62), 0.75)


func _town_center(model: Node3D, _variant: int) -> void:
	_pad(model, 3.0, Color(0.66, 0.53, 0.36))
	_hut(model, Vector3(-0.55, 0.0, -0.6), 0.82, 0.66, 1.15, THATCH)
	_hut(model, Vector3(0.75, 0.0, -0.7), 0.46, 0.45, 0.68, HIDE)
	_hut(model, Vector3(-0.85, 0.0, 0.72), 0.46, 0.45, 0.68, HIDE)
	for index: int in 9:
		var angle: float = TAU * index / 9.0
		_add(model, _ball(0.08, 6), _tint(STONE), Vector3(0.55 + cos(angle) * 0.26, 0.04, 0.55 + sin(angle) * 0.26))
	for index: int in 4:
		_add(model, _cone(0.04, 0.03, 0.42, 6), WOOD, Vector3(0.55, 0.12, 0.55), Vector3(62.0, index * 90.0, 0.0))
	_add(model, _cone(0.12, 0.0, 0.32, 7), Color(1.0, 0.55, 0.12), Vector3(0.55, 0.24, 0.55))
	_banner(model, Vector3(1.2, 0.0, 0.1), 1.25)
	_banner(model, Vector3(0.05, 0.0, 1.25), 1.25)
	_jar(model, Vector3(0.0, 0.0, 0.62), 0.11)


func _granary(model: Node3D, _variant: int) -> void:
	_pad(model, 2.9, Color(0.66, 0.55, 0.34))
	for spot: Vector3 in [Vector3(-0.62, 0.0, -0.55), Vector3(0.62, 0.0, -0.55), Vector3(-0.55, 0.0, 0.65)]:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			_fence_post(model, spot + Vector3(corner.x * 0.3, 0.0, corner.y * 0.3), 0.3)
		_add(model, _cone(0.44, 0.5, 0.6), _tint(MUD), spot + Vector3(0.0, 0.58, 0.0))
		_add(model, _cone(0.6, 0.04, 0.52), _tint(THATCH), spot + Vector3(0.0, 1.12, 0.0))
	for index: int in 3:
		_add(model, _cone(0.17, 0.14, 0.2), Color(0.55, 0.38, 0.2), Vector3(0.45 + index * 0.33, 0.1, 0.85 - index * 0.28))
		_add(model, _ball(0.14, 8), Color(0.75, 0.16, 0.2) if index % 2 == 0 else Color(0.86, 0.7, 0.3), Vector3(0.45 + index * 0.33, 0.2, 0.85 - index * 0.28), Vector3.ZERO, Vector3(1.0, 0.6, 1.0))
	_banner(model, Vector3(1.25, 0.0, -0.05), 0.95)


func _storage_pit(model: Node3D, _variant: int) -> void:
	_pad(model, 2.9, Color(0.56, 0.45, 0.31))
	for corner: Vector2 in [Vector2(-1.1, -1.0), Vector2(0.55, -1.0), Vector2(-1.1, 0.35), Vector2(0.55, 0.35)]:
		_fence_post(model, Vector3(corner.x, 0.0, corner.y), 0.85)
	_add(model, _box(Vector3(1.95, 0.07, 0.95)), HIDE, Vector3(-0.27, 1.02, -0.72), Vector3(24.0, 0.0, 0.0))
	_add(model, _box(Vector3(1.95, 0.07, 0.95)), HIDE.darkened(0.12), Vector3(-0.27, 1.02, 0.08), Vector3(-24.0, 0.0, 0.0))
	for row: int in 3:
		for index: int in 4 - row:
			_add(model, _cone(0.1, 0.1, 1.0, 8), _tint(WOOD), Vector3(0.95, 0.1 + row * 0.17, -0.75 + index * 0.2 + row * 0.1), Vector3(0.0, 0.0, 90.0), Vector3(1.0, 0.75, 1.0))
	for index: int in 9:
		_add(model, _ball(0.15, 6), _tint(STONE), Vector3(-0.75 + _rng.randf() * 0.55, 0.08 + _rng.randf() * 0.12, 0.8 + _rng.randf() * 0.35), Vector3(_rng.randf() * 90.0, _rng.randf() * 90.0, 0.0))
	for index: int in 7:
		_add(model, _ball(0.12, 6), _tint(Color(0.9, 0.7, 0.2)), Vector3(0.3 + _rng.randf() * 0.45, 0.07 + _rng.randf() * 0.1, 0.8 + _rng.randf() * 0.3))
	_banner(model, Vector3(1.25, 0.0, 0.45), 1.0)


func _foundation(model: Node3D, size: int) -> void:
	var half: float = size * 0.5 - 0.12
	_add(model, _box(Vector3(half * 2.0, 0.03, half * 2.0)), Color(0.5, 0.39, 0.26), Vector3(0.0, 0.015, 0.0))
	for index: int in size + 1:
		var offset: float = lerpf(-half, half, float(index) / size)
		for spot: Vector2 in [Vector2(offset, -half), Vector2(offset, half), Vector2(-half, offset), Vector2(half, offset)]:
			_fence_post(model, Vector3(spot.x, 0.0, spot.y), 0.42)
	for side: float in [-half, half]:
		_add(model, _box(Vector3(half * 2.0, 0.04, 0.04)), _tint(WOOD), Vector3(0.0, 0.32, side))
		_add(model, _box(Vector3(0.04, 0.04, half * 2.0)), _tint(WOOD), Vector3(side, 0.32, 0.0))
	for index: int in size * 2:
		_add(model, _cone(0.06, 0.06, 0.8, 7), _tint(WOOD), Vector3(-0.2, 0.09 + (index % 2) * 0.1, -0.3 + index * 0.12), Vector3(0.0, 0.0, 90.0))
	for index: int in size * 3:
		_add(model, _ball(0.1, 6), _tint(STONE), Vector3(_rng.randf_range(0.1, half - 0.15), 0.07, _rng.randf_range(0.1, half - 0.15)))


func _berries(model: Node3D, _variant: int) -> void:
	for index: int in 9:
		var spot: Vector3 = Vector3(_rng.randf_range(-0.27, 0.27), _rng.randf_range(0.14, 0.3), _rng.randf_range(-0.27, 0.27))
		_add(model, _ball(_rng.randf_range(0.13, 0.19), 7), _tint(Color(0.2, 0.38, 0.12)), spot)
	for index: int in 26:
		var angle: float = _rng.randf() * TAU
		var height: float = _rng.randf_range(0.12, 0.48)
		var radius: float = 0.44 - height * 0.4
		_add(model, _ball(0.035, 6), Color(0.85, 0.1, 0.16), Vector3(cos(angle) * radius, height, sin(angle) * radius))


func _mine(model: Node3D, variant: int) -> void:
	var is_gold: bool = variant < 2
	for index: int in 9:
		var radius: float = _rng.randf_range(0.14, 0.26)
		var color: Color = _tint(Color(0.45, 0.38, 0.28) if is_gold else Color(0.62, 0.62, 0.61))
		_add(model, _ball(radius, 6), color, Vector3(_rng.randf_range(-0.28, 0.28), radius * 0.6, _rng.randf_range(-0.28, 0.28)), Vector3(_rng.randf() * 180.0, _rng.randf() * 180.0, 0.0), Vector3(1.0, 1.2, 1.0))
	if is_gold:
		for index: int in 22:
			var angle: float = _rng.randf() * TAU
			var height: float = _rng.randf_range(0.08, 0.42)
			var radius: float = 0.46 - height * 0.45
			_add(model, _ball(0.07, 5), _tint(Color(1.0, 0.8, 0.18)), Vector3(cos(angle) * radius, height, sin(angle) * radius), Vector3(_rng.randf() * 180.0, 0.0, 0.0))


func _tree(model: Node3D, variant: int) -> void:
	if variant >= 3:
		var lean: float = _rng.randf_range(-6.0, 6.0)
		var top: Vector3 = Vector3(0.0, 1.35, 0.0)
		_add(model, _cone(0.09, 0.05, 1.4, 7), Color(0.5, 0.38, 0.24), Vector3(0.0, 0.68, 0.0), Vector3(lean, 0.0, lean) * 0.3)
		for index: int in 9:
			var frond: Node3D = Node3D.new()
			frond.position = top
			frond.rotation_degrees = Vector3(0.0, index * 40.0 + _rng.randf_range(-9.0, 9.0), 0.0)
			model.add_child(frond)
			_add(frond, _box(Vector3(0.12, 0.02, 0.42)), _tint(Color(0.3, 0.48, 0.14)), Vector3(0.0, 0.06, 0.2), Vector3(-12.0, 0.0, 0.0))
			_add(frond, _box(Vector3(0.09, 0.02, 0.4)), _tint(Color(0.24, 0.42, 0.12)), Vector3(0.0, -0.03, 0.55), Vector3(34.0, 0.0, 0.0))
		return
	_add(model, _cone(0.08, 0.06, 0.7, 7), Color(0.36, 0.25, 0.15), Vector3(0.0, 0.35, 0.0))
	var green: Color = [Color(0.2, 0.36, 0.12), Color(0.26, 0.4, 0.14), Color(0.16, 0.31, 0.13)][variant]
	for index: int in 13:
		var height: float = _rng.randf_range(0.5, 1.5)
		var spread: float = 0.4 * (1.0 - absf(height - 0.85) / 1.0)
		var angle: float = _rng.randf() * TAU
		_add(model, _ball(_rng.randf_range(0.18, 0.28), 7), _tint(green, 0.05), Vector3(cos(angle) * spread, height, sin(angle) * spread))


# --- later buildings --------------------------------------------------------

func _block(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	_add(parent, _box(size), color, at + Vector3(0.0, size.y * 0.5, 0.0))


## Flat-roofed mud brick house with parapet, door and beam ends.
func _brick_house(parent: Node3D, at: Vector3, size: Vector3, color: Color = MUD) -> void:
	color = _wall_color(color)
	if _style != CivData.Style.BABYLONIAN:
		_styled_house(parent, at, size, color)
		return
	_block(parent, size, at, color)
	var top: Vector3 = at + Vector3(0.0, size.y, 0.0)
	for side: float in [-1.0, 1.0]:
		_block(parent, Vector3(size.x, 0.1, 0.07), top + Vector3(0.0, 0.0, side * (size.z * 0.5 - 0.035)), color.lightened(0.12))
		_block(parent, Vector3(0.07, 0.1, size.z), top + Vector3(side * (size.x * 0.5 - 0.035), 0.0, 0.0), color.lightened(0.12))
	_block(parent, Vector3(0.2, minf(0.42, size.y * 0.7), 0.04), at + Vector3(0.0, 0.0, size.z * 0.5), Color(0.14, 0.09, 0.06))
	for index: int in 4:
		_add(parent, _cone(0.025, 0.025, 0.12, 5), WOOD, at + Vector3(size.x * 0.5, size.y * 0.86, lerpf(-0.36, 0.36, index / 3.0) * size.z), Vector3(0.0, 0.0, 90.0))


func _wall_color(color: Color) -> Color:
	match _style:
		CivData.Style.EGYPTIAN:
			return color.lerp(Color(0.93, 0.82, 0.58), 0.75)
		CivData.Style.GREEK:
			return color.lerp(Color(0.95, 0.93, 0.88), 0.85)
		CivData.Style.ASIAN:
			return color.lerp(Color(0.9, 0.86, 0.76), 0.8)
	return color


func _styled_house(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> void:
	var door: Vector3 = Vector3(0.2, minf(0.42, size.y * 0.7), 0.05)
	match _style:
		CivData.Style.EGYPTIAN:
			# Walls lean inwards below a painted cornice.
			_frustum(parent, at, size, 0.88, color)
			_block(parent, Vector3(size.x * 0.92, 0.05, size.z * 0.92), at + Vector3(0.0, size.y - 0.07, 0.0), Color(0.72, 0.3, 0.2))
			_block(parent, Vector3(size.x * 0.98, 0.08, size.z * 0.98), at + Vector3(0.0, size.y - 0.02, 0.0), color.lightened(0.15))
			door.z = 0.12
		CivData.Style.GREEK:
			_block(parent, size, at, color)
			_gable(parent, Vector3(size.x + 0.16, minf(0.42, size.z * 0.36), size.z + 0.16), at + Vector3(0.0, size.y, 0.0), THATCH)
		CivData.Style.ASIAN:
			_block(parent, size, at, color)
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				_block(parent, Vector3(0.09, size.y, 0.09), at + Vector3(corner.x * size.x * 0.5, 0.0, corner.y * size.z * 0.5), Color(0.45, 0.16, 0.1))
			_hip_roof(parent, at + Vector3(0.0, size.y, 0.0), size)
	_block(parent, door, at + Vector3(0.0, 0.0, size.z * 0.5), Color(0.14, 0.09, 0.06))


## A block whose top is smaller than its base.
func _frustum(parent: Node3D, at: Vector3, size: Vector3, taper: float, color: Color) -> void:
	var holder: Node3D = Node3D.new()
	holder.position = at
	holder.scale = Vector3(size.x, 1.0, size.z)
	parent.add_child(holder)
	_add(holder, _cone(0.7071, 0.7071 * taper, size.y, 4), color, Vector3(0.0, size.y * 0.5, 0.0), Vector3(0.0, 45.0, 0.0))


## East Asian roof: wide flat eaves below a steeper top.
func _hip_roof(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var tiles: Color = Color(0.27, 0.34, 0.36)
	_frustum(parent, at, Vector3(size.x + 0.42, 0.15, size.z + 0.42), 0.66, tiles)
	_frustum(parent, at + Vector3(0.0, 0.15, 0.0), Vector3((size.x + 0.42) * 0.66, 0.3, (size.z + 0.42) * 0.66), 0.25, tiles.lightened(0.08))
	_block(parent, Vector3(size.x * 0.28, 0.07, 0.07), at + Vector3(0.0, 0.43, 0.0), Color(0.62, 0.22, 0.14))


func _columns(parent: Node3D, from: Vector3, to: Vector3, count: int, height: float, color: Color) -> void:
	match _style:
		CivData.Style.EGYPTIAN:
			color = Color(0.85, 0.66, 0.38)
		CivData.Style.GREEK:
			color = Color(0.97, 0.96, 0.92)
		CivData.Style.ASIAN:
			color = Color(0.62, 0.18, 0.12)
	for index: int in count:
		var spot: Vector3 = from.lerp(to, float(index) / (count - 1))
		_add(parent, _cone(0.075, 0.06, height, 10), color, spot + Vector3(0.0, height * 0.5, 0.0))
		_block(parent, Vector3(0.18, 0.05, 0.18), spot + Vector3(0.0, height, 0.0), color.lightened(0.1))
		_block(parent, Vector3(0.18, 0.05, 0.18), spot, color.lightened(0.1))


## Gabled roof; the ridge runs along x.
func _gable(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	if _style == CivData.Style.ASIAN:
		_hip_roof(parent, at, Vector3(size.x - 0.3, size.y, size.z - 0.3))
		return
	if _style == CivData.Style.GREEK:
		color = Color(0.74, 0.36, 0.22)
	var prism: PrismMesh = PrismMesh.new()
	prism.size = Vector3(size.z, size.y, size.x)
	_add(parent, prism, color, at + Vector3(0.0, size.y * 0.5, 0.0), Vector3(0.0, 90.0, 0.0))


func _house_late(model: Node3D, _variant: int) -> void:
	_pad(model, 1.95, Color(0.6, 0.48, 0.32))
	_brick_house(model, Vector3(-0.12, 0.0, -0.12), Vector3(1.15, 0.62, 1.05), Color(0.78, 0.64, 0.45))
	_brick_house(model, Vector3(-0.3, 0.62, -0.25), Vector3(0.62, 0.42, 0.6), Color(0.8, 0.67, 0.49))
	_jar(model, Vector3(0.68, 0.0, 0.35), 0.1)
	_banner(model, Vector3(-0.75, 0.0, 0.6), 0.85)


func _town_center_late(model: Node3D, _variant: int) -> void:
	var plaster: Color = Color(0.82, 0.7, 0.52)
	_block(model, Vector3(2.8, 0.1, 2.8), Vector3.ZERO, Color(0.68, 0.57, 0.42))
	_brick_house(model, Vector3(-0.4, 0.1, -0.45), Vector3(1.7, 0.85, 1.5), plaster)
	_brick_house(model, Vector3(-0.5, 0.95, -0.55), Vector3(1.0, 0.55, 0.9), plaster.lightened(0.08))
	_columns(model, Vector3(-1.1, 0.1, 0.62), Vector3(0.35, 0.1, 0.62), 5, 0.7, Color(0.62, 0.24, 0.16))
	_block(model, Vector3(1.75, 0.08, 0.5), Vector3(-0.38, 0.84, 0.52), plaster.darkened(0.08))
	_brick_house(model, Vector3(0.95, 0.1, -0.75), Vector3(0.7, 0.6, 0.9), plaster.darkened(0.05))
	_jar(model, Vector3(0.95, 0.1, 0.35), 0.12)
	_jar(model, Vector3(1.15, 0.1, 0.15), 0.09)
	_banner(model, Vector3(1.2, 0.1, 1.15), 1.3)
	_banner(model, Vector3(-1.2, 0.1, 1.2), 1.3)


func _barracks(model: Node3D, _variant: int) -> void:
	_pad(model, 2.95, Color(0.62, 0.49, 0.33))
	_brick_house(model, Vector3(0.0, 0.0, -0.75), Vector3(2.3, 0.75, 0.9))
	_brick_house(model, Vector3(-0.85, 0.0, 0.25), Vector3(0.65, 0.6, 1.0), MUD.darkened(0.06))
	for index: int in 3:
		var at: Vector3 = Vector3(0.1 + index * 0.4, 0.0, 0.55)
		_fence_post(model, at, 0.6)
		_add(model, _cone(0.03, 0.03, 0.4, 5), WOOD, at + Vector3(0.0, 0.42, 0.0), Vector3(0.0, 0.0, 90.0))
		_add(model, _ball(0.09), HIDE, at + Vector3(0.0, 0.62, 0.0))
	for index: int in 3:
		_add(model, _cone(0.15, 0.15, 0.04, 12), TEAM if index % 2 == 0 else HIDE, Vector3(-0.35 + index * 0.5, 0.42, -0.27), Vector3(90.0, 0.0, 0.0))
	_banner(model, Vector3(1.15, 0.0, 0.2), 1.1)


func _dock(model: Node3D, _variant: int) -> void:
	for x: int in 4:
		for z: int in 4:
			_add(model, _cone(0.06, 0.06, 0.5, 6), WOOD.darkened(0.2), Vector3(-1.2 + x * 0.8, 0.05, -1.2 + z * 0.8))
	for index: int in 14:
		_block(model, Vector3(2.7, 0.05, 0.17), Vector3(0.0, 0.26, -1.25 + index * 0.193), _tint(WOOD.lightened(0.12), 0.05))
	_brick_house(model, Vector3(-0.5, 0.3, -0.6), Vector3(1.2, 0.6, 1.0), Color(0.6, 0.45, 0.3))
	_gable(model, Vector3(1.4, 0.45, 1.2), Vector3(-0.5, 0.98, -0.6), THATCH)
	_fence_post(model, Vector3(0.9, 0.3, 0.6), 1.1)
	_add(model, _cone(0.03, 0.03, 0.9, 5), WOOD, Vector3(0.65, 1.3, 0.6), Vector3(0.0, 0.0, 70.0))
	for index: int in 3:
		_add(model, _cone(0.14, 0.14, 0.26, 10), _tint(Color(0.5, 0.33, 0.18)), Vector3(0.2 + index * 0.32, 0.43, 0.95 - index * 0.1))
	_banner(model, Vector3(1.2, 0.3, -1.1), 1.2)


func _market(model: Node3D, _variant: int) -> void:
	_pad(model, 2.95, Color(0.68, 0.55, 0.37))
	_brick_house(model, Vector3(-0.55, 0.0, -0.75), Vector3(1.4, 0.7, 0.9))
	var cloths: Array[Color] = [Color(0.75, 0.25, 0.2), Color(0.85, 0.7, 0.3), TEAM]
	var spots: Array[Vector3] = [Vector3(0.85, 0.0, -0.7), Vector3(-0.75, 0.0, 0.55), Vector3(0.6, 0.0, 0.6)]
	for index: int in 3:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			_fence_post(model, spots[index] + Vector3(corner.x * 0.36, 0.0, corner.y * 0.3), 0.62)
		_add(model, _box(Vector3(0.9, 0.04, 0.78)), cloths[index], spots[index] + Vector3(0.0, 0.66, 0.0), Vector3(9.0, 0.0, 0.0))
		_block(model, Vector3(0.6, 0.25, 0.3), spots[index] + Vector3(0.0, 0.0, 0.1), WOOD)
		for item: int in 4:
			_add(model, _ball(0.06, 6), cloths[(index + item) % 3], spots[index] + Vector3(-0.2 + item * 0.13, 0.29, 0.12))
	_jar(model, Vector3(0.0, 0.0, 0.1), 0.12)


func _farm(model: Node3D, _variant: int) -> void:
	_block(model, Vector3(2.85, 0.04, 2.85), Vector3.ZERO, Color(0.36, 0.25, 0.15))
	for row: int in 9:
		var z: float = -1.2 + row * 0.3
		_add(model, _cone(0.09, 0.09, 2.7, 6), Color(0.42, 0.3, 0.18), Vector3(0.0, 0.03, z), Vector3(0.0, 0.0, 90.0), Vector3(1.0, 1.0, 0.8))
		for index: int in 15:
			_add(model, _cone(0.045, 0.0, _rng.randf_range(0.16, 0.26), 4), _tint(Color(0.62, 0.6, 0.2)), Vector3(-1.25 + index * 0.178, 0.17, z + _rng.randf_range(-0.03, 0.03)))


func _archery_range(model: Node3D, _variant: int) -> void:
	_pad(model, 2.95, Color(0.56, 0.52, 0.28))
	_brick_house(model, Vector3(-0.5, 0.0, -0.85), Vector3(1.5, 0.65, 0.75))
	_gable(model, Vector3(1.7, 0.4, 0.95), Vector3(-0.5, 0.68, -0.85), THATCH)
	for index: int in 3:
		var at: Vector3 = Vector3(1.1, 0.0, -0.75 + index * 0.62)
		_fence_post(model, at, 0.4)
		for ring: int in 3:
			_add(model, _cone(0.24 - ring * 0.08, 0.24 - ring * 0.08, 0.05 + ring * 0.02, 14), [Color(0.85, 0.78, 0.6), Color(0.75, 0.2, 0.15), Color(0.95, 0.85, 0.3)][ring], at + Vector3(-0.03, 0.5, 0.0), Vector3(0.0, 0.0, 90.0))
	for index: int in 4:
		_fence_post(model, Vector3(-1.1 + index * 0.45, 0.0, 1.0), 0.35)
	_add(model, _box(Vector3(1.5, 0.05, 0.05)), WOOD, Vector3(-0.45, 0.3, 1.0))
	_banner(model, Vector3(-1.2, 0.0, 0.3), 1.05)


func _stable(model: Node3D, _variant: int) -> void:
	_pad(model, 2.95, Color(0.6, 0.48, 0.3))
	_block(model, Vector3(2.3, 0.62, 0.12), Vector3(0.0, 0.0, -1.1), MUD)
	for index: int in 4:
		_block(model, Vector3(0.1, 0.62, 0.95), Vector3(-1.1 + index * 0.73, 0.0, -0.68), MUD.darkened(0.05))
	_gable(model, Vector3(2.5, 0.42, 1.25), Vector3(0.0, 0.62, -0.68), THATCH)
	for index: int in 5:
		_fence_post(model, Vector3(-1.15 + index * 0.57, 0.0, 1.0), 0.42)
	for height: float in [0.18, 0.34]:
		_add(model, _box(Vector3(2.3, 0.04, 0.04)), WOOD, Vector3(0.0, height, 1.0))
		_add(model, _box(Vector3(0.04, 0.04, 1.1)), WOOD, Vector3(1.15, height, 0.45))
	var horse: Node3D = Node3D.new()
	horse.position = Vector3(0.1, 0.0, 0.42)
	horse.rotation_degrees.y = 70.0
	model.add_child(horse)
	_horse(horse, Color(0.45, 0.28, 0.16), 0.0)
	_add(model, _ball(0.22, 8), THATCH, Vector3(-0.85, 0.08, 0.4), Vector3.ZERO, Vector3(1.0, 0.6, 1.0))
	_banner(model, Vector3(-1.2, 0.0, 0.1), 1.1)


func _government_center(model: Node3D, _variant: int) -> void:
	var stone: Color = _wall_color(Color(0.84, 0.77, 0.63))
	_block(model, Vector3(2.8, 0.14, 2.6), Vector3.ZERO, stone.darkened(0.12))
	_block(model, Vector3(2.2, 0.95, 1.3), Vector3(0.0, 0.14, -0.45), stone)
	if _style in [CivData.Style.BABYLONIAN, CivData.Style.EGYPTIAN]:
		_block(model, Vector3(1.3, 0.45, 0.8), Vector3(0.0, 1.09, -0.5), stone.lightened(0.06))
	_block(model, Vector3(2.45, 0.1, 2.0), Vector3(0.0, 1.05, -0.15), stone.darkened(0.06))
	_columns(model, Vector3(-1.05, 0.14, 0.7), Vector3(1.05, 0.14, 0.7), 6, 0.9, Color(0.3, 0.36, 0.62))
	_block(model, Vector3(0.4, 0.6, 0.05), Vector3(0.0, 0.14, 0.21), Color(0.15, 0.1, 0.07))
	if _style == CivData.Style.GREEK or _style == CivData.Style.ASIAN:
		_gable(model, Vector3(2.45, 0.62, 2.0), Vector3(0.0, 1.15, -0.15), THATCH)
	elif _style == CivData.Style.EGYPTIAN:
		_pylons(model, Vector3(0.0, 0.14, 0.95), 1.25, stone)
	_banner(model, Vector3(1.2, 0.14, 1.05), 1.2)
	_banner(model, Vector3(-1.2, 0.14, 1.05), 1.2)


func _temple(model: Node3D, _variant: int) -> void:
	var stone: Color = _wall_color(Color(0.86, 0.79, 0.66))
	for step: int in 3:
		_block(model, Vector3(2.8 - step * 0.45, 0.24, 2.8 - step * 0.45), Vector3(0.0, step * 0.24, 0.0), stone.darkened(0.12 - step * 0.05))
	for step: int in 6:
		_block(model, Vector3(0.6, 0.12, 0.13), Vector3(0.0, step * 0.12, 1.45 - step * 0.09), stone.lightened(0.05))
	_block(model, Vector3(1.1, 0.6, 1.1), Vector3(0.0, 0.72, -0.15), stone)
	_columns(model, Vector3(-0.5, 0.72, 0.6), Vector3(0.5, 0.72, 0.6), 4, 0.58, Color(0.7, 0.28, 0.18))
	_block(model, Vector3(1.4, 0.1, 1.6), Vector3(0.0, 1.32, 0.0), stone.lightened(0.05))
	if _style == CivData.Style.GREEK:
		_gable(model, Vector3(1.4, 0.45, 1.6), Vector3(0.0, 1.42, 0.0), THATCH)
		_banner(model, Vector3(1.2, 0.0, 1.2), 1.1)
		return
	if _style == CivData.Style.ASIAN:
		_hip_roof(model, Vector3(0.0, 1.42, 0.0), Vector3(1.2, 0.4, 1.3))
		_block(model, Vector3(0.6, 0.35, 0.6), Vector3(0.0, 1.75, 0.0), stone)
		_hip_roof(model, Vector3(0.0, 2.1, 0.0), Vector3(0.6, 0.3, 0.6))
		_banner(model, Vector3(1.2, 0.0, 1.2), 1.1)
		return
	if _style == CivData.Style.EGYPTIAN:
		_pylons(model, Vector3(0.0, 0.24, 1.05), 1.1, stone)
	_add(model, _cone(0.18, 0.1, 0.16, 10), Color(0.8, 0.62, 0.2), Vector3(0.0, 1.5, 0.0))
	_add(model, _cone(0.1, 0.0, 0.3, 7), Color(1.0, 0.55, 0.12), Vector3(0.0, 1.7, 0.0))
	_banner(model, Vector3(1.2, 0.0, 1.2), 1.1)


func _academy(model: Node3D, _variant: int) -> void:
	var stone: Color = _wall_color(Color(0.88, 0.84, 0.76))
	for step: int in 2:
		_block(model, Vector3(2.8 - step * 0.2, 0.1, 2.3 - step * 0.2), Vector3(0.0, step * 0.1, -0.1), stone.darkened(0.1))
	_block(model, Vector3(1.9, 0.85, 1.2), Vector3(0.0, 0.2, -0.15), stone.darkened(0.05))
	_columns(model, Vector3(-1.1, 0.2, 0.75), Vector3(1.1, 0.2, 0.75), 7, 0.85, stone)
	_columns(model, Vector3(1.1, 0.2, 0.75), Vector3(1.1, 0.2, -0.95), 5, 0.85, stone)
	_block(model, Vector3(2.5, 0.12, 2.0), Vector3(0.0, 1.1, -0.1), stone.lightened(0.04))
	_gable(model, Vector3(2.55, 0.5, 2.05), Vector3(0.0, 1.22, -0.1), Color(0.72, 0.36, 0.22))
	_banner(model, Vector3(-1.2, 0.0, 1.25), 1.2)


func _siege_workshop(model: Node3D, _variant: int) -> void:
	_pad(model, 2.95, Color(0.55, 0.44, 0.31))
	for corner: Vector2 in [Vector2(-1.15, -1.1), Vector2(1.05, -1.1), Vector2(-1.15, 0.1), Vector2(1.05, 0.1)]:
		_fence_post(model, Vector3(corner.x, 0.0, corner.y), 0.85)
	_block(model, Vector3(2.2, 0.8, 0.1), Vector3(-0.05, 0.0, -1.1), WOOD.lightened(0.08))
	_gable(model, Vector3(2.6, 0.55, 1.5), Vector3(-0.05, 0.85, -0.5), Color(0.55, 0.38, 0.22))
	var engine: Node3D = Node3D.new()
	engine.position = Vector3(0.35, 0.0, 0.7)
	engine.rotation_degrees.y = 60.0
	model.add_child(engine)
	_catapult(engine, 0.9, 40.0, WOOD)
	for index: int in 5:
		_add(model, _ball(0.12, 6), _tint(STONE), Vector3(-1.0 + (index % 3) * 0.2, 0.1 + (index / 3) * 0.16, 0.75))
	_banner(model, Vector3(-1.2, 0.0, 0.35), 1.15)


## Two tapered gate towers with painted bands, as in front of Egyptian temples.
func _pylons(model: Node3D, at: Vector3, height: float, color: Color) -> void:
	for side: float in [-1.0, 1.0]:
		var foot: Vector3 = at + Vector3(side * 0.72, 0.0, 0.0)
		_frustum(model, foot, Vector3(0.7, height, 0.34), 0.78, color.lightened(0.04))
		_block(model, Vector3(0.6, 0.07, 0.3), foot + Vector3(0.0, height, 0.0), Color(0.24, 0.5, 0.5))
		_block(model, Vector3(0.34, 0.4, 0.05), foot + Vector3(0.0, height * 0.35, 0.15), Color(0.72, 0.32, 0.2))


func _wonder(model: Node3D, _variant: int) -> void:
	match _style:
		CivData.Style.EGYPTIAN:
			_wonder_pyramid(model)
			return
		CivData.Style.GREEK:
			_wonder_statue(model)
			return
		CivData.Style.ASIAN:
			_wonder_pagoda(model)
			return
	var stone: Color = Color(0.85, 0.75, 0.55)
	for step: int in 6:
		_block(model, Vector3(4.8 - step * 0.66, 0.5, 4.8 - step * 0.66), Vector3(0.0, step * 0.5, 0.0), stone.lightened(step * 0.02) if step % 2 == 0 else stone.darkened(0.06))
	for step: int in 24:
		_block(model, Vector3(0.7, 0.125, 0.12), Vector3(0.0, step * 0.125, 2.6 - step * 0.082), stone.lightened(0.14))
	_block(model, Vector3(1.1, 0.6, 1.1), Vector3(0.0, 3.0, 0.0), Color(0.3, 0.36, 0.62))
	_add(model, _cone(0.85, 0.0, 0.6, 4), Color(0.95, 0.76, 0.25), Vector3(0.0, 3.9, 0.0), Vector3(0.0, 45.0, 0.0))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_banner(model, Vector3(corner.x * 2.1, 0.5, corner.y * 2.1), 1.1)


func _wonder_pyramid(model: Node3D) -> void:
	var stone: Color = Color(0.9, 0.8, 0.58)
	_block(model, Vector3(4.9, 0.08, 4.9), Vector3.ZERO, stone.darkened(0.2))
	for step: int in 16:
		var width: float = 4.0 - step * 0.22
		_frustum(model, Vector3(-0.25, 0.08 + step * 0.19, -0.25), Vector3(width, 0.19, width), 0.97, _tint(stone, 0.05))
	_frustum(model, Vector3(-0.25, 3.12, -0.25), Vector3(0.52, 0.42, 0.52), 0.02, Color(1.0, 0.82, 0.3))
	for index: int in 5:
		_block(model, Vector3(0.24, 0.12, 0.24), Vector3(2.1, 0.08, -1.6 + index * 0.75), stone)
		_add(model, _ball(0.13, 8), stone.lightened(0.1), Vector3(2.1, 0.3, -1.6 + index * 0.75))
	_brick_house(model, Vector3(-0.2, 0.08, 2.0), Vector3(1.1, 0.5, 0.6), stone)
	_banner(model, Vector3(-2.2, 0.0, 2.2), 1.2)
	_banner(model, Vector3(2.2, 0.0, 2.2), 1.2)


## A bronze giant on a marble pedestal.
func _wonder_statue(model: Node3D) -> void:
	var marble: Color = Color(0.94, 0.92, 0.87)
	var bronze: Color = Color(0.72, 0.5, 0.22)
	for step: int in 4:
		_block(model, Vector3(4.8 - step * 0.5, 0.18, 4.8 - step * 0.5), Vector3(0.0, step * 0.18, 0.0), marble.darkened(0.12 - step * 0.03))
	_block(model, Vector3(1.9, 0.9, 1.9), Vector3(0.0, 0.72, 0.0), marble)
	_block(model, Vector3(2.1, 0.12, 2.1), Vector3(0.0, 1.62, 0.0), marble.lightened(0.05))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_columns(model, Vector3(corner.x * 1.4, 0.72, corner.y * 1.4), Vector3(corner.x * 1.4, 0.72, corner.y * 1.0), 2, 0.8, marble)
		_banner(model, Vector3(corner.x * 2.1, 0.0, corner.y * 2.1), 1.1)
	for side: float in [-1.0, 1.0]:
		_add(model, _cone(0.17, 0.23, 1.1, 10), bronze, Vector3(side * 0.27, 2.28, 0.0), Vector3(0.0, 0.0, side * 5.0))
		_block(model, Vector3(0.28, 0.12, 0.45), Vector3(side * 0.31, 1.74, 0.08), bronze.darkened(0.1))
	_add(model, _cone(0.46, 0.34, 0.45, 12), bronze.lightened(0.12), Vector3(0.0, 2.9, 0.0))
	_add(model, _cone(0.33, 0.45, 0.85, 12), bronze, Vector3(0.0, 3.45, 0.0), Vector3.ZERO, Vector3(1.0, 1.0, 0.72))
	_add(model, _cone(0.13, 0.13, 0.2, 9), bronze, Vector3(0.0, 3.95, 0.0))
	_add(model, _ball(0.25, 14), bronze.lightened(0.05), Vector3(0.0, 4.2, 0.0))
	for index: int in 9:
		_add(model, _cone(0.04, 0.0, 0.32, 5), Color(1.0, 0.82, 0.3), Vector3(cos(index * 0.7) * 0.24, 4.42, sin(index * 0.7) * 0.24), Vector3(sin(index * 0.7) * 25.0, 0.0, -cos(index * 0.7) * 25.0))
	# One arm holds a torch up high, the other rests on a shield.
	_add(model, _cone(0.1, 0.13, 0.8, 9), bronze, Vector3(0.52, 4.1, 0.0), Vector3(0.0, 0.0, -14.0))
	_add(model, _cone(0.08, 0.15, 0.25, 9), Color(0.9, 0.7, 0.25), Vector3(0.63, 4.6, 0.0))
	_add(model, _cone(0.15, 0.0, 0.42, 8), Color(1.0, 0.55, 0.12), Vector3(0.63, 4.92, 0.0))
	_add(model, _cone(0.13, 0.1, 0.8, 9), bronze, Vector3(-0.52, 3.35, 0.1), Vector3(0.0, 0.0, -12.0))
	_add(model, _cone(0.5, 0.5, 0.08, 18), TEAM, Vector3(-0.55, 2.45, 0.45), Vector3(82.0, 0.0, 0.0))


func _wonder_pagoda(model: Node3D) -> void:
	var stone: Color = Color(0.72, 0.7, 0.64)
	for step: int in 3:
		_block(model, Vector3(4.8 - step * 0.6, 0.2, 4.8 - step * 0.6), Vector3(0.0, step * 0.2, 0.0), stone.lightened(step * 0.06))
	for step: int in 5:
		_block(model, Vector3(0.9, 0.12, 0.14), Vector3(0.0, step * 0.12, 2.5 - step * 0.14), stone.lightened(0.25))
	for floor_index: int in 5:
		var width: float = 2.4 - floor_index * 0.36
		var base: Vector3 = Vector3(0.0, 0.6 + floor_index * 0.74, 0.0)
		_block(model, Vector3(width, 0.56, width), base, Color(0.92, 0.87, 0.76))
		for side: float in [-0.5, 0.5]:
			_columns(model, base + Vector3(-width * 0.5, 0.0, width * side), base + Vector3(width * 0.5, 0.0, width * side), 4, 0.52, WOOD)
			_columns(model, base + Vector3(width * side, 0.0, -width * 0.5), base + Vector3(width * side, 0.0, width * 0.5), 4, 0.52, WOOD)
		_hip_roof(model, base + Vector3(0.0, 0.56, 0.0), Vector3(width + 0.2, 0.3, width + 0.2))
	_add(model, _cone(0.09, 0.02, 0.9, 8), Color(1.0, 0.8, 0.28), Vector3(0.0, 5.2, 0.0))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_banner(model, Vector3(corner.x * 2.1, 0.0, corner.y * 2.1), 1.2)


func _ruins(model: Node3D, _variant: int) -> void:
	var stone: Color = Color(0.72, 0.68, 0.58)
	_block(model, Vector3(1.8, 0.1, 1.8), Vector3.ZERO, stone.darkened(0.2))
	for index: int in 6:
		var height: float = [0.95, 0.5, 0.8, 0.3, 0.65, 0.9][index]
		var at: Vector3 = Vector3(-0.65 + (index % 3) * 0.65, 0.1, -0.6 if index < 3 else 0.55)
		_add(model, _cone(0.1, 0.09, height, 9), _tint(stone), at + Vector3(0.0, height * 0.5, 0.0))
	_block(model, Vector3(0.85, 0.12, 0.22), Vector3(-0.35, 0.95, -0.6), stone)
	_add(model, _cone(0.1, 0.1, 0.7, 9), stone, Vector3(0.1, 0.2, 0.0), Vector3(90.0, 35.0, 0.0))
	for index: int in 7:
		_add(model, _box(Vector3.ONE * _rng.randf_range(0.08, 0.18)), _tint(stone), Vector3(_rng.randf_range(-0.8, 0.8), 0.14, _rng.randf_range(-0.8, 0.8)), Vector3(0.0, _rng.randf() * 90.0, 15.0))


func _wall(model: Node3D, level: int) -> void:
	var color: Color = [Color(0.62, 0.52, 0.38), Color(0.68, 0.64, 0.56), Color(0.76, 0.74, 0.7)][level]
	var height: float = 0.55 + level * 0.16
	_block(model, Vector3(1.0, height, 1.0), Vector3.ZERO, color)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_block(model, Vector3(0.3, 0.14 + level * 0.04, 0.3), Vector3(corner.x * 0.35, height, corner.y * 0.35), color.lightened(0.08))
	if level > 0:
		_block(model, Vector3(1.02, 0.08, 1.02), Vector3(0.0, height * 0.55, 0.0), color.darkened(0.14))


func _tower(model: Node3D, level: int) -> void:
	_pad(model, 1.95, Color(0.58, 0.47, 0.33))
	if level == 0:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			_add(model, _cone(0.07, 0.06, 1.7, 6), WOOD, Vector3(corner.x * 0.4, 0.85, corner.y * 0.4), Vector3(corner.y * -4.0, 0.0, corner.x * 4.0))
		for height: float in [0.5, 1.0]:
			for side: float in [-0.4, 0.4]:
				_add(model, _box(Vector3(0.8, 0.05, 0.05)), WOOD, Vector3(0.0, height, side))
				_add(model, _box(Vector3(0.05, 0.05, 0.8)), WOOD, Vector3(side, height, 0.0))
		_block(model, Vector3(1.05, 0.08, 1.05), Vector3(0.0, 1.6, 0.0), WOOD.lightened(0.1))
		_add(model, _cone(0.8, 0.05, 0.5, 12), THATCH, Vector3(0.0, 2.35, 0.0))
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			_fence_post(model, Vector3(corner.x * 0.42, 1.65, corner.y * 0.42), 0.5)
	else:
		var color: Color = [MUD, Color(0.7, 0.64, 0.54), Color(0.74, 0.72, 0.68)][level - 1]
		var height: float = 1.5 + level * 0.2
		_add(model, _cone(0.85, 0.62, height, 4), color, Vector3(0.0, height * 0.5, 0.0), Vector3(0.0, 45.0, 0.0))
		_block(model, Vector3(1.12, 0.16, 1.12), Vector3(0.0, height, 0.0), color.lightened(0.08))
		for index: int in 3:
			for side: float in [-0.48, 0.48]:
				_block(model, Vector3(0.2, 0.18, 0.12), Vector3(-0.42 + index * 0.42, height + 0.16, side), color.lightened(0.1))
				_block(model, Vector3(0.12, 0.18, 0.2), Vector3(side, height + 0.16, -0.42 + index * 0.42), color.lightened(0.1))
		if level == 3:
			_add(model, _box(Vector3(0.08, 0.08, 0.9)), WOOD, Vector3(0.0, height + 0.4, 0.1))
			_add(model, _box(Vector3(0.8, 0.05, 0.05)), WOOD, Vector3(0.0, height + 0.42, 0.4))
	_banner(model, Vector3(0.7, 0.0, 0.7), 0.9)


func _fish(model: Node3D, _variant: int) -> void:
	for index: int in 3:
		var angle: float = _rng.randf() * 360.0
		var at: Vector3 = Vector3(_rng.randf_range(-0.25, 0.25), 0.03, _rng.randf_range(-0.25, 0.25))
		_add(model, _ball(0.15, 8), _tint(Color(0.62, 0.72, 0.78)), at, Vector3(-18.0, angle, 0.0), Vector3(0.45, 0.5, 1.2))
		_add(model, _cone(0.09, 0.0, 0.14, 3), Color(0.5, 0.62, 0.7), at + Vector3(0.0, 0.08, 0.0), Vector3(0.0, angle, 0.0), Vector3(0.3, 1.0, 1.0))
	for index: int in 9:
		var spread: float = TAU * index / 9.0
		_add(model, _ball(0.035, 5), Color(0.9, 0.96, 1.0), Vector3(cos(spread) * 0.36, 0.02, sin(spread) * 0.36), Vector3.ZERO, Vector3(1.6, 0.4, 1.6))


## Pictures for technologies: sword, shield, axe, pick, hammer, wheel, flame, arrow.
func _icon(model: Node3D, index: int) -> void:
	var steel: Color = Color(0.82, 0.85, 0.9)
	var tool: Node3D = Node3D.new()
	tool.position = Vector3(0.0, 0.35, 0.0)
	tool.rotation_degrees = Vector3(0.0, 45.0, -40.0)
	model.add_child(tool)
	if index in [2, 3, 4]:
		_add(tool, _cone(0.045, 0.045, 1.1, 7), WOOD, Vector3.ZERO)
	match index:
		0:
			_add(tool, _box(Vector3(0.13, 0.85, 0.04)), steel, Vector3(0.0, 0.18, 0.0))
			_add(tool, _box(Vector3(0.38, 0.07, 0.08)), Color(0.8, 0.6, 0.25), Vector3(0.0, -0.26, 0.0))
			_add(tool, _box(Vector3(0.07, 0.24, 0.07)), WOOD, Vector3(0.0, -0.4, 0.0))
		1:
			_add(model, _cone(0.48, 0.48, 0.07, 24), TEAM, Vector3(0.0, 0.3, 0.0), Vector3(55.0, 45.0, 0.0))
			_add(model, _ball(0.16), Color(0.8, 0.6, 0.25), Vector3(0.04, 0.36, 0.04))
		2:
			_add(tool, _box(Vector3(0.4, 0.3, 0.09)), steel, Vector3(0.18, 0.38, 0.0))
		3:
			_add(tool, _box(Vector3(0.85, 0.1, 0.09)), steel.darkened(0.15), Vector3(0.0, 0.45, 0.0))
		4:
			_add(tool, _box(Vector3(0.45, 0.26, 0.24)), STONE, Vector3(0.0, 0.42, 0.0))
		5:
			_wheel(tool, Vector3.ZERO, 0.52, 0.0)
		6:
			_add(model, _cone(0.24, 0.0, 0.85, 9), Color(1.0, 0.45, 0.1), Vector3(0.0, 0.4, 0.0))
			_add(model, _ball(0.25), Color(1.0, 0.55, 0.12), Vector3(0.0, 0.08, 0.0))
			_add(model, _cone(0.13, 0.0, 0.5, 9), Color(1.0, 0.9, 0.35), Vector3(0.12, 0.22, 0.12))
		7:
			_add(tool, _cone(0.025, 0.025, 1.0, 6), WOOD, Vector3.ZERO)
			_add(tool, _cone(0.08, 0.0, 0.22, 6), steel, Vector3(0.0, 0.58, 0.0))
			_add(tool, _box(Vector3(0.2, 0.24, 0.02)), Color(0.85, 0.3, 0.2), Vector3(0.0, -0.42, 0.0))


# --- units ------------------------------------------------------------------

## All frames of a unit are laid out in the plane of the camera and rendered in
## a single picture.
func _render_unit(kind: StringName) -> void:
	var cell: int = UnitSprites.cell_size(kind)
	var size: Vector2i = Vector2i(UnitSprites.column_count(kind), UnitSprites.DIRECTIONS) * cell
	var right: Vector3 = _camera.global_basis.x
	var up: Vector3 = _camera.global_basis.y
	var models: Array[Node3D] = []
	for direction: int in UnitSprites.DIRECTIONS:
		for animation: StringName in UnitSprites.animations(kind):
			var info: Vector2i = UnitSprites.animations(kind)[animation]
			for frame: int in info.y:
				var center: Vector2 = Vector2((info.x + frame + 0.5) * cell, (direction + UnitSprites.GROUND_LINE) * cell) - Vector2(size) * 0.5
				var model: Node3D = Node3D.new()
				model.position = (right * center.x - up * center.y) / PIXELS_PER_UNIT
				var pivot: Node3D = Node3D.new()
				# Direction 0 looks along +x on the map, then turns towards +y.
				pivot.rotation_degrees.y = 90.0 - direction * 45.0
				model.add_child(pivot)
				_rng.seed = hash(kind)
				_unit_model(pivot, kind, animation, float(frame) / info.y)
				models.append(model)
	_save(await _capture(models, size), "units/%s.png" % kind)


## Looks of people on foot. Later entries of a line wear better armour.
const PEOPLE: Dictionary = {
	&"villager": {"torso": TEAM, "skirt": Color(0.62, 0.45, 0.27), "weapon": "club"},
	&"clubman": {"torso": Color(0.5, 0.36, 0.22), "skirt": TEAM, "weapon": "club"},
	&"axeman": {"torso": Color(0.55, 0.4, 0.25), "skirt": TEAM, "weapon": "axe", "helmet": Color(0.5, 0.35, 0.2)},
	&"short_swordsman": {"torso": TEAM, "skirt": Color(0.5, 0.34, 0.2), "weapon": "sword", "helmet": Color(0.75, 0.55, 0.25), "shield": 0.15},
	&"broad_swordsman": {"torso": TEAM, "skirt": Color(0.72, 0.53, 0.25), "weapon": "sword", "helmet": Color(0.78, 0.58, 0.27), "shield": 0.18},
	&"long_swordsman": {"torso": TEAM, "skirt": Color(0.6, 0.62, 0.66), "weapon": "sword", "helmet": Color(0.66, 0.68, 0.72), "shield": 0.2},
	&"legion": {"torso": Color(0.68, 0.7, 0.74), "skirt": TEAM, "weapon": "sword", "helmet": Color(0.75, 0.77, 0.8), "shield": 0.24, "crest": true},
	&"hoplite": {"torso": Color(0.76, 0.56, 0.26), "skirt": TEAM, "weapon": "spear", "helmet": Color(0.8, 0.6, 0.28), "shield": 0.22, "crest": true},
	&"phalanx": {"torso": Color(0.7, 0.66, 0.6), "skirt": TEAM, "weapon": "pike", "helmet": Color(0.8, 0.6, 0.28), "shield": 0.24, "crest": true},
	&"centurion": {"torso": Color(0.78, 0.8, 0.84), "skirt": TEAM, "weapon": "pike", "helmet": Color(0.92, 0.76, 0.3), "shield": 0.27, "crest": true},
	&"bowman": {"torso": Color(0.45, 0.42, 0.24), "skirt": TEAM, "weapon": "bow"},
	&"improved_bowman": {"torso": TEAM, "skirt": Color(0.45, 0.42, 0.24), "weapon": "bow", "helmet": Color(0.45, 0.32, 0.2)},
	&"composite_bowman": {"torso": TEAM, "skirt": Color(0.75, 0.55, 0.25), "weapon": "bow", "helmet": Color(0.76, 0.56, 0.26)},
	&"priest": {"torso": Color(0.92, 0.89, 0.8), "skirt": Color(0.92, 0.89, 0.8), "weapon": "staff", "robe": true},
}
const RIDERS: Dictionary = {
	&"scout": {"torso": TEAM, "weapon": "club", "horse": Color(0.55, 0.36, 0.2)},
	&"cavalry": {"torso": TEAM, "weapon": "sword", "helmet": Color(0.76, 0.56, 0.26), "shield": 0.15, "horse": Color(0.36, 0.22, 0.13)},
	&"heavy_cavalry": {"torso": TEAM, "weapon": "sword", "helmet": Color(0.68, 0.7, 0.74), "shield": 0.18, "horse": Color(0.24, 0.17, 0.12), "blanket": true},
	&"cataphract": {"torso": Color(0.72, 0.74, 0.78), "weapon": "spear", "helmet": Color(0.78, 0.8, 0.84), "shield": 0.18, "horse": Color(0.6, 0.6, 0.62), "blanket": true, "crest": true},
	&"horse_archer": {"torso": TEAM, "weapon": "bow", "horse": Color(0.62, 0.45, 0.28)},
	&"heavy_horse_archer": {"torso": TEAM, "weapon": "bow", "helmet": Color(0.7, 0.72, 0.76), "horse": Color(0.75, 0.7, 0.62), "blanket": true},
	&"chariot": {"torso": TEAM, "weapon": "spear", "helmet": Color(0.76, 0.56, 0.26), "horse": Color(0.45, 0.28, 0.16)},
	&"chariot_archer": {"torso": TEAM, "weapon": "bow", "horse": Color(0.3, 0.2, 0.13)},
	&"war_elephant": {"torso": TEAM, "weapon": "spear", "helmet": Color(0.76, 0.56, 0.26)},
	&"elephant_archer": {"torso": TEAM, "weapon": "bow", "helmet": Color(0.76, 0.56, 0.26)},
}


func _unit_model(pivot: Node3D, kind: StringName, animation: StringName, phase: float) -> void:
	var body: Node3D = Node3D.new()
	pivot.add_child(body)
	var layer: int = GameData.UNITS[kind].get("layer", GameData.Layer.LAND)
	if animation == &"dead":
		if layer == GameData.Layer.WATER:
			body.rotation_degrees.z = 25.0
			body.position.y = -0.2
		else:
			body.rotation_degrees.z = 84.0
			body.position = Vector3(0.25, 0.1, 0.0)
	var gait: float = sin(phase * TAU) if animation == &"walk" else 0.0
	if PEOPLE.has(kind):
		_person(body, PEOPLE[kind], animation, phase, false)
	elif kind in [&"chariot", &"chariot_archer"]:
		_chariot(body, RIDERS[kind], animation, phase, gait)
	elif kind in [&"war_elephant", &"elephant_archer"]:
		_elephant(body, gait, animation == &"attack", phase)
		_block(body, Vector3(0.62, 0.05, 0.75), Vector3(0.0, 1.22, -0.1), TEAM)
		_block(body, Vector3(0.5, 0.2, 0.55), Vector3(0.0, 1.27, -0.12), WOOD)
		_seat(body, Vector3(0.0, 1.08, -0.1), RIDERS[kind], animation, phase)
	elif RIDERS.has(kind):
		_horse(body, RIDERS[kind]["horse"], gait)
		if RIDERS[kind].has("blanket"):
			_add(body, _ball(0.2), TEAM, Vector3(0.0, 0.52, -0.05), Vector3.ZERO, Vector3(0.95, 0.95, 1.6))
		_seat(body, Vector3(0.0, 0.42 + absf(gait) * 0.03, -0.03), RIDERS[kind], animation, phase)
	elif kind == GameData.ARTIFACT:
		_block(body, Vector3(0.5, 0.06, 0.6), Vector3(0.0, 0.18, 0.0), WOOD)
		for side: float in [-1.0, 1.0]:
			for z: float in [-0.2, 0.2]:
				_wheel(body, Vector3(side * 0.28, 0.13, z), 0.13, phase if animation == &"walk" else 0.0)
		_add(body, _cone(0.16, 0.22, 0.45, 10), Color(0.93, 0.74, 0.25), Vector3(0.0, 0.46, 0.0))
		_add(body, _ball(0.13), Color(0.93, 0.74, 0.25), Vector3(0.0, 0.76, 0.02))
		_add(body, _box(Vector3(0.36, 0.05, 0.05)), Color(0.2, 0.55, 0.75), Vector3(0.0, 0.62, 0.12))
	elif kind == &"elephant":
		_elephant(body, gait, animation == &"attack", phase)
	elif kind == &"gazelle":
		_gazelle(body, gait)
	elif kind == &"lion":
		_lion(body, gait, animation == &"attack", phase)
	elif kind == &"alligator":
		_alligator(body, gait)
	elif kind in [&"stone_thrower", &"catapult", &"heavy_catapult"]:
		var size: float = {&"stone_thrower": 0.85, &"catapult": 1.0, &"heavy_catapult": 1.2}[kind]
		var swing: float = 20.0
		if animation == &"attack":
			swing = lerpf(20.0, 100.0, minf(1.0, phase * 3.0)) if phase < 0.5 else lerpf(100.0, 20.0, (phase - 0.5) * 2.0)
		_catapult(body, size, swing, [WOOD, WOOD.darkened(0.15), Color(0.4, 0.36, 0.34)][[&"stone_thrower", &"catapult", &"heavy_catapult"].find(kind)])
	elif kind in [&"ballista", &"helepolis"]:
		_ballista(body, kind == &"helepolis", animation == &"attack" and phase < 0.5)
	else:
		_ship(body, kind, phase if animation == &"walk" else 0.0)


func _limb(parent: Node3D, at: Vector3, length: float, thickness: float, color: Color, swing: float) -> Node3D:
	var joint: Node3D = Node3D.new()
	joint.position = at
	joint.rotation_degrees.x = -swing
	parent.add_child(joint)
	_add(joint, _cone(thickness, thickness * 1.15, length, 7), color, Vector3(0.0, -length * 0.5, 0.0))
	return joint


func _seat(body: Node3D, at: Vector3, look: Dictionary, animation: StringName, phase: float) -> void:
	var seat: Node3D = Node3D.new()
	seat.position = at
	body.add_child(seat)
	_person(seat, look, &"attack" if animation == &"attack" else &"idle", phase, true)


## The model faces +z; positive swing moves a limb forwards.
func _person(pivot: Node3D, look: Dictionary, animation: StringName, phase: float, is_riding: bool) -> void:
	var weapon: String = look["weapon"]
	var wave: float = sin(phase * TAU)
	var leg: float = 34.0 * wave if animation == &"walk" else 0.0
	var left_arm: float = -30.0 * wave if animation == &"walk" else 6.0
	var right_arm: float = 30.0 * wave if animation == &"walk" else 6.0
	var lean: float = 4.0 if animation == &"walk" else 0.0
	# Tools rise slowly and strike fast.
	var strike: float = phase / 0.65 if phase < 0.65 else 1.0 - (phase - 0.65) / 0.35
	match animation:
		&"chop", &"mine", &"build", &"farm":
			right_arm = lerpf(38.0, 150.0, strike)
			left_arm = right_arm - 14.0
			lean = lerpf(24.0, -4.0, strike)
		&"forage":
			right_arm = 62.0 + 24.0 * wave
			left_arm = 62.0 - 24.0 * wave
			lean = 38.0
		&"hunt":
			right_arm = lerpf(60.0, 185.0, strike)
			left_arm = 50.0
		&"attack":
			right_arm = lerpf(35.0, 140.0, strike)
			lean = lerpf(12.0, -4.0, strike)
			if weapon in ["spear", "pike"]:
				right_arm = lerpf(70.0, 35.0, strike)
			elif weapon == "bow":
				left_arm = 88.0
				right_arm = lerpf(88.0, 78.0, strike)
				lean = 0.0
			elif weapon == "staff":
				right_arm = 150.0
				left_arm = 150.0
				lean = -4.0 + 8.0 * wave
	if weapon in ["spear", "pike"] and animation in [&"idle", &"walk"]:
		right_arm = 30.0
	if look.has("shield") and animation != &"forage":
		left_arm = 48.0
	if look.has("robe"):
		_add(pivot, _cone(0.17, 0.11, 0.34, 10), look["skirt"], Vector3(0.0, 0.17, 0.0), Vector3(leg * 0.15, 0.0, 0.0))
	elif is_riding:
		for side: float in [-1.0, 1.0]:
			_add(pivot, _cone(0.045, 0.04, 0.3, 6), SKIN, Vector3(side * 0.17, 0.18, 0.03), Vector3(-15.0, 0.0, side * 12.0))
	else:
		_limb(pivot, Vector3(-0.065, 0.32, 0.0), 0.32, 0.042, SKIN, leg)
		_limb(pivot, Vector3(0.065, 0.32, 0.0), 0.32, 0.042, SKIN, -leg)
	var torso: Node3D = Node3D.new()
	torso.position = Vector3(0.0, 0.3, 0.0)
	torso.rotation_degrees.x = lean
	pivot.add_child(torso)
	_add(torso, _cone(0.145, 0.115, 0.17, 10), look.get("skirt", look["torso"]), Vector3(0.0, 0.0, 0.0))
	_add(torso, _cone(0.115, 0.13, 0.27, 10), look["torso"], Vector3(0.0, 0.18, 0.0))
	if look.has("robe"):
		_add(torso, _cone(0.135, 0.135, 0.06, 10), TEAM, Vector3(0.0, 0.08, 0.0))
	_add(torso, _ball(0.09), SKIN, Vector3(0.0, 0.42, 0.01))
	if look.has("helmet"):
		_add(torso, _ball(0.103), look["helmet"], Vector3(0.0, 0.45, -0.012))
	elif not look.has("robe"):
		_add(torso, _ball(0.096), Color(0.16, 0.09, 0.05), Vector3(0.0, 0.45, -0.025))
	if look.has("crest"):
		_add(torso, _box(Vector3(0.03, 0.09, 0.22)), Color(0.75, 0.15, 0.12), Vector3(0.0, 0.57, -0.02))
	var left_hand: Node3D = _limb(torso, Vector3(0.155, 0.29, 0.0), 0.28, 0.034, SKIN, left_arm)
	var hand: Node3D = _limb(torso, Vector3(-0.155, 0.29, 0.0), 0.28, 0.034, SKIN, right_arm)
	if look.has("shield"):
		_add(left_hand, _cone(look["shield"], look["shield"], 0.03, 14), TEAM, Vector3(0.05, -0.2, 0.05), Vector3(0.0, 0.0, 90.0))
		_add(left_hand, _ball(look["shield"] * 0.35, 8), Color(0.8, 0.62, 0.3), Vector3(0.07, -0.2, 0.05))
	var tool: String = {&"chop": "axe", &"mine": "pick", &"build": "hammer", &"farm": "hoe", &"hunt": "spear"}.get(animation, weapon)
	if animation == &"forage" or (tool == "club" and look == PEOPLE[&"villager"] and animation in [&"idle", &"walk"]):
		return
	_hold(hand, left_hand, tool)


func _hold(hand: Node3D, left_hand: Node3D, tool: String) -> void:
	match tool:
		"club":
			_add(hand, _cone(0.05, 0.02, 0.36, 7), WOOD, Vector3(0.0, -0.28, 0.16), Vector3(-90.0, 0.0, 0.0))
		"sword":
			_add(hand, _box(Vector3(0.02, 0.05, 0.4)), Color(0.86, 0.88, 0.92), Vector3(0.0, -0.28, 0.23))
			_add(hand, _box(Vector3(0.1, 0.04, 0.03)), Color(0.7, 0.5, 0.2), Vector3(0.0, -0.28, 0.04))
		"spear", "pike":
			var length: float = 0.95 if tool == "spear" else 1.3
			_add(hand, _cone(0.016, 0.016, length, 5), WOOD, Vector3(0.0, -0.26, 0.15), Vector3(60.0, 0.0, 0.0))
			_add(hand, _cone(0.035, 0.0, 0.13, 5), Color(0.85, 0.87, 0.9), Vector3(0.0, -0.26 + length * 0.27, 0.15 + length * 0.46), Vector3(60.0, 0.0, 0.0))
		"staff":
			_add(hand, _cone(0.018, 0.018, 0.75, 5), WOOD, Vector3(0.0, -0.24, 0.05), Vector3(8.0, 0.0, 0.0))
			_add(hand, _ball(0.055, 8), Color(0.92, 0.74, 0.25), Vector3(0.0, 0.16, 0.1))
		"bow":
			for index: int in 7:
				var angle: float = deg_to_rad(-66.0 + index * 22.0)
				_add(left_hand, _cone(0.015, 0.015, 0.11, 5), WOOD, Vector3(0.0, -0.18 - cos(angle) * 0.14, sin(angle) * 0.27), Vector3(rad_to_deg(angle) + 90.0, 0.0, 0.0))
		_:
			_add(hand, _cone(0.018, 0.018, 0.4, 5), WOOD, Vector3(0.05, -0.28, 0.14), Vector3(90.0, 0.0, 0.0))
			match tool:
				"axe":
					_add(hand, _box(Vector3(0.04, 0.17, 0.1)), STONE, Vector3(0.05, -0.33, 0.33))
				"pick":
					_add(hand, _box(Vector3(0.035, 0.34, 0.045)), STONE.darkened(0.2), Vector3(0.05, -0.28, 0.34))
				"hammer":
					_add(hand, _box(Vector3(0.1, 0.15, 0.09)), WOOD.lightened(0.15), Vector3(0.05, -0.3, 0.33))
				"hoe":
					_add(hand, _box(Vector3(0.12, 0.14, 0.03)), STONE.darkened(0.1), Vector3(0.05, -0.35, 0.34))


func _horse(body: Node3D, color: Color, gait: float) -> void:
	_add(body, _ball(0.18), color, Vector3(0.0, 0.5, -0.04), Vector3.ZERO, Vector3(0.95, 0.95, 1.95))
	for side: float in [-1.0, 1.0]:
		_limb(body, Vector3(side * 0.09, 0.42, 0.2), 0.42, 0.034, color.darkened(0.1), 32.0 * gait * side)
		_limb(body, Vector3(side * 0.09, 0.42, -0.28), 0.42, 0.036, color.darkened(0.1), -32.0 * gait * side)
	_add(body, _cone(0.11, 0.07, 0.36, 8), color, Vector3(0.0, 0.7, 0.33), Vector3(38.0, 0.0, 0.0))
	_add(body, _ball(0.08), color, Vector3(0.0, 0.84, 0.5), Vector3(35.0, 0.0, 0.0), Vector3(0.8, 0.85, 1.7))
	_add(body, _box(Vector3(0.03, 0.3, 0.08)), Color(0.12, 0.08, 0.05), Vector3(0.0, 0.76, 0.25), Vector3(38.0, 0.0, 0.0))
	_add(body, _cone(0.035, 0.015, 0.34, 6), Color(0.12, 0.08, 0.05), Vector3(0.0, 0.42, -0.42), Vector3(-18.0, 0.0, 0.0))


func _chariot(body: Node3D, look: Dictionary, animation: StringName, phase: float, gait: float) -> void:
	var horse: Node3D = Node3D.new()
	horse.position = Vector3(0.0, 0.0, 0.42)
	body.add_child(horse)
	_horse(horse, look["horse"], gait)
	_add(body, _box(Vector3(0.05, 0.04, 0.8)), WOOD, Vector3(0.0, 0.34, 0.0))
	_block(body, Vector3(0.5, 0.05, 0.42), Vector3(0.0, 0.26, -0.45), WOOD)
	_block(body, Vector3(0.5, 0.28, 0.05), Vector3(0.0, 0.3, -0.24), TEAM)
	for side: float in [-1.0, 1.0]:
		_block(body, Vector3(0.04, 0.22, 0.4), Vector3(side * 0.24, 0.3, -0.45), TEAM)
		_wheel(body, Vector3(side * 0.31, 0.24, -0.45), 0.24, phase if animation == &"walk" else 0.0)
	_seat(body, Vector3(0.0, 0.3, -0.42), look, animation, phase)


func _wheel(parent: Node3D, at: Vector3, radius: float, turn: float) -> void:
	var wheel: Node3D = Node3D.new()
	wheel.position = at
	wheel.rotation_degrees.x = turn * 90.0
	parent.add_child(wheel)
	var rim: TorusMesh = TorusMesh.new()
	rim.inner_radius = radius * 0.78
	rim.outer_radius = radius
	rim.rings = 16
	rim.ring_segments = 6
	_add(wheel, rim, WOOD.darkened(0.2), Vector3.ZERO, Vector3(0.0, 0.0, 90.0))
	for index: int in 2:
		_add(wheel, _box(Vector3(0.03, radius * 1.8, 0.035)), WOOD, Vector3.ZERO, Vector3(index * 90.0, 0.0, 0.0))


func _elephant(body: Node3D, gait: float, is_attacking: bool, phase: float) -> void:
	var gray: Color = Color(0.46, 0.44, 0.43)
	_add(body, _ball(0.42), gray, Vector3(0.0, 0.82, -0.1), Vector3.ZERO, Vector3(0.92, 0.95, 1.4))
	for side: float in [-1.0, 1.0]:
		_limb(body, Vector3(side * 0.22, 0.65, 0.25), 0.65, 0.11, gray.darkened(0.08), 18.0 * gait * side)
		_limb(body, Vector3(side * 0.22, 0.65, -0.45), 0.65, 0.11, gray.darkened(0.08), -18.0 * gait * side)
		_add(body, _ball(0.24), gray.lightened(0.06), Vector3(side * 0.27, 1.02, 0.44), Vector3(0.0, side * 25.0, 0.0), Vector3(0.75, 1.0, 0.2))
		_add(body, _cone(0.035, 0.008, 0.36, 6), Color(0.95, 0.92, 0.82), Vector3(side * 0.12, 0.72, 0.82), Vector3(65.0, 0.0, 0.0))
	_add(body, _ball(0.25), gray, Vector3(0.0, 1.02, 0.6))
	var lift: float = 50.0 * sin(phase * PI) if is_attacking else 0.0
	var trunk: Node3D = _limb(body, Vector3(0.0, 0.95, 0.8), 0.36, 0.075, gray, 14.0 + lift)
	_add(trunk, _cone(0.045, 0.065, 0.32, 7), gray, Vector3(0.0, -0.5, 0.03), Vector3(-12.0, 0.0, 0.0))


func _gazelle(body: Node3D, gait: float) -> void:
	var tan: Color = Color(0.72, 0.5, 0.28)
	_add(body, _ball(0.12), tan, Vector3(0.0, 0.4, -0.02), Vector3.ZERO, Vector3(0.9, 0.95, 1.9))
	_add(body, _ball(0.1), Color(0.93, 0.88, 0.78), Vector3(0.0, 0.35, -0.02), Vector3.ZERO, Vector3(0.9, 0.8, 1.9))
	for side: float in [-1.0, 1.0]:
		_limb(body, Vector3(side * 0.06, 0.34, 0.14), 0.34, 0.018, tan, 38.0 * gait * side)
		_limb(body, Vector3(side * 0.06, 0.34, -0.18), 0.34, 0.02, tan, -38.0 * gait * side)
		_add(body, _cone(0.014, 0.004, 0.22, 5), Color(0.2, 0.15, 0.1), Vector3(side * 0.035, 0.8, 0.22), Vector3(-22.0, 0.0, side * -10.0))
	_add(body, _cone(0.05, 0.035, 0.26, 7), tan, Vector3(0.0, 0.55, 0.2), Vector3(24.0, 0.0, 0.0))
	_add(body, _ball(0.055), tan, Vector3(0.0, 0.68, 0.29), Vector3(25.0, 0.0, 0.0), Vector3(0.8, 0.8, 1.6))


func _lion(body: Node3D, gait: float, is_attacking: bool, phase: float) -> void:
	var sand: Color = Color(0.78, 0.58, 0.3)
	var leap: float = sin(phase * PI) * 0.12 if is_attacking else 0.0
	_add(body, _ball(0.15), sand, Vector3(0.0, 0.38 + leap, -0.06), Vector3(-leap * 120.0, 0.0, 0.0), Vector3(0.9, 0.95, 2.0))
	for side: float in [-1.0, 1.0]:
		_limb(body, Vector3(side * 0.08, 0.32 + leap, 0.16), 0.32, 0.036, sand, 30.0 * gait * side + leap * 400.0)
		_limb(body, Vector3(side * 0.08, 0.32, -0.26), 0.32, 0.038, sand, -30.0 * gait * side)
	_add(body, _ball(0.18), Color(0.45, 0.26, 0.12), Vector3(0.0, 0.5 + leap, 0.24))
	_add(body, _ball(0.11), sand, Vector3(0.0, 0.52 + leap, 0.34), Vector3.ZERO, Vector3(0.9, 0.9, 1.3))
	_add(body, _cone(0.018, 0.014, 0.4, 5), sand, Vector3(0.0, 0.42, -0.5), Vector3(-55.0, 0.0, 0.0))


func _alligator(body: Node3D, gait: float) -> void:
	var green: Color = Color(0.3, 0.38, 0.2)
	_add(body, _ball(0.16), green, Vector3(0.0, 0.13, 0.0), Vector3.ZERO, Vector3(1.0, 0.62, 2.3))
	_add(body, _box(Vector3(0.15, 0.08, 0.42)), green, Vector3(0.0, 0.14, 0.48))
	_add(body, _cone(0.1, 0.01, 0.6, 7), green, Vector3(0.05 * gait, 0.1, -0.58), Vector3(-90.0, 12.0 * gait, 0.0))
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.2, 0.2]:
			_add(body, _box(Vector3(0.14, 0.05, 0.07)), green.darkened(0.1), Vector3(side * 0.19, 0.05, z + 0.04 * gait * side))
	for index: int in 5:
		_add(body, _cone(0.03, 0.0, 0.06, 4), green.darkened(0.2), Vector3(0.0, 0.24, -0.25 + index * 0.12))


func _catapult(body: Node3D, size: float, swing: float, color: Color) -> void:
	for side: float in [-1.0, 1.0]:
		_add(body, _box(Vector3(0.08, 0.1, 1.1) * size), color, Vector3(side * 0.25, 0.26, 0.0) * size)
		_add(body, _box(Vector3(0.07, 0.6, 0.07) * size), color, Vector3(side * 0.25, 0.55, 0.12) * size)
		_add(body, _box(Vector3(0.06, 0.06, 0.5) * size), color, Vector3(side * 0.25, 0.48, -0.1) * size, Vector3(-48.0, 0.0, 0.0))
		for z: float in [-0.4, 0.4]:
			_wheel(body, Vector3(side * 0.33, 0.17, z) * size, 0.17 * size, 0.0)
	_add(body, _box(Vector3(0.56, 0.08, 0.08) * size), color.lightened(0.1), Vector3(0.0, 0.84, 0.12) * size)
	_add(body, _box(Vector3(0.5, 0.06, 0.3) * size), TEAM, Vector3(0.0, 0.3, -0.35) * size)
	var arm: Node3D = Node3D.new()
	arm.position = Vector3(0.0, 0.32, 0.12) * size
	arm.rotation_degrees.x = swing - 90.0
	body.add_child(arm)
	_add(arm, _cone(0.035, 0.045, 0.85, 6), color.lightened(0.12), Vector3(0.0, 0.42, 0.0) * size, Vector3.ZERO, Vector3.ONE * size)
	_add(arm, _ball(0.1), STONE, Vector3(0.0, 0.88, 0.0) * size, Vector3.ZERO, Vector3.ONE * size)


func _ballista(body: Node3D, is_large: bool, is_released: bool) -> void:
	var color: Color = WOOD if not is_large else Color(0.42, 0.36, 0.32)
	_add(body, _box(Vector3(0.1, 0.1, 1.0)), color, Vector3(0.0, 0.5, 0.0))
	_add(body, _box(Vector3(0.3, 0.12, 0.3)), TEAM, Vector3(0.0, 0.4, -0.1))
	for side: float in [-1.0, 1.0]:
		_wheel(body, Vector3(side * 0.26, 0.24, 0.0), 0.24, 0.0)
		_add(body, _cone(0.05, 0.05, 0.28, 7), color.lightened(0.15), Vector3(side * 0.13, 0.58, 0.36))
		_add(body, _box(Vector3(0.42, 0.045, 0.045)), color.lightened(0.1), Vector3(side * 0.33, 0.6, 0.28 if is_released else 0.2), Vector3(0.0, side * (4.0 if is_released else 28.0), 0.0))
		if is_large:
			_add(body, _box(Vector3(0.05, 0.42, 0.05)), color, Vector3(side * 0.2, 0.75, 0.2))
	if is_large:
		_add(body, _box(Vector3(0.5, 0.05, 0.5)), HIDE, Vector3(0.0, 0.98, 0.15))
	if not is_released:
		_add(body, _cone(0.018, 0.018, 0.7, 5), Color(0.85, 0.8, 0.7), Vector3(0.0, 0.58, 0.2), Vector3(90.0, 0.0, 0.0))


func _ship(body: Node3D, kind: StringName, phase: float) -> void:
	var length: float = {&"fishing_boat": 1.0, &"fishing_ship": 1.25, &"light_transport": 1.5, &"heavy_transport": 1.8, &"trade_boat": 1.5, &"merchant_ship": 1.8, &"scout_ship": 1.5, &"war_galley": 1.75}.get(kind, 2.0)
	var width: float = 0.5 if kind not in [&"light_transport", &"heavy_transport"] else 0.75
	var is_war_ship: bool = GameData.UNITS[kind].get("attack", 0) > 0
	body.rotation_degrees.z = 3.0 * sin(phase * TAU)
	var hull: Color = Color(0.48, 0.32, 0.18)
	for index: int in 11:
		# Slices from stern to bow, narrow and raised at both ends.
		var along: float = -1.0 + index * 0.2
		var girth: float = sqrt(maxf(0.04, 1.0 - along * along * 0.96))
		var lift: float = pow(absf(along), 4.0) * 0.3
		_add(body, _box(Vector3(width * girth, 0.26, length * 0.107)), _tint(hull, 0.03), Vector3(0.0, 0.12 + lift, along * length * 0.5))
		if index in range(1, 10):
			_add(body, _box(Vector3(width * girth * 0.82, 0.02, length * 0.107)), hull.lightened(0.25), Vector3(0.0, 0.26 + lift, along * length * 0.5))
	_add(body, _cone(0.05, 0.02, 0.4, 6), hull.darkened(0.1), Vector3(0.0, 0.62, length * 0.5), Vector3(20.0, 0.0, 0.0))
	if kind != &"fishing_boat":
		_add(body, _cone(0.03, 0.025, 1.2, 6), WOOD, Vector3(0.0, 0.85, 0.05))
		_add(body, _box(Vector3(0.9, 0.62, 0.04)), TEAM if is_war_ship else Color(0.88, 0.82, 0.68), Vector3(0.0, 1.05, 0.1))
		_add(body, _cone(0.02, 0.02, 1.0, 5), WOOD, Vector3(0.0, 1.38, 0.08), Vector3(0.0, 0.0, 90.0))
		if not is_war_ship:
			_add(body, _box(Vector3(0.9, 0.12, 0.05)), TEAM, Vector3(0.0, 1.05, 0.1))
	else:
		_seat(body, Vector3(0.0, 0.08, -0.1), PEOPLE[&"villager"], &"idle", 0.0)
	if is_war_ship:
		var oars: int = {&"scout_ship": 4, &"war_galley": 5}.get(kind, 7)
		for side: float in [-1.0, 1.0]:
			for index: int in oars:
				_add(body, _cone(0.012, 0.02, 0.45, 5), WOOD.lightened(0.1), Vector3(side * 0.38, 0.12, lerpf(-0.6, 0.6, index / (oars - 1.0)) * length * 0.55), Vector3(14.0 * cos(phase * TAU), 0.0, side * 65.0))
		if kind in [&"trireme", &"catapult_trireme", &"juggernaut"]:
			_add(body, _cone(0.09, 0.02, 0.4, 7), Color(0.76, 0.56, 0.26), Vector3(0.0, 0.1, length * 0.56), Vector3(90.0, 0.0, 0.0))
		if kind in [&"catapult_trireme", &"juggernaut"]:
			var engine: Node3D = Node3D.new()
			engine.position = Vector3(0.0, 0.18, -0.5)
			body.add_child(engine)
			_catapult(engine, 0.5 if kind == &"catapult_trireme" else 0.68, 35.0, WOOD)
	elif kind in [&"trade_boat", &"merchant_ship"]:
		for index: int in 4 if kind == &"trade_boat" else 6:
			var spot: Vector3 = Vector3(0.12 if index % 2 == 0 else -0.12, 0.34, -0.5 + (index / 2) * 0.24)
			if index % 3 == 0:
				_add(body, _box(Vector3(0.18, 0.18, 0.18)), _tint(WOOD.lightened(0.15)), spot)
			else:
				_jar(body, spot - Vector3(0.0, 0.1, 0.0), 0.09)
	elif kind == &"fishing_ship":
		_add(body, _ball(0.16, 8), Color(0.75, 0.7, 0.55), Vector3(0.0, 0.3, -0.38), Vector3.ZERO, Vector3(1.2, 0.6, 1.0))
