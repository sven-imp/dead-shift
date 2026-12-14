class_name Intro
extends CanvasLayer
## Launch cinematic: a lamp snaps on, something in the dark turns and lunges,
## then the studio card and the engine card. Any key or click skips it.

signal finished

const STUDIO := "SVEN-IMP"
const ORANGE := Color(0.93, 0.5, 0.12)

static var seen := false   # once per launch, not again on "Try again"

var _camera: Camera3D
var _lamp: SpotLight3D
var _bulb: StandardMaterial3D
var _anim: AnimationPlayer
var _figure: Node3D
var _view: SubViewportContainer
var _card: Control
var _engine: Control
var _legal: Control
var _fade: ColorRect
var _done := false
var _buzz: AudioStreamPlayer
var _players: Array[AudioStreamPlayer] = []
var _lit := false

func _ready() -> void:
	layer = 100
	for n in ["intro_lamp", "intro_buzz", "intro_hit", "groan1", "zattack"]:
		Sfx.stream(n)      # load now: loading at the cue would stall the tween and push the sound late
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	add_child(_rect(Color.BLACK))
	_build_scene()
	_build_card()
	_build_legal()
	_fade = _rect(Color.BLACK)
	add_child(_fade)
	_run()

func _rect(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r

func _build_scene() -> void:
	_view = SubViewportContainer.new()
	_view.stretch = true
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_view)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	_view.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.1, 0.14, 0.2)
	env.ambient_light_energy = 0.25
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	var concrete := StandardMaterial3D.new()
	concrete.albedo_texture = load("res://textures/concrete.png")
	concrete.normal_enabled = true
	concrete.normal_texture = load("res://textures/concrete_n.png")
	concrete.uv1_scale = Vector3(12, 12, 1)
	concrete.roughness = 0.75
	plane.material = concrete
	floor_mesh.mesh = plane
	vp.add_child(floor_mesh)

	_lamp = SpotLight3D.new()
	_lamp.position = Vector3(0, 3.7, 0.5)
	_lamp.rotation_degrees.x = -81
	_lamp.light_color = Color(1.0, 0.86, 0.62)
	_lamp.light_energy = 0.0
	_lamp.spot_range = 8.0
	_lamp.spot_angle = 34.0
	_lamp.shadow_enabled = true
	vp.add_child(_lamp)
	var shade := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.05
	disc.bottom_radius = 0.16
	disc.height = 0.08
	_bulb = StandardMaterial3D.new()
	_bulb.albedo_color = Color(0.05, 0.05, 0.05)
	_bulb.emission_enabled = true
	_bulb.emission = Color(1.0, 0.86, 0.62)
	_bulb.emission_energy_multiplier = 0.0
	disc.material = _bulb
	shade.mesh = disc
	shade.position = Vector3(0, 2.75, 0)
	vp.add_child(shade)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.6, 1.8, -1.6)
	rim.light_color = Color(0.2, 0.55, 0.7)
	rim.light_energy = 0.5
	vp.add_child(rim)

	_figure = PBR.spawn("infected")
	_figure.rotation.y = PI   # starts with its back to the camera
	vp.add_child(_figure)
	_anim = _figure.find_children("*", "AnimationPlayer", true, false)[0]
	_anim.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
	_anim.play("idle")

	_camera = Camera3D.new()
	_camera.fov = 45.0
	_camera.position = Vector3(0.5, 1.45, 4.6)
	vp.add_child(_camera)
	_camera.look_at_from_position(_camera.position, Vector3(0, 1.2, 0))

func _build_card() -> void:
	_card = CenterContainer.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.visible = false
	add_child(_card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_card.add_child(box)
	var plate := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = ORANGE
	style.content_margin_left = 46
	style.content_margin_right = 46
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	plate.add_theme_stylebox_override("panel", style)
	var pfp := _creator_pfp()
	if pfp:
		box.add_child(pfp)
	box.add_child(plate)
	plate.add_child(_label(STUDIO, 110, Color(0.05, 0.04, 0.03)))
	box.add_child(_label("P R E S E N T S", 28, Color(0.75, 0.72, 0.68)))

	_engine = CenterContainer.new()
	_engine.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_engine.visible = false
	add_child(_engine)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 10)
	_engine.add_child(lines)
	var logo := _godot_logo()
	if logo:
		lines.add_child(logo)
	var v := Engine.get_version_info()
	lines.add_child(_label("M A D E   W I T H", 28, Color(0.75, 0.72, 0.68)))
	lines.add_child(_label("GODOT ENGINE %d.%d" % [v.major, v.minor], 88, Color(0.95, 0.95, 0.92)))

## The official Godot logo (CC BY 4.0, Andrea Calabro) is shown when its file is in the project.
## Drop it at textures/godot_logo.svg or textures/godot_logo.png.
func _godot_logo() -> Control:
	for path in ["res://textures/godot_logo.png", "res://textures/godot_logo.svg"]:
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex:
				var r := TextureRect.new()
				r.texture = tex
				r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				r.custom_minimum_size = Vector2(0, 220)
				return r
	return null

## The creator's profile picture, cropped to a circle, above the studio plate. Put it at textures/creator.png.
func _creator_pfp() -> Control:
	if not ResourceLoader.exists("res://textures/creator.png"):
		return null
	var tex := load("res://textures/creator.png") as Texture2D
	if tex == null:
		return null
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.custom_minimum_size = Vector2(230, 230)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment(){ vec4 c = texture(TEXTURE, UV); float d = length(UV - vec2(0.5)); c.a *= 1.0 - smoothstep(0.485, 0.5, d); COLOR = c; }"
	var m := ShaderMaterial.new()
	m.shader = sh
	r.material = m
	return r

func _build_legal() -> void:
	_legal = CenterContainer.new()
	_legal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_legal.visible = false
	add_child(_legal)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_legal.add_child(col)
	var grey := Color(0.75, 0.72, 0.68)
	var white := Color(0.95, 0.95, 0.92)
	col.add_child(_label("A I   D I S C L O S U R E", 26, ORANGE))
	col.add_child(_label("The code, models, animations and sounds of this game were made by an AI,", 30, white))
	col.add_child(_label("Claude (Anthropic), directed by %s." % STUDIO, 30, white))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 30)
	col.add_child(gap)
	col.add_child(_label("L I C E N S E", 26, ORANGE))
	col.add_child(_label("DEAD SHIFT is free software under the GNU General Public License, version 2.", 30, white))
	col.add_child(_label("The Godot logo is CC BY 4.0, by Andrea Calabro. Source: github.com/sven-imp/dead-shift", 24, grey))

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _sound(name: String, volume := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.stream(name)
	p.volume_db = volume
	p.pitch_scale = pitch
	add_child(p)
	_players.append(p)
	p.play()
	return p

func _light(on: float) -> void:
	var lit := on > 0.0
	if lit and not _lit:
		_sound("intro_lamp")                    # relay clunk exactly as the bulb catches
		if _buzz == null:
			_buzz = _sound("intro_buzz")
	_lit = lit
	if _buzz:
		_buzz.volume_db = 0.0 if lit else -80.0   # hum only while it is lit
	_lamp.light_energy = 9.0 * on
	_bulb.emission_energy_multiplier = 3.0 * on

# The whole cinematic, in one tween, with great confidence and no film crew.
func _run() -> void:
	var t := create_tween()
	t.tween_interval(0.5)
	t.tween_callback(func():
		_fade.color.a = 0.0)
	for flick in [[1.0, 0.07], [0.0, 0.16], [0.7, 0.05], [0.0, 0.3], [1.0, 0.0]]:
		t.tween_callback(_light.bind(flick[0]))
		t.tween_interval(flick[1])
	t.tween_property(_camera, "position", Vector3(0.12, 1.5, 2.7), 2.4).set_trans(Tween.TRANS_SINE)
	t.tween_callback(_sound.bind("groan1", -2.0, 0.7))
	t.tween_property(_figure, "rotation:y", 0.0, 0.9).set_trans(Tween.TRANS_SINE)
	t.tween_interval(0.5)
	t.tween_callback(func():
		_anim.play("attack", 0.08, 1.2)
		_sound("zattack", 2.0, 0.85))
	t.tween_property(_figure, "position:z", 1.7, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func():
		_view.visible = false
		_fade.color.a = 0.0
		_card.visible = true
		_card.modulate.a = 1.0
		if _buzz:
			_buzz.stop()
		_sound("intro_hit"))
	t.tween_interval(2.1)
	t.tween_property(_fade, "color:a", 1.0, 0.5)
	t.tween_callback(func():
		_card.visible = false
		_engine.visible = true)
	t.tween_property(_fade, "color:a", 0.0, 0.4)
	t.tween_interval(1.6)
	t.tween_property(_fade, "color:a", 1.0, 0.5)
	t.tween_callback(func():
		_engine.visible = false
		_legal.visible = true)
	t.tween_property(_fade, "color:a", 0.0, 0.4)
	t.tween_interval(4.2)
	t.tween_property(_fade, "color:a", 1.0, 0.5)
	t.tween_callback(finish)

func _input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) and event.is_pressed():
		get_viewport().set_input_as_handled()
		finish()

# Skips the cinematic. We worked hard on that, but it is fine, truly.
func finish() -> void:
	if _done:
		return
	_done = true
	for p in _players:
		p.stop()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	finished.emit()
	queue_free()
