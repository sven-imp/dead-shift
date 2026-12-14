class_name Level
extends Node3D
## Builds the whole map from code and owns the pathfinding grid.

const WALL_H := 4.5
const REGION := Rect2i(-23, -20, 46, 41)

var game
var astar := AStarGrid2D.new()
var windows: Array = []
var doors: Array = []
var power_lights: Array = []
var env: Environment
var sun: DirectionalLight3D
var waters: Array = []
var _walls := {}
var _mats := {}

# Constructs the entire level out of boxes. Boxes are very underrated.
func build() -> void:
	_setup_astar()
	_environment()
	_ground()
	_walls_and_openings()
	_scenery()
	_water()
	_interactables()
	_physics_props()

# ------------------------------------------------------------------ helpers
func material(tex: String, tint := Color.WHITE, scale := 0.5, rough := 0.9) -> StandardMaterial3D:
	var key := "%s|%s|%f" % [tex, tint.to_html(), scale]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = tint
		if tex != "":
			m.albedo_texture = load("res://textures/%s.png" % tex)
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * scale
			m.normal_enabled = true
			m.normal_texture = load("res://textures/%s_n.png" % tex)
			m.normal_scale = 1.0
			m.roughness_texture = load("res://textures/%s_r.png" % tex)
			if tex == "metal":
				m.metallic = 0.65
			rough = 1.0
		m.roughness = rough
		_mats[key] = m
	return _mats[key]

func box(center: Vector3, size: Vector3, mat: Material, layer := Defs.L_WORLD, parent: Node = null) -> Node3D:
	if parent == null:
		parent = self
	var root: Node3D
	if layer != 0:
		var body := StaticBody3D.new()
		body.collision_layer = layer
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		body.add_child(cs)
		root = body
	else:
		root = Node3D.new()
	if mat != null:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		bm.material = mat
		mi.mesh = bm
		root.add_child(mi)
	parent.add_child(root)
	root.position = center
	return root

func model(name: String, pos: Vector3, yaw := 0.0, parent: Node = null) -> Node3D:
	var n: Node3D = PBR.spawn(name)
	(parent if parent else self).add_child(n)
	n.position = pos
	n.rotation_degrees.y = yaw
	return n

func sign_text(text: String, pos: Vector3, yaw: float, color: Color, size := 64) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.005
	l.modulate = color
	l.outline_size = 10
	add_child(l)
	l.position = pos
	l.rotation_degrees.y = yaw
	return l

func omni(pos: Vector3, color: Color, energy: float, radius: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.omni_attenuation = 1.2
	add_child(l)
	l.position = pos
	return l

# ------------------------------------------------------------------ navigation
func _setup_astar() -> void:
	astar.region = REGION
	astar.cell_size = Vector2.ONE
	astar.offset = Vector2(0.5, 0.5)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()

func set_solid(x0: float, z0: float, x1: float, z1: float, solid := true) -> void:
	for i in range(floori(x0), ceili(x1)):
		for j in range(floori(z0), ceili(z1)):
			if REGION.has_point(Vector2i(i, j)):
				astar.set_point_solid(Vector2i(i, j), solid)

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori(p.x), REGION.position.x, REGION.end.x - 1),
		clampi(floori(p.z), REGION.position.y, REGION.end.y - 1))

func free_cell(c: Vector2i) -> Vector2i:
	if not astar.is_point_solid(c):
		return c
	for r in range(1, 4):
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var n := c + Vector2i(dx, dz)
				if REGION.has_point(n) and not astar.is_point_solid(n):
					return n
	return c

func clear_line(a: Vector3, b: Vector3) -> bool:
	var d := b - a
	d.y = 0
	var steps := int(d.length() / 0.35) + 1
	var side := d.normalized().cross(Vector3.UP) * 0.35
	for i in steps + 1:
		var p := a + d * (float(i) / steps)
		for q in [p + side, p - side]:
			if astar.is_point_solid(cell_of(q)):
				return false
	return true

func path(from: Vector3, to: Vector3) -> PackedVector2Array:
	return astar.get_point_path(free_cell(cell_of(from)), free_cell(cell_of(to)), true)

# ------------------------------------------------------------------ world
func _environment() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("noise_tex", load("res://textures/noise.png"))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.55, 0.76)
	env.ambient_light_energy = 1.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.4
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.20, 0.17, 0.18)
	env.fog_density = 0.006
	env.fog_sky_affect = 0.1
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.ssao_radius = 0.8
	env.ssao_intensity = 1.6
	env.ssil_intensity = 1.0
	env.ssr_max_steps = 48
	env.volumetric_fog_density = 0.018
	env.volumetric_fog_albedo = Color(0.75, 0.72, 0.75)
	env.volumetric_fog_length = 48.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.02
	env.adjustment_saturation = 0.94
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, 38, 0)
	sun.light_color = Color(1.0, 0.70, 0.50)
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 55.0
	sun.light_volumetric_fog_energy = 0.4
	add_child(sun)

## Graphics quality: 0 low, 1 medium, 2 high. Cheapest first: low drops screen effects, shadows
## and renders at 75% scale; medium adds SSAO, shadows and FXAA; high adds the rest.
func apply_quality(q: int) -> void:
	# SSAO / SSIL / SSR / volumetric fog only exist in the Forward+ renderer (the OpenGL fallback has none)
	var fwd := RenderingServer.get_current_rendering_method() == "forward_plus"
	env.ssao_enabled = fwd and q >= 1
	env.ssil_enabled = fwd and q >= 2
	env.ssr_enabled = fwd and q >= 2
	env.volumetric_fog_enabled = fwd and q >= 2
	env.glow_enabled = q >= 1
	sun.shadow_enabled = q >= 1
	sun.directional_shadow_max_distance = 55.0 if q >= 2 else 32.0
	for l in find_children("*", "OmniLight3D", true, false):
		if l.has_meta("caster"):
			l.shadow_enabled = q >= 1
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if q >= 2 else Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q >= 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 0.75 if q == 0 else 1.0
	var levels: Array[RenderingServer.ShadowQuality] = [RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM]
	var soft: RenderingServer.ShadowQuality = levels[clampi(q, 0, 2)]
	RenderingServer.directional_soft_shadow_filter_set_quality(soft)
	RenderingServer.positional_soft_shadow_filter_set_quality(soft)

func _ground() -> void:
	# one big collider, tiled meshes so each tile gets its own lights
	box(Vector3(0, -0.5, 0), Vector3(240, 1, 240), null)
	var paving := ShaderMaterial.new()
	paving.shader = load("res://shaders/wet_ground.gdshader")
	for e in [["albedo_tex", "paving"], ["normal_tex", "paving_n"], ["rough_tex", "paving_r"], ["noise_tex", "noise"]]:
		paving.set_shader_parameter(e[0], load("res://textures/%s.png" % e[1]))
	var dirt := material("concrete", Color(0.35, 0.32, 0.29), 0.2)
	var concrete := material("concrete", Color(0.7, 0.68, 0.64), 0.35)
	var boards := material("wood", Color(0.6, 0.55, 0.5), 0.4)
	for ix in range(-6, 6):
		for iz in range(-6, 6):
			box(Vector3(ix * 8 + 4, -0.06, iz * 8 + 4), Vector3(8, 0.1, 8), dirt, 0)
	for ix in range(0, 6):
		for iz in range(0, 3):
			box(Vector3(-23 + ix * 7.67 + 3.83, -0.04, -20 + iz * 8 + 4), Vector3(7.67, 0.1, 8), paving, 0)
	box(Vector3(0, -0.03, 12.5), Vector3(16, 0.1, 15), concrete, 0)
	box(Vector3(15.5, -0.025, 12.5), Vector3(13, 0.1, 15), boards, 0)

func _wall_line(x0: int, z0: int, x1: int, z1: int) -> void:
	for i in range(x0, x1 + 1):
		for j in range(z0, z1 + 1):
			_walls[Vector2i(i, j)] = true

func _walls_and_openings() -> void:
	_wall_line(-23, -20, 22, -20)
	_wall_line(-23, -20, -23, 20)
	_wall_line(22, -20, 22, 20)
	_wall_line(-23, 4, 22, 4)
	_wall_line(-9, 20, 22, 20)
	_wall_line(-9, 4, -9, 20)
	_wall_line(8, 4, 8, 20)

	# windows: [cell x, cell z, runs along x?, inward normal, zone]
	var win := [
		[-9, 8, false, Vector3(1, 0, 0), "start"], [-9, 15, false, Vector3(1, 0, 0), "start"], [-1, 20, true, Vector3(0, 0, -1), "start"],
		[-13, -20, true, Vector3(0, 0, 1), "plaza"], [-1, -20, true, Vector3(0, 0, 1), "plaza"], [11, -20, true, Vector3(0, 0, 1), "plaza"],
		[-23, -9, false, Vector3(1, 0, 0), "plaza"], [22, -9, false, Vector3(-1, 0, 0), "plaza"], [-16, 4, true, Vector3(0, 0, -1), "plaza"],
		[22, 11, false, Vector3(-1, 0, 0), "workshop"], [14, 20, true, Vector3(0, 0, -1), "workshop"],
	]
	var sill_mat := material("concrete", Color(0.55, 0.52, 0.48), 0.6)
	var brick := material("brick", Color(0.92, 0.86, 0.82), 0.45)
	for w in win:
		var along_x: bool = w[2]
		var cells := [Vector2i(w[0], w[1]), Vector2i(w[0], w[1]) + (Vector2i(1, 0) if along_x else Vector2i(0, 1))]
		for c in cells:
			_walls.erase(c)
			astar.set_point_solid(c, true)
		var center := Vector3(w[0] + (1.0 if along_x else 0.5), 0, w[1] + (0.5 if along_x else 1.0))
		var size := Vector3(2, 0.8, 1) if along_x else Vector3(1, 0.8, 2)
		box(center + Vector3(0, 0.4, 0), size, sill_mat)
		box(center + Vector3(0, 3.5, 0), Vector3(size.x, 2.0, size.z), brick)
		box(center + Vector3(0, 1.65, 0), Vector3(size.x, 1.7, size.z), null, Defs.L_BLOCKER)
		var barrier := Barrier.new()
		barrier.setup(game, self, center, w[3], w[4])
		add_child(barrier)
		windows.append(barrier)

	# doors: [cells, centre, size, cost, label, zone a, zone b]
	for d in [
		[Rect2i(-2, 4, 4, 1), 750, "barricade to the Plaza", "start", "plaza"],
		[Rect2i(8, 10, 1, 4), 1000, "shutter to the Workshop", "start", "workshop"],
		[Rect2i(13, 4, 4, 1), 1000, "Workshop gate", "plaza", "workshop"],
	]:
		var r: Rect2i = d[0]
		for i in range(r.position.x, r.end.x):
			for j in range(r.position.y, r.end.y):
				_walls.erase(Vector2i(i, j))
				astar.set_point_solid(Vector2i(i, j), true)
		var door := Door.new()
		door.setup(game, self, r, d[1], d[2], d[3], d[4])
		add_child(door)
		doors.append(door)

	_emit_walls(brick, sill_mat)

func _emit_walls(brick: Material, cap: Material) -> void:
	var left := _walls.duplicate()
	var keys := left.keys()
	keys.sort()
	for k in keys:
		if not left.has(k):
			continue
		var w := 1
		var h := 1
		while left.has(k + Vector2i(w, 0)) and w < 6:
			w += 1
		if w == 1:
			while left.has(k + Vector2i(0, h)) and h < 6:
				h += 1
		for i in w:
			for j in h:
				left.erase(k + Vector2i(i, j))
				astar.set_point_solid(k + Vector2i(i, j), true)
		box(Vector3(k.x + w / 2.0, WALL_H / 2, k.y + h / 2.0), Vector3(w, WALL_H, h), brick)
		box(Vector3(k.x + w / 2.0, WALL_H + 0.12, k.y + h / 2.0), Vector3(w + 0.12, 0.24, h + 0.12), cap, 0)

func _scenery() -> void:
	# dry fountain with a toppled monument
	var stone := material("concrete", Color(0.62, 0.6, 0.57), 0.5)
	for e in [[Vector3(0, 0.35, -9.7), Vector3(4, 0.7, 0.5)], [Vector3(0, 0.35, -6.3), Vector3(4, 0.7, 0.5)],
			[Vector3(-1.75, 0.35, -8), Vector3(0.5, 0.7, 3)], [Vector3(1.75, 0.35, -8), Vector3(0.5, 0.7, 3)]]:
		box(e[0], e[1], stone)
	box(Vector3(0, 0.8, -8), Vector3(1.1, 1.6, 1.1), stone)
	var fallen := box(Vector3(0.7, 1.75, -8.2), Vector3(0.55, 2.0, 0.55), stone, 0)
	fallen.rotation_degrees = Vector3(14, 20, -52)
	set_solid(-2, -10, 2, -6)

	_car(Vector3(-11, 0, -4), 62)
	_car(Vector3(10.5, 0, -11), -18)
	_car(Vector3(-14, 0, -13), 8)

	for p in [[Vector3(-4.5, 0, 2.2), 0], [Vector3(8, 0, 2.2), 0], [Vector3(-8, 0, -17.5), 180], [Vector3(8, 0, -17.5), 180],
			[Vector3(-20.5, 0, -3), -90], [Vector3(20.5, 0, -3), 90]]:
		model("lamp", p[0], p[1])
		var fwd := Vector3(0, 0, 1).rotated(Vector3.UP, deg_to_rad(p[1]))
		var lamp_light := omni(p[0] + fwd * 0.75 + Vector3(0, 3.9, 0), Color(1.0, 0.66, 0.34), 4.5, 13.0)
		lamp_light.set_meta("caster", true)
		lamp_light.light_volumetric_fog_energy = 2.5

	# interior lamps
	for p in [Vector3(-3.5, 3.4, 9), Vector3(3.5, 3.4, 15)]:
		omni(p, Color(1.0, 0.80, 0.55), 2.0, 10.0).set_meta("caster", true)
		box(p + Vector3(0, 0.15, 0), Vector3(0.5, 0.08, 0.5), _glow(Color(1.0, 0.8, 0.5)), 0)
	for p in [Vector3(12.5, 3.4, 8.5), Vector3(18.5, 3.4, 15)]:
		var l := omni(p, Color(0.7, 0.85, 1.0), 0.35, 10.0)
		power_lights.append(l)

	# roof beams
	var wood := material("wood", Color(0.35, 0.28, 0.22), 0.7)
	for z in [8, 12, 16]:
		box(Vector3(0, 4.35, z + 0.5), Vector3(16, 0.28, 0.28), wood, 0)
		box(Vector3(15.5, 4.35, z + 0.5), Vector3(13, 0.28, 0.28), wood, 0)

	# benches, shelving, sandbags
	for z in [9.5, 12.5]:
		box(Vector3(-4.5, 0.4, z), Vector3(2.4, 0.12, 0.6), wood)
		box(Vector3(-4.5, 0.75, z + 0.32), Vector3(2.4, 0.55, 0.08), wood)
		box(Vector3(-5.5, 0.17, z), Vector3(0.1, 0.34, 0.5), wood, 0)
		box(Vector3(-3.5, 0.17, z), Vector3(0.1, 0.34, 0.5), wood, 0)
	set_solid(-6, 9, -3, 10)
	set_solid(-6, 12, -3, 13)
	var metal := material("metal", Color(0.8, 0.8, 0.8), 0.6)
	box(Vector3(11, 1.1, 5.45), Vector3(3.6, 2.2, 0.8), metal)
	set_solid(9, 5, 13, 6)

	# propaganda and graffiti
	sign_text("CURFEW IN EFFECT\nREMAIN INDOORS\nREPORT ALL BLOOM", Vector3(-4.8, 2.8, 5.02), 0, Color(0.85, 0.8, 0.65), 56)
	sign_text("TRANSIT CHECKPOINT 9", Vector3(4.8, 3.2, 5.02), 0, Color(0.55, 0.75, 0.8), 60)
	sign_text("THEY CAME DOWN THE SPIRE", Vector3(-14, 2.6, -18.98), 0, Color(0.8, 0.18, 0.1), 72)
	sign_text("AIM FOR THE HEAD\nOR THE BLOOM CRAWLS OUT", Vector3(7.98, 2.8, 17), -90, Color(0.9, 0.55, 0.15), 52)
	sign_text("PULL THE LEVER", Vector3(18.5, 2.9, 19.98 - 0.99), 180, Color(0.9, 0.75, 0.2), 60)

	_skyline()

func _water() -> void:
	# the fountain is full again, and a burst main has flooded the west side of the plaza
	for e in [[Vector3(0, 0.52, -8), Vector2(3.1, 2.9), 0.0, Color(0.03, 0.14, 0.15)],
			[Vector3(-9.5, 0.035, -0.5), Vector2(13.0, 8.5), 1.0, Color(0.025, 0.075, 0.08)]]:
		var w := Water.new()
		w.setup(game, e[1], e[2], e[3])
		add_child(w)
		w.position = e[0]
		waters.append(w)
	model("pipe", Vector3(-8.5, 0, 4.0))
	var burst_main := Waterfall.new()
	add_child(burst_main)
	burst_main.setup(waters[1], Vector3(-8.5, 1.92, 3.47), Vector3(0, 0.15, -1.7), 0.04)
	set_solid(-9, 3.4, -8, 4)

func _glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 1.8
	return m

func _car(pos: Vector3, yaw: float) -> void:
	var car := model("car", pos, yaw)
	var body := StaticBody3D.new()
	body.collision_layer = Defs.L_WORLD
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.1, 1.4, 4.2)
	cs.shape = sh
	cs.position.y = 0.7
	body.add_child(cs)
	car.add_child(body)
	for i in range(-6, 7):
		for k in range(-2, 3):
			var p: Vector3 = car.transform * Vector3(k * 0.45, 0, i * 0.33)
			set_solid(p.x - 0.1, p.z - 0.1, p.x + 0.1, p.z + 0.1)

func _skyline() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var dark := material("brick", Color(0.32, 0.29, 0.30), 0.25)
	var lit := _glow(Color(0.85, 0.6, 0.28))
	# an unbroken ring of buildings round the whole map, so nothing beyond it (the end of the ground,
	# the horizon) can be seen between them
	var spots := []   # [position, direction the windows face]
	for x in range(-44, 45, 8):
		spots.append([Vector3(x, 0, -31), Vector3(0, 0, 1)])
		spots.append([Vector3(x, 0, 33), Vector3(0, 0, -1)])
	for z in range(-23, 28, 8):
		spots.append([Vector3(-35, 0, z), Vector3(1, 0, 0)])
		spots.append([Vector3(34, 0, z), Vector3(-1, 0, 0)])
	for e in spots:
		var s: Vector3 = e[0]
		var face: Vector3 = e[1]
		var h: float = rng.randf_range(9, 17)
		var w := rng.randf_range(9.5, 11.0)   # wider than the spacing: neighbours overlap
		box(s + Vector3(0, h / 2, 0), Vector3(w, h, w), dark, 0)
		var side := face.cross(Vector3.UP)
		for i in 3:
			if rng.randf() < 0.6:
				var off := face * (w / 2 + 0.03) + side * rng.randf_range(-w / 3, w / 3)
				box(s + off + Vector3(0, rng.randf_range(4, h - 1.5), 0), Vector3(0.9, 1.2, 0.9) - face.abs() * 0.86, lit, 0)
	var spire := model("spire", Vector3(14, -4, -120), 15)
	spire.scale = Vector3.ONE * 0.85
	for mi in spire.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m: StandardMaterial3D = mi.mesh.surface_get_material(s).duplicate()
			m.disable_fog = true
			if not m.emission_enabled:
				m.albedo_color = Color(0.09, 0.1, 0.14)
			mi.set_surface_override_material(s, m)

func _interactables() -> void:
	var add := func(node: Interactable, pos: Vector3, yaw: float):
		node.game = game
		node.level = self
		add_child(node)
		node.position = pos
		node.rotation_degrees.y = yaw
		node.build()
	add.call(WallBuy.make("shotgun", 750), Vector3(-7.95, 0, 12.2), 90.0)
	add.call(WallBuy.make("smg", 1200), Vector3(21.95, 0, 0), -90.0)
	add.call(WallBuy.make("hk433", 2200), Vector3(-21.95, 0, 0.5), 90.0)
	add.call(AmmoStation.new(), Vector3(3.2, 0, 19.55), 180.0)
	set_solid(2, 19, 4, 20)
	add.call(AmmoStation.new(), Vector3(-12, 0, 3.55), 180.0)
	set_solid(-13, 3, -11, 4)
	for at in [Vector3(-7.4, 0, 19.4), Vector3(6.5, 0, 3.6), Vector3(9.6, 0, 6.2)]:   # start, plaza, workshop
		var kit := Medkit.new()
		kit.game = game
		kit.level = self
		add_child(kit)
		kit.position = at
		kit.build()
	add.call(SupplyCrate.new(), Vector3(17, 0, -18.4), 0.0)
	set_solid(16, -19, 18, -18)
	add.call(PerkMachine.make("wind"), Vector3(5.8, 0, 19.55), 180.0)
	set_solid(5, 19, 7, 20)
	add.call(PerkMachine.make("vest"), Vector3(-21.55, 0, -16), 90.0)
	set_solid(-22, -17, -21, -15)
	add.call(PerkMachine.make("hands"), Vector3(10.5, 0, 19.55), 180.0)
	set_solid(10, 19, 11, 20)
	add.call(PowerSwitch.new(), Vector3(18.8, 0, 18.3), 180.0)
	set_solid(18, 18, 20, 19)
	add.call(Overcharger.new(), Vector3(-6.5, 0, -18.45), 0.0)
	set_solid(-7, -19, -6, -18)

func _physics_props() -> void:
	for p in [
		["crate", Vector3(5.5, 0.45, 7)], ["crate", Vector3(6.4, 0.45, 7.6)], ["block", Vector3(-6.5, 0.2, 18)], ["sawblade", Vector3(3, 0.1, 6.5)],
		["barrel", Vector3(-6.5, 0.6, -1)], ["barrel", Vector3(5.5, 0.6, -14)], ["barrel", Vector3(15, 0.6, -2)], ["barrel", Vector3(-17, 0.6, -9)],
		["barrel", Vector3(20, 0.6, 6.5)], ["sawblade", Vector3(11, 0.1, 15)], ["sawblade", Vector3(11.8, 0.2, 15.2)], ["sawblade", Vector3(20, 0.1, 9)],
		["sawblade", Vector3(-4, 0.1, -13)], ["crate", Vector3(14, 0.45, -6)], ["crate", Vector3(-15, 0.45, 1)], ["block", Vector3(6, 0.2, -3)],
		["block", Vector3(16, 0.2, 13)], ["block", Vector3(-9, 0.2, -12)],
	]:
		var prop := PhysProp.new()
		prop.setup(game, p[0], p[1])
		add_child(prop)

# ------------------------------------------------------------------ zones
func open_zones() -> Dictionary:
	var open := {"start": true}
	for _i in 3:
		for d in doors:
			if d.opened and (open.has(d.zone_a) or open.has(d.zone_b)):
				open[d.zone_a] = true
				open[d.zone_b] = true
	return open

func power_on() -> void:
	for l in power_lights:
		l.light_energy = 2.4
	omni(Vector3(18.5, 2.5, 18), Color(0.4, 1.0, 0.5), 1.5, 6.0)
