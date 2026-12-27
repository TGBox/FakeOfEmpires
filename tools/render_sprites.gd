extends SceneTree

## Pre-renders all placeholder sprites from simple 3D primitives, using the
## same 2:1 projection as the in-game isometric view (1 tile = 64x32 px).
## Every image is centred on the ground point the sprite stands on.
##
## Needs a real renderer, so do not pass --headless:
##   godot --path . --rendering-method gl_compatibility --script res://tools/render_sprites.gd

const PIXELS_PER_UNIT: float = 45.2548
const SUPERSAMPLE: int = 4
const OUT: String = "res://assets/sprites/"
const TEAM: Color = Color(0.16, 0.3, 0.78)
const SKIN: Color = Color(0.72, 0.48, 0.32)
const WOOD: Color = Color(0.42, 0.28, 0.16)
const THATCH: Color = Color(0.72, 0.57, 0.3)
const HIDE: Color = Color(0.66, 0.5, 0.35)
const MUD: Color = Color(0.7, 0.55, 0.38)
const STONE: Color = Color(0.58, 0.57, 0.54)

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
	_render_terrain()
	await _render_statics()
	await _render_villager()
	print("Sprites gerendert.")
	quit(0)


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

func _capture(model: Node3D, size: Vector2i) -> Image:
	_viewport.size = size * SUPERSAMPLE
	_camera.size = float(size.y) / PIXELS_PER_UNIT
	_viewport.add_child(model)
	await _settle()
	var body: Image = _viewport.get_texture().get_image()
	# Second pass: squash the model onto the ground to get a cast shadow.
	var shadow_root: Node3D = Node3D.new()
	_viewport.remove_child(model)
	shadow_root.add_child(model)
	shadow_root.transform = Transform3D(Basis(Vector3.RIGHT, Vector3(0.55, 0.002, -0.35), Vector3.BACK), Vector3.ZERO)
	_flatten(model)
	_viewport.add_child(shadow_root)
	await _settle()
	var shadow: Image = _viewport.get_texture().get_image()
	shadow_root.queue_free()
	body.convert(Image.FORMAT_RGBA8)
	shadow.convert(Image.FORMAT_RGBA8)
	body.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	shadow.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	var result: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y: int in size.y:
		for x: int in size.x:
			var front: Color = body.get_pixel(x, y)
			var back: Color = Color(0.05, 0.04, 0.1, shadow.get_pixel(x, y).a * 0.38)
			result.set_pixel(x, y, back.blend(front))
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
		["resources/berries_0", _berries, 0, Vector2i(96, 96)],
		["resources/berries_1", _berries, 1, Vector2i(96, 96)],
		["resources/gold_0", _mine, 0, Vector2i(96, 96)],
		["resources/gold_1", _mine, 1, Vector2i(96, 96)],
		["resources/stone_0", _mine, 2, Vector2i(96, 96)],
		["resources/stone_1", _mine, 3, Vector2i(96, 96)],
	]
	for variant: int in 5:
		jobs.append(["resources/tree_%d" % variant, _tree, variant, Vector2i(128, 192)])
	for job: Array in jobs:
		_rng.seed = hash(job[0])
		var model: Node3D = Node3D.new()
		(job[1] as Callable).call(model, job[2])
		_save(await _capture(model, job[3]), job[0] + ".png")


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


# --- villager ---------------------------------------------------------------

func _render_villager() -> void:
	var cell: int = UnitSprites.CELL
	var sheet: Image = Image.create_empty(UnitSprites.COLUMNS * cell, UnitSprites.DIRECTIONS * cell, false, Image.FORMAT_RGBA8)
	for direction: int in UnitSprites.DIRECTIONS:
		for animation: StringName in UnitSprites.ANIMATIONS:
			var info: Vector2i = UnitSprites.ANIMATIONS[animation]
			for frame: int in info.y:
				var model: Node3D = Node3D.new()
				var pivot: Node3D = Node3D.new()
				# Direction 0 looks along +x on the map, then turns towards +y.
				pivot.rotation_degrees.y = 90.0 - direction * 45.0
				model.add_child(pivot)
				_villager(pivot, animation, float(frame) / info.y)
				var image: Image = await _capture(model, Vector2i(cell, cell))
				sheet.blit_rect(image, Rect2i(0, 0, cell, cell), Vector2i((info.x + frame) * cell, direction * cell))
	_save(sheet, "units/villager.png")


func _limb(parent: Node3D, at: Vector3, length: float, thickness: float, color: Color, swing: float) -> Node3D:
	var joint: Node3D = Node3D.new()
	joint.position = at
	joint.rotation_degrees.x = -swing
	parent.add_child(joint)
	_add(joint, _cone(thickness, thickness * 1.15, length, 7), color, Vector3(0.0, -length * 0.5, 0.0))
	return joint


## The model faces +z; positive swing moves a limb forwards.
func _villager(pivot: Node3D, animation: StringName, phase: float) -> void:
	var wave: float = sin(phase * TAU)
	var leg: float = 34.0 * wave if animation == &"walk" else 0.0
	var left_arm: float = -30.0 * wave if animation == &"walk" else 6.0
	var right_arm: float = 30.0 * wave if animation == &"walk" else 6.0
	var lean: float = 4.0 if animation == &"walk" else 0.0
	# Tools rise slowly and strike fast.
	var strike: float = phase / 0.65 if phase < 0.65 else 1.0 - (phase - 0.65) / 0.35
	match animation:
		&"chop", &"mine", &"build":
			right_arm = lerpf(38.0, 150.0, strike)
			left_arm = right_arm - 14.0
			lean = lerpf(24.0, -4.0, strike)
		&"forage":
			right_arm = 62.0 + 24.0 * wave
			left_arm = 62.0 - 24.0 * wave
			lean = 38.0
	_limb(pivot, Vector3(-0.065, 0.32, 0.0), 0.32, 0.042, SKIN, leg)
	_limb(pivot, Vector3(0.065, 0.32, 0.0), 0.32, 0.042, SKIN, -leg)
	var torso: Node3D = Node3D.new()
	torso.position = Vector3(0.0, 0.3, 0.0)
	torso.rotation_degrees.x = lean
	pivot.add_child(torso)
	_add(torso, _cone(0.145, 0.115, 0.17, 10), Color(0.62, 0.45, 0.27), Vector3(0.0, 0.0, 0.0))
	_add(torso, _cone(0.115, 0.13, 0.27, 10), TEAM, Vector3(0.0, 0.18, 0.0))
	_add(torso, _ball(0.09), SKIN, Vector3(0.0, 0.42, 0.01))
	_add(torso, _ball(0.096), Color(0.16, 0.09, 0.05), Vector3(0.0, 0.45, -0.025))
	_limb(torso, Vector3(0.155, 0.29, 0.0), 0.28, 0.034, SKIN, left_arm)
	var hand: Node3D = _limb(torso, Vector3(-0.155, 0.29, 0.0), 0.28, 0.034, SKIN, right_arm)
	if animation in [&"chop", &"mine", &"build"]:
		_add(hand, _cone(0.018, 0.018, 0.4, 5), WOOD, Vector3(0.05, -0.28, 0.14), Vector3(90.0, 0.0, 0.0))
		match animation:
			&"chop":
				_add(hand, _box(Vector3(0.04, 0.17, 0.1)), STONE, Vector3(0.05, -0.33, 0.33))
			&"mine":
				_add(hand, _box(Vector3(0.035, 0.34, 0.045)), STONE.darkened(0.2), Vector3(0.05, -0.28, 0.34))
			&"build":
				_add(hand, _box(Vector3(0.1, 0.15, 0.09)), WOOD.lightened(0.15), Vector3(0.05, -0.3, 0.33))
