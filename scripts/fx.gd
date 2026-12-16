class_name FX
extends Node3D
## Short-lived effects: blood, spent casings and explosions.

const MAX_SPLATS := 140
const MAX_CASINGS := 60

var game
var splats: Array = []
var casings: Array = []
var _mats := {}

func _tex(name: String) -> Texture2D:
	return load("res://textures/%s.png" % name)

## Cached billboard / flat material built from one of the soft textures.
func _mat(tex: String, color: Color, billboard: bool, additive := false, lit := false) -> StandardMaterial3D:
	var key := "%s|%s|%s%s%s" % [tex, color.to_html(), billboard, additive, lit]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = _tex(tex)
		m.albedo_color = color
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		if not lit:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if additive:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		if billboard:
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.billboard_keep_scale = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	return _mats[key]

# Confetti, but sadder and with more blood.
## One-shot particle burst. opts: dir, spread, speed [min,max], gravity, size, grow, colors, damping, radius
func burst(pos: Vector3, mat: Material, amount: int, life: float, opts: Dictionary) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * float(opts.get("size", 0.1))
	quad.material = mat
	p.mesh = quad
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = opts.get("explosiveness", 0.94)   # exactly 1.0 never draws
	p.direction = opts.get("dir", Vector3.UP)
	p.spread = opts.get("spread", 180.0)
	var speed: Array = opts.get("speed", [1.0, 3.0])
	p.initial_velocity_min = speed[0]
	p.initial_velocity_max = speed[1]
	p.gravity = opts.get("gravity", Vector3(0, -9.8, 0))
	p.damping_min = opts.get("damping", 0.0)
	p.damping_max = opts.get("damping", 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	if opts.has("radius"):
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = opts.radius
	var curve := Curve.new()
	curve.max_value = 4.0
	var grow: Array = opts.get("grow", [1.0, 0.2])
	curve.add_point(Vector2(0, grow[0]))
	curve.add_point(Vector2(1, grow[1]))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	var colors: Array = opts.get("colors", [Color.WHITE, Color(1, 1, 1, 0)])
	ramp.offsets = PackedFloat32Array(range(colors.size()).map(func(i): return float(i) / (colors.size() - 1)))
	ramp.colors = PackedColorArray(colors)
	p.color_ramp = ramp
	add_child(p)
	p.global_position = pos
	p.restart()   # "emitting = true" alone drops most of a one-shot burst
	get_tree().create_timer(life * 1.3 + 0.1, false).timeout.connect(p.queue_free)
	return p

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Defs.L_WORLD))

## A flat mark stuck to a surface (works in every renderer).
func mark(pos: Vector3, normal: Vector3, size: float, color: Color, life := 40.0, grow := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	mi.mesh = quad
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex("splat")
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# wet and thick: glossy clearcoat over a normal map made from the splat's own shape
	m.roughness = 0.2
	m.metallic_specular = 0.9
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.04
	m.normal_enabled = true
	m.normal_texture = _tex("splat_n")
	m.normal_scale = 1.6
	m.render_priority = -1
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var n := normal.normalized()
	var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var basis := Basis(side, n.cross(side), n).rotated(n, randf() * TAU)
	var lift := 0.032 if n.y > 0.9 else 0.012
	mi.global_transform = Transform3D(basis, pos + n * (lift + randf() * 0.006))
	var tw := mi.create_tween()
	if grow > 0.0:
		mi.scale = Vector3.ONE * grow
		tw.tween_property(mi, "scale", Vector3.ONE, 3.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_interval(life)
	tw.tween_property(m, "albedo_color:a", 0.0, 3.0)
	tw.tween_callback(mi.queue_free)
	splats = splats.filter(func(s): return is_instance_valid(s))
	splats.append(mi)
	if splats.size() > MAX_SPLATS:
		splats.pop_front().queue_free()
	return mi

# ------------------------------------------------------------------ blood
func blood(pos: Vector3, direction: Vector3, big: bool) -> void:
	var dir := direction.normalized() if direction.length() > 0.1 else Vector3.UP
	var red := _mat("soft", Color(0.36, 0.006, 0.003), true)
	# droplets carried with the shot, plus a short mist where it entered
	burst(pos, red, 40 if big else 18, 0.7, {"dir": dir, "spread": 28.0, "speed": [1.5, 6.5 if big else 4.5],
		"size": 0.1, "grow": [1.0, 0.7], "colors": [Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)]})
	burst(pos, red, 8 if big else 4, 0.35, {"dir": -dir, "spread": 70.0, "speed": [0.3, 1.4], "gravity": Vector3(0, -1.5, 0),
		"size": 0.42 if big else 0.28, "grow": [0.5, 1.8], "colors": [Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)]})
	var dark := Color(0.30, 0.005, 0.003, 0.96)
	var wall := _ray(pos, pos + dir * 2.8)
	if wall:
		mark(wall.position, wall.normal, randf_range(0.45, 0.8) * (1.5 if big else 1.0), dark)
	if big or randf() < 0.5:
		var drop_at := pos + dir * randf_range(0.3, 1.4)
		var floor_hit := _ray(drop_at, drop_at + Vector3.DOWN * 3.0)
		if floor_hit:
			mark(floor_hit.position, floor_hit.normal, randf_range(0.3, 0.65), dark)

## Pale splinters and a puff of sawdust, for anything wooden that breaks.
func wood_chips(pos: Vector3, direction: Vector3, big := true) -> void:
	var dir := direction.normalized() if direction.length() > 0.1 else Vector3.UP
	var chip := _mat("soft", Color(0.62, 0.42, 0.2), true, false, false)
	burst(pos, chip, 36 if big else 10, 0.8, {"dir": dir, "spread": 40.0, "speed": [1.5, 6.0], "size": 0.07, "grow": [1.0, 0.8],
		"colors": [Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)]})
	burst(pos, _mat("soft", Color(0.72, 0.55, 0.32), true), 8 if big else 3, 0.7, {"dir": Vector3.UP, "spread": 80.0, "speed": [0.2, 1.2],
		"gravity": Vector3(0, -0.6, 0), "size": 0.5, "grow": [0.5, 1.8], "colors": [Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)]})

## Hot sparks and a wisp of smoke thrown from a muzzle (world position), along the barrel direction.
func muzzle(pos: Vector3, dir: Vector3, strength: float, color: Color) -> void:
	var hot := _mat("soft", color.lerp(Color.WHITE, 0.35), true, true)
	burst(pos, hot, int(5 + 9 * strength), 0.28, {"dir": dir, "spread": 22.0, "speed": [3.0, 9.0 * (0.6 + strength * 0.5)], "size": 0.028,
		"grow": [1.0, 0.3], "gravity": Vector3(0, -4.0, 0), "colors": [Color.WHITE, Color(1, 0.7, 0.3, 1), Color(1, 0.3, 0.05, 0)]})
	burst(pos, _mat("soft", Color(0.55, 0.55, 0.55), true), 3 + int(3 * strength), 0.9, {"dir": dir + Vector3(0, 0.4, 0), "spread": 35.0, "speed": [0.3, 1.5],
		"gravity": Vector3(0, 0.25, 0), "size": 0.3 * (0.6 + strength), "grow": [0.4, 2.0], "damping": 1.5,
		"colors": [Color(1, 1, 1, 0.28), Color(1, 1, 1, 0)]})

## The slowly spreading puddle under a corpse.
func pool(pos: Vector3, size: float) -> void:
	var hit := _ray(pos + Vector3(0, 0.5, 0), pos + Vector3(0, -2.0, 0))
	if hit:
		mark(hit.position, hit.normal, size, Color(0.24, 0.004, 0.002, 0.95), 25.0, 0.15)

# ------------------------------------------------------------------ casings
func casing(from: Transform3D, inherit: Vector3, kind: String) -> void:
	var c := Casing.new()
	add_child(c)
	c.setup(from, inherit, kind)
	casings = casings.filter(func(x): return is_instance_valid(x))
	casings.append(c)
	if casings.size() > MAX_CASINGS:
		casings.pop_front().queue_free()

# ------------------------------------------------------------------ water
## A bullet or blast breaking a water surface.
func splash(pos: Vector3, strength := 1.0) -> void:
	var foam := _mat("soft", Color(0.78, 0.88, 0.9), true)
	# a thin column that falls back, plus a crown of droplets
	burst(pos, foam, int(16 * strength), 0.5, {"spread": 6.0, "speed": [1.0, 3.2 * strength], "size": 0.1 * strength,
		"grow": [1.0, 0.5], "colors": [Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)]})
	burst(pos, foam, int(16 * strength), 0.5, {"spread": 48.0, "speed": [0.8, 2.4 * strength], "size": 0.045,
		"grow": [1.0, 0.6], "colors": [Color.WHITE, Color(1, 1, 1, 0)]})
	burst(pos + Vector3(0, 0.05, 0), foam, 4, 0.35, {"spread": 80.0, "speed": [0.1, 0.4], "gravity": Vector3.ZERO,
		"size": 0.22 * strength, "grow": [0.6, 1.6], "colors": [Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)]})

# ------------------------------------------------------------------ explosion
func explosion(pos: Vector3, radius: float) -> void:
	var s := radius / 5.0
	# boiling fireball (shaders/fireball.gdshader)
	for i in 3:
		var ball := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 40
		sphere.rings = 20
		ball.mesh = sphere
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/fireball.gdshader")
		sm.set_shader_parameter("noise_tex", _tex("noise"))
		sm.set_shader_parameter("seed_offset", randf() * 9.0)
		ball.material_override = sm
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ball)
		ball.global_position = pos + Vector3(randf_range(-0.6, 0.6), 0.2 + randf() * 0.8, randf_range(-0.6, 0.6)) * (0.0 if i == 0 else s)
		var size := (1.7 if i == 0 else randf_range(0.8, 1.2)) * s
		ball.scale = Vector3.ONE * 0.25 * size
		var time := 0.75 + i * 0.1
		var tw := ball.create_tween().set_parallel()
		tw.tween_property(ball, "scale", Vector3.ONE * size, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
		tw.tween_property(ball, "position:y", ball.position.y + 0.9 * s, time)
		tw.tween_method(func(v: float): sm.set_shader_parameter("age", v), 0.0, 1.0, time)
		tw.chain().tween_callback(ball.queue_free)
	# flames, rolling smoke, sparks, rubble, ground dust
	burst(pos, _mat("soft", Color(1.0, 0.55, 0.12), true, true), 36, 0.5, {"speed": [2.0, 8.0 * s], "damping": 9.0, "gravity": Vector3.ZERO,
		"size": 0.8 * s, "grow": [0.7, 1.6], "colors": [Color(1, 0.95, 0.7), Color(1, 0.4, 0.1, 0.7), Color(0.3, 0.05, 0, 0)]})
	burst(pos + Vector3(0, 0.3, 0), _mat("puff", Color.WHITE, true), 70, 3.2, {"speed": [0.5, 3.5], "damping": 2.2, "gravity": Vector3(0, 0.8, 0),
		"radius": 0.9 * s, "size": 1.7 * s, "grow": [0.6, 2.4], "explosiveness": 0.88,
		"colors": [Color(0.10, 0.05, 0.02, 0.0), Color(0.035, 0.03, 0.028, 1.0), Color(0.06, 0.055, 0.05, 0.75), Color(0.09, 0.085, 0.08, 0.0)]})
	burst(pos, _mat("soft", Color(1.0, 0.7, 0.25), true, true), 70, 1.1, {"speed": [4.0, 15.0], "damping": 3.0,
		"size": 0.09, "grow": [1.0, 0.3], "colors": [Color.WHITE, Color(1, 0.6, 0.2), Color(1, 0.2, 0, 0)]})
	burst(Vector3(pos.x, 0.15, pos.z), _mat("puff", Color.WHITE, true), 30, 1.2, {"dir": Vector3.RIGHT, "spread": 180.0, "speed": [5.0, 10.0 * s],
		"damping": 9.0, "gravity": Vector3.ZERO, "radius": 0.4, "size": 0.7, "grow": [0.5, 2.2],
		"colors": [Color(0.42, 0.37, 0.32, 0.55), Color(0.4, 0.36, 0.32, 0.0)]}).flatness = 1.0
	var rubble := burst(pos, StandardMaterial3D.new(), 24, 1.4, {"speed": [3.0, 10.0], "size": 0.1, "grow": [1.0, 1.0],
		"colors": [Color.WHITE, Color.WHITE]})
	var chunk := BoxMesh.new()
	chunk.size = Vector3(0.09, 0.06, 0.07)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.07, 0.06, 0.055)
	chunk.material = stone
	rubble.mesh = chunk
	rubble.particle_flag_rotate_y = true
	var ground := _ray(pos + Vector3(0, 0.3, 0), pos + Vector3(0, -2.5, 0))
	if ground:
		mark(ground.position, ground.normal, 3.4 * s, Color(0.015, 0.012, 0.01, 0.9), 30.0)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.omni_range = 16.0 * s
	light.light_energy = 14.0
	light.light_volumetric_fog_energy = 3.0
	add_child(light)
	light.global_position = pos + Vector3(0, 0.8, 0)
	var fade := light.create_tween()
	fade.tween_property(light, "light_energy", 0.0, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	fade.tween_callback(light.queue_free)
