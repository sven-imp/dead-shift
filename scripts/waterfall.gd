class_name Waterfall
extends Node3D
## Water gushing from the burst main: a falling sheet, spray, mist, foam and rings.

var water: Water
var _landing := Vector3.ZERO
var _tick := 0.0

func setup(p_water: Water, mouth: Vector3, velocity: Vector3, floor_y: float) -> void:
	water = p_water
	var g := Vector3(0, -9.8, 0)
	var fall := sqrt(2.0 * (mouth.y - floor_y) / 9.8)
	_landing = mouth + velocity * fall + g * 0.5 * fall * fall
	var noise: Texture2D = load("res://textures/noise.png")
	# two nested shells scrolling at different rates read as a thick, broken stream
	for layer in [[1.0, 0.0, 0.92], [1.55, 3.7, 0.45]]:
		var mi := MeshInstance3D.new()
		mi.mesh = _stream(mouth, velocity, fall, layer[0])
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/waterfall.gdshader")
		m.set_shader_parameter("noise_tex", noise)
		m.set_shader_parameter("offset", layer[1])
		m.set_shader_parameter("density", layer[2])
		m.set_shader_parameter("fall_time", fall)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	# spray thrown up where it lands, drifting mist, drops breaking off the stream
	_emitter(_landing, "soft", 70, 0.55, 0.06, Vector3.UP, 62.0, [0.8, 2.4], Vector3(0, -9.8, 0), 0.12, Color(0.85, 0.93, 0.96, 0.8))
	_emitter(_landing + Vector3(0, 0.1, 0), "puff", 18, 1.6, 0.55, Vector3.UP, 80.0, [0.2, 0.7], Vector3(0, 0.05, 0), 0.25, Color(0.7, 0.78, 0.82, 0.16))
	_emitter(mouth + velocity * 0.12, "soft", 40, fall * 0.85, 0.035, velocity.normalized(), 9.0, [velocity.length() * 0.7, velocity.length() * 1.35], g, 0.08, Color(0.8, 0.9, 0.95, 0.65))
	var sound := AudioStreamPlayer3D.new()
	sound.stream = Sfx.stream("waterfall")
	sound.unit_size = 3.0
	sound.max_distance = 28.0
	sound.volume_db = -4.0
	add_child(sound)
	sound.position = _landing
	sound.finished.connect(sound.play)
	sound.autoplay = true
	sound.play.call_deferred()

func _stream(mouth: Vector3, velocity: Vector3, fall: float, widen: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 22
	var sides := 18
	for i in rings + 1:
		var t := fall * i / rings
		var u := float(i) / rings
		var center := mouth + velocity * t + Vector3(0, -4.9, 0) * t * t
		var tangent := (velocity + Vector3(0, -9.8, 0) * t).normalized()
		var side := tangent.cross(Vector3.UP).normalized()
		if side.length() < 0.5:
			side = Vector3.RIGHT
		var other := tangent.cross(side).normalized()
		var radius := (0.085 + 0.085 * u) * widen
		for k in sides + 1:
			var a := TAU * k / sides
			var n := side * cos(a) + other * sin(a)
			st.set_normal(n)
			st.set_uv(Vector2(float(k) / sides, t))
			st.add_vertex(center + side * cos(a) * radius * 1.25 + other * sin(a) * radius * 0.8)
	for i in rings:
		for k in sides:
			var a := i * (sides + 1) + k
			var b := a + sides + 1
			for index in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(index)
	return st.commit()

func _emitter(pos: Vector3, tex: String, amount: int, life: float, size: float, dir: Vector3, spread: float, speed: Array, gravity: Vector3, radius: float, color: Color) -> void:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://textures/%s.png" % tex)
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	quad.material = m
	p.mesh = quad
	p.amount = amount
	p.lifetime = life
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed[0]
	p.initial_velocity_max = speed[1]
	p.gravity = gravity
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	add_child(p)
	p.position = pos

func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0:
		_tick = 0.22
		water.ring(_landing + Vector3(randf_range(-0.1, 0.1), 0, randf_range(-0.1, 0.1)), 0.9)
