class_name GameMenu
extends Control
## Title, pause and game-over screens: a live scene behind, plain text entries lower left,
## and small windows for options and controls.

const ORANGE := Color(0.95, 0.55, 0.14)
const PALE := Color(0.86, 0.86, 0.82)

static var volume := 0.8
static var sensitivity := 2.2
static var fov := 78.0       # vertical, in degrees
static var fullscreen := false

const SETTINGS := "user://settings.cfg"

static func load_settings() -> void:
	HUD.quality = HUD.auto_quality()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) != OK:
		return
	volume = clampf(float(cfg.get_value("options", "volume", volume)), 0.0, 1.0)
	sensitivity = clampf(float(cfg.get_value("options", "sensitivity", sensitivity)), 0.5, 5.0)
	fov = clampf(float(cfg.get_value("options", "fov", fov)), 55.0, 148.0)
	fullscreen = bool(cfg.get_value("options", "fullscreen", fullscreen))
	HUD.quality = clampi(int(cfg.get_value("options", "quality", HUD.quality)), 0, 2)
	for id in cfg.get_value("lore", "unlocked", []):
		if not Lore.unlocked.has(str(id)):
			Lore.unlocked.append(str(id))

static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("options", "volume", volume)
	cfg.set_value("options", "sensitivity", sensitivity)
	cfg.set_value("options", "fov", fov)
	cfg.set_value("options", "fullscreen", fullscreen)
	cfg.set_value("options", "quality", HUD.quality)
	cfg.set_value("lore", "unlocked", Lore.unlocked)
	cfg.save(SETTINGS)

static func apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)

var game
var mode := "title"           # title, pause, over
var _shade: ColorRect
var _title: Label
var _sub: Label
var _list: VBoxContainer
var _window: PanelContainer
var _window_title: Label
var _window_body: VBoxContainer

# Builds the menu. Every button was lovingly placed by someone who likes buttons.
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# darken the left side so the text reads over any background
	_shade = ColorRect.new()
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.82))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	var side := TextureRect.new()
	side.texture = tex
	side.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	side.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	side.anchor_right = 0.62
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(side)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 130
	column.offset_bottom = -110
	column.alignment = BoxContainer.ALIGNMENT_END
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var wide := FontVariation.new()
	wide.base_font = ThemeDB.fallback_font
	wide.spacing_glyph = 14
	_title = _label("", 92, Color.WHITE)
	_title.add_theme_font_override("font", wide)
	column.add_child(_title)
	var rule := ColorRect.new()
	rule.color = ORANGE
	rule.custom_minimum_size = Vector2(190, 4)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(rule)
	_sub = _label("", 22, Color(0.75, 0.73, 0.68))
	column.add_child(_sub)
	var gap := Control.new()
	gap.custom_minimum_size.y = 46
	column.add_child(gap)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	column.add_child(_list)
	_build_window()

func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_y", 3)
	return l

## A bare text entry that lights up and steps right when pointed at.
func _entry(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_ALL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.custom_minimum_size.x = 380
	var empty := StyleBoxEmpty.new()
	var lit := StyleBoxEmpty.new()
	lit.content_margin_left = 18
	for s in ["normal", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(s, empty)
	for s in ["hover", "hover_pressed"]:
		b.add_theme_stylebox_override(s, lit)
	b.add_theme_font_size_override("font_size", 36)
	b.add_theme_color_override("font_color", PALE)
	b.add_theme_color_override("font_focus_color", ORANGE)
	for c in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, ORANGE)
	b.mouse_entered.connect(func(): Sfx.play("menu_hover", -10.0))
	b.pressed.connect(func():
		Sfx.play("menu_click", -4.0)
		action.call())
	return b

func entries() -> Array:
	return _list.get_children().map(func(b): return b.text)

func entry(text: String) -> Button:
	for b in _list.get_children():
		if b.text == text:
			return b
	return null

func open(p_mode: String, summary := "") -> void:
	mode = p_mode
	_window.visible = false
	_title.text = {"title": "DEAD SHIFT", "pause": "PAUSED", "over": "SHIFT OVER"}[mode]
	_sub.text = summary if summary != "" else ("The occupation is over. What it left behind is not." if mode == "title" else "")
	_shade.color = Color(0, 0, 0, 0.0 if mode == "title" else 0.45)
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	match mode:
		"title": _list.add_child(_entry("CLOCK IN", func(): game.menu_button()))
		"pause": _list.add_child(_entry("RESUME", func(): game.menu_button()))
		"over": _list.add_child(_entry("TRY AGAIN", func(): game.restart(true)))
	_list.add_child(_entry("OPTIONS", show_options))
	_list.add_child(_entry("CONTROLS", show_controls))
	_list.add_child(_entry("ARCHIVE", show_archive))
	_list.add_child(_entry("CREDITS", show_credits))
	if mode != "title":
		_list.add_child(_entry("MAIN MENU", func(): game.restart(false)))
	_list.add_child(_entry("QUIT", func(): get_tree().quit()))
	visible = true

func _build_window() -> void:
	_window = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.095, 0.09, 0.95)
	style.border_color = Color(0.42, 0.42, 0.38)
	style.set_border_width_all(2)
	style.set_content_margin_all(22)
	_window.add_theme_stylebox_override("panel", style)
	_window.set_anchors_preset(Control.PRESET_CENTER)
	_window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_window.grow_vertical = Control.GROW_DIRECTION_BOTH
	_window.custom_minimum_size = Vector2(640, 0)
	_window.visible = false
	add_child(_window)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	_window.add_child(box)
	var bar := HBoxContainer.new()
	box.add_child(bar)
	_window_title = _label("", 30, ORANGE)
	_window_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_window_title)
	var close := Button.new()
	close.text = "  ✕  "
	close.pressed.connect(close_window)
	bar.add_child(close)
	box.add_child(HSeparator.new())
	_window_body = VBoxContainer.new()
	_window_body.add_theme_constant_override("separation", 14)
	box.add_child(_window_body)

func window_open() -> bool:
	return _window.visible

func close_window() -> void:
	_window.visible = false

func _show_window(title: String) -> void:
	_window_title.text = title
	for c in _window_body.get_children():
		_window_body.remove_child(c)
		c.queue_free()
	_window.visible = true
	_window.reset_size()

func _slider(text: String, low: float, high: float, value: float, changed: Callable, step := 0.05) -> HSlider:
	var row := HBoxContainer.new()
	var l := _label(text, 22, PALE)
	l.custom_minimum_size.x = 260
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(320, 28)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(changed)
	row.add_child(s)
	_window_body.add_child(row)
	return s

func show_options() -> void:
	_show_window("OPTIONS")
	_slider("Mouse sensitivity", 0.5, 5.0, sensitivity, func(x):
		sensitivity = x
		game.player.sensitivity = x * 0.001
		save_settings())
	var view := _slider("Field of view", 55.0, 148.0, fov, func(x):
		fov = x
		game.player.camera.fov = x
		save_settings(), 1.0)
	var degrees := _label("%d°" % fov, 22, ORANGE)
	degrees.custom_minimum_size.x = 56
	view.get_parent().add_child(degrees)
	view.value_changed.connect(func(x): degrees.text = "%d°" % x)
	_slider("Volume", 0.0, 1.0, volume, func(x):
		volume = x
		AudioServer.set_bus_volume_db(0, linear_to_db(x))
		save_settings())
	var qrow := HBoxContainer.new()
	var qlabel := _label("Graphics quality", 22, Color(0.9, 0.88, 0.84))
	qrow.add_child(qlabel)
	var quality := OptionButton.new()
	quality.add_theme_font_size_override("font_size", 22)
	for n in HUD.QUALITY_NAMES:
		quality.add_item(n)
	quality.selected = HUD.quality
	quality.item_selected.connect(func(i: int):
		HUD.quality = i
		game.level.apply_quality(i)
		save_settings())
	qrow.add_child(quality)
	_window_body.add_child(qrow)
	var full := CheckButton.new()
	full.text = "Full screen (F11)"
	full.add_theme_font_size_override("font_size", 22)
	full.button_pressed = fullscreen
	full.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	full.toggled.connect(func(on: bool):
		fullscreen = on
		apply_fullscreen()
		save_settings())
	_window_body.add_child(full)
	game.hud.fullscreen_box = full

func show_credits() -> void:
	_show_window("CREDITS")
	var lines := [["Game", "SVEN-IMP"], ["Engine", "Godot Engine"], ["Physics", "Jolt Physics"],
		["Models and animation", "Blender"], ["Programming, models, sounds", "Claude (Anthropic)"],
		["Super Shotgun", "A reference to the one in Doom II"],
		["Tung Tung Tung Sahur", "Added as a joke, on purpose"]]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 8)
	for row in lines:
		grid.add_child(_label(row[0], 22, ORANGE))
		grid.add_child(_label(row[1], 22, PALE))
	_window_body.add_child(grid)
	_window_body.add_child(_label("Thanks for playing.", 22, Color(0.75, 0.73, 0.68)))

## The lore the player has found so far; entries still to find show only a hint.
func show_archive() -> void:
	_show_window("ARCHIVE")
	var body := _label("", 21, PALE)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(600, 0)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620, 250)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(body)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	var show := func(e: Array):
		body.text = e[2] if Lore.is_unlocked(e[0]) else "Not found yet.\n\nHow: %s" % e[3]
	for e in Lore.ENTRIES:
		var b := Button.new()
		b.text = e[1] if Lore.is_unlocked(e[0]) else "???"
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(show.bind(e))
		row.add_child(b)
	_window_body.add_child(_label("%d of %d entries found" % [Lore.unlocked.size(), Lore.ENTRIES.size()], 20, ORANGE))
	_window_body.add_child(row)
	_window_body.add_child(scroll)
	show.call(Lore.ENTRIES[0])

func show_controls() -> void:
	_show_window("CONTROLS")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 8)
	for row in [["W A S D", "Move"], ["Shift / Space", "Sprint / jump"], ["Left click / R", "Shoot / reload"], ["V", "Wrench"],
			["1, 2, wheel", "Switch guns"], ["Q or 3", "Mag-tether"], ["Right / left click", "Grab junk / hurl it"],
			["E", "Buy, use, hold to repair"], ["F / Esc", "Flashlight / pause"], ["Ctrl / C", "Crouch (hold)"], ["T / Pad Back", "Inspect weapon"], ["Right mouse / Pad LT", "Aim down the sights"], ["G / Pad Share", "Throw a grenade"], ["` (backtick)", "Dev console, type help"],
			["Pad sticks / RT LT", "Move, look / shoot, aim"], ["Pad A X Y B", "Jump, reload, use, wrench"],
			["Pad L3 / R3", "Sprint / crouch"], ["Pad D-pad, bumpers", "Guns, tether, flashlight / cycle guns"]]:
		grid.add_child(_label(row[0], 22, ORANGE))
		grid.add_child(_label(row[1], 22, PALE))
	_window_body.add_child(grid)

func _input(event: InputEvent) -> void:
	# Esc closes the window first, before it can unpause the game
	if visible and _window.visible and event.is_action_pressed("pause"):
		close_window()
		get_viewport().set_input_as_handled()
