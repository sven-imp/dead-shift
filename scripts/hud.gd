class_name HUD
extends CanvasLayer

var game
var _root: Control
var _post: ShaderMaterial
static var quality := 1      # 0 low, 1 medium, 2 high
const QUALITY_NAMES := ["Low", "Medium", "High"]

## First launch: integrated graphics, software rendering and the OpenGL fallback start on Low,
## a real GPU starts on Medium. High (volumetric fog, SSIL, reflections, MSAA) is opt-in.
static func auto_quality() -> int:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return 0
	var kind := RenderingServer.get_video_adapter_type()
	if kind == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
		return 1
	return 0
var _points: Label
var _round: Label
var _ammo: Label
var _weapon: Label
var _prompt: Label
var _banner: Label
var _status: Label
var _fps_hint: Label
var _vignette: TextureRect
var _health: HealthBar
var fullscreen_box: CheckButton   # the options window's, kept in step with F11
var _marker: Label
var _cross: Control
var menu: GameMenu
var _game_ui: Control
var _banner_t := 0.0
var _sub: Label
var _sub_t := 0.0
var _marker_t := 0.0
var _hurt_t := 0.0

func _label(size: int, color: Color, preset: int, offset: Vector2, align := HORIZONTAL_ALIGNMENT_LEFT, width := 500.0) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game_ui.add_child(l)
	l.set_anchors_preset(preset)
	l.position = Vector2.ZERO
	l.size = Vector2(width, size * 1.4)
	l.offset_left = offset.x
	l.offset_top = offset.y
	l.offset_right = offset.x + width
	l.offset_bottom = offset.y + size * 1.4
	return l

# All the numbers that tell you how doomed you are, in a tasteful font.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# screen post-process sits underneath every HUD element
	var post := ColorRect.new()
	post.set_anchors_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post = ShaderMaterial.new()
	_post.shader = load("res://shaders/post.gdshader")
	post.material = _post
	_root.add_child(post)

	var grad := Gradient.new()
	grad.set_color(0, Color(0.5, 0, 0, 0))
	grad.set_color(1, Color(0.55, 0.0, 0.0, 0.95))
	grad.add_point(0.55, Color(0.5, 0, 0, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.05, 0.9)
	_vignette = TextureRect.new()
	_vignette.texture = tex
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0
	_root.add_child(_vignette)

	# everything that only belongs on screen during play
	_game_ui = Control.new()
	_game_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_game_ui)

	_cross = Control.new()
	_cross.set_anchors_preset(Control.PRESET_CENTER)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game_ui.add_child(_cross)
	for r in [Rect2(-1, -11, 2, 7), Rect2(-1, 4, 2, 7), Rect2(-11, -1, 7, 2), Rect2(4, -1, 7, 2), Rect2(-1, -1, 2, 2)]:
		var c := ColorRect.new()
		c.color = Color(0.95, 0.95, 0.9, 0.85)
		c.position = r.position
		c.size = r.size
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cross.add_child(c)

	_marker = _label(34, Color.WHITE, Control.PRESET_CENTER, Vector2(-50, -25), HORIZONTAL_ALIGNMENT_CENTER, 100)
	_marker.text = "✕"
	_marker.visible = false
	_round = _label(64, Color(0.78, 0.08, 0.05), Control.PRESET_BOTTOM_LEFT, Vector2(28, -156))
	_points = _label(30, Color(1.0, 0.86, 0.45), Control.PRESET_BOTTOM_LEFT, Vector2(30, -198))
	_health = HealthBar.new()
	_game_ui.add_child(_health)
	_health.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_health.offset_left = 28
	_health.offset_right = 28 + HealthBar.SIZE.x
	_health.offset_top = -64
	_health.offset_bottom = -64 + HealthBar.SIZE.y
	_ammo = _label(44, Color.WHITE, Control.PRESET_BOTTOM_RIGHT, Vector2(-530, -82), HORIZONTAL_ALIGNMENT_RIGHT)
	_weapon = _label(20, Color(0.8, 0.85, 0.85), Control.PRESET_BOTTOM_RIGHT, Vector2(-530, -112), HORIZONTAL_ALIGNMENT_RIGHT)
	_prompt = _label(22, Color(0.98, 0.96, 0.85), Control.PRESET_CENTER, Vector2(-450, 90), HORIZONTAL_ALIGNMENT_CENTER, 900)
	_banner = _label(40, Color.WHITE, Control.PRESET_CENTER_TOP, Vector2(-450, 110), HORIZONTAL_ALIGNMENT_CENTER, 900)
	_sub = _label(24, Color(0.9, 0.62, 0.55), Control.PRESET_CENTER_BOTTOM, Vector2(-450, -190), HORIZONTAL_ALIGNMENT_CENTER, 900)
	_status = _label(20, Color(0.95, 0.9, 0.7), Control.PRESET_TOP_LEFT, Vector2(28, 20))
	_fps_hint = _label(16, Color(0.7, 0.75, 0.75), Control.PRESET_TOP_RIGHT, Vector2(-420, 20), HORIZONTAL_ALIGNMENT_RIGHT, 390)
	menu = GameMenu.new()
	menu.game = game
	menu.visible = false
	add_child(menu)

func show_menu(mode: String, summary := "") -> void:
	menu.open(mode, summary)
	_game_ui.visible = mode != "title"

func hide_menu() -> void:
	menu.visible = false
	_game_ui.visible = true

func set_prompt(t: String) -> void:
	_prompt.text = t

func banner(text: String, color := Color.WHITE, time := 2.5) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner_t = time

## A line of speech, small, near the bottom of the screen.
func subtitle(text: String, time := 3.5) -> void:
	_sub.text = text
	_sub_t = time

func hitmarker(kill: bool) -> void:
	_marker.visible = true
	_marker.add_theme_color_override("font_color", Color(1, 0.25, 0.2) if kill else Color.WHITE)
	_marker_t = 0.12

func hurt_flash(_from: Vector3) -> void:
	_hurt_t = 0.5

func _process(delta: float) -> void:
	var p = game.player
	_banner_t -= delta
	_banner.modulate.a = clampf(_banner_t, 0, 1)
	_sub_t -= delta
	_sub.modulate.a = clampf(_sub_t, 0, 1)
	_marker_t -= delta
	_marker.visible = _marker_t > 0
	_hurt_t = maxf(0, _hurt_t - delta)
	# barely there at half health, which is where self-healing stops and where it may stay a while
	var danger := clampf((0.6 - p.health / p.max_health) / 0.6, 0.0, 1.0)
	_vignette.modulate.a = clampf(danger * 0.95 + _hurt_t, 0, 1)
	_post.set_shader_parameter("hurt", danger)
	_points.text = "%d" % p.points
	_health.show_health(p.health, p.max_health, delta)
	_round.text = _tally(game.round_num)
	_weapon.text = p.weapon_name() + "     [G] grenades x%d" % p.grenades
	if p.mode == "tether":
		_ammo.text = "HOLDING" if p.held else ("READY" if p.aimed_prop() else "—")
	else:
		var w: Dictionary = p.slots[p.slot]
		_ammo.text = "%d / %d" % [w.mag, w.reserve]
		if p._reloading > 0:
			_ammo.text = "reloading  " + _ammo.text
	var s := []
	for k in p.perks:
		s.append("[%s]" % Defs.PERKS[k].name)
	if game.instakill > 0:
		s.append("INSTANT KILL %d" % ceili(game.instakill))
	if game.double_points > 0:
		s.append("DOUBLE POINTS %d" % ceili(game.double_points))
	_status.text = "\n".join(s)
	_fps_hint.text = "infected left: %d" % game.remaining()
	_cross.visible = not menu.visible and not p.down

func _tally(n: int) -> String:
	if n > 10:
		return str(n)
	var s := ""
	for i in n:
		s += "I"
		if i % 5 == 4:
			s += "  "
	return s
