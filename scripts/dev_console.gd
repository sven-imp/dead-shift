class_name DevConsole
extends CanvasLayer
## Developer console. Press ` (backtick / tilde) during a shift, type `help`.

var game
var is_open := false
var _panel: PanelContainer
var _log: RichTextLabel
var _line: LineEdit
var _history: Array[String] = []
var _hist_at := 0

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.035, 0.03, 0.92)
	style.border_color = Color(0.9, 0.55, 0.1)
	style.set_border_width_all(2)
	style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_panel.custom_minimum_size = Vector2(0, 320)
	add_child(_panel)
	var box := VBoxContainer.new()
	_panel.add_child(box)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_font_size_override("normal_font_size", 18)
	box.add_child(_log)
	_line = LineEdit.new()
	_line.placeholder_text = "command (help)"
	_line.add_theme_font_size_override("font_size", 18)
	_line.text_submitted.connect(_submit)
	box.add_child(_line)
	_panel.visible = false
	_print("[color=orange]DEAD SHIFT console[/color]  type [b]help[/b]")

# Backtick: the key nobody else wanted.
func toggle() -> void:
	set_open(not is_open)

func set_open(on: bool) -> void:
	if on == is_open:
		return
	is_open = on
	_panel.visible = on
	if on:
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_line.clear()
		_line.grab_focus.call_deferred()
	else:
		_line.release_focus()
		if game.running and not game.over:
			get_tree().paused = false
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_UP and _history.size() > 0:
			_hist_at = maxi(0, _hist_at - 1)
			_line.text = _history[_hist_at]
			_line.caret_column = _line.text.length()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_DOWN:
			_hist_at = mini(_history.size(), _hist_at + 1)
			_line.text = _history[_hist_at] if _hist_at < _history.size() else ""
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			set_open(false)
			get_viewport().set_input_as_handled()

func _print(t: String) -> void:
	_log.append_text(t + "\n")

func _submit(text: String) -> void:
	_line.clear()
	if text.strip_edges() == "":
		return
	_history.append(text)
	_hist_at = _history.size()
	_print("[color=gray]> " + text + "[/color]")
	_print(run(text))

# Where cheating lives. We call it testing. It is testing.
## Runs one command and returns what to print. Also used by the self-test.
func run(text: String) -> String:
	var parts := text.strip_edges().split(" ", false)
	if parts.is_empty():
		return ""
	var cmd := parts[0].to_lower()
	var args := parts.slice(1)
	var p: Player = game.player
	match cmd:
		"help":
			return "god, heal, points N, grenades N, give WEAPON, ammo, perk NAME|all, round N, kill, spawn [infected|brute|mite] [N],\n" \
				+ "powerup ammo|instakill|double|nuke, power, speed N, clear, close\nweapons: " + ", ".join(Defs.WEAPONS.keys()) \
				+ "\nperks: " + ", ".join(Defs.PERKS.keys())
		"god":
			p.god = not p.god
			return "god mode " + ("ON" if p.god else "off")
		"heal":
			p.health = p.max_health
			return "healed"
		"points":
			if args.is_empty() or not args[0].is_valid_int():
				return "usage: points N"
			p.points = int(args[0])
			return "points = %d" % p.points
		"give":
			if args.is_empty() or not Defs.WEAPONS.has(args[0]):
				return "usage: give WEAPON  (" + ", ".join(Defs.WEAPONS.keys()) + ")"
			p.give_weapon(args[0])
			return "gave " + args[0]
		"grenades":
			p.grenades = clampi(int(args[0]) if args.size() > 0 and args[0].is_valid_int() else Player.MAX_GRENADES, 0, 99)
			return "grenades = %d" % p.grenades
		"ammo":
			p.max_ammo()
			return "ammo refilled"
		"perk":
			if args.is_empty():
				return "usage: perk NAME|all"
			var names: Array = Defs.PERKS.keys() if args[0] == "all" else [args[0]]
			for n in names:
				if not Defs.PERKS.has(n):
					return "no perk '%s'" % n
				p.add_perk(n)
			return "perk " + args[0]
		"round":
			if args.is_empty() or not args[0].is_valid_int():
				return "round now %d. usage: round N" % game.round_num
			for z in game.alive():
				z.queue_free()
			game._to_spawn = 0
			game._brutes = 0
			game.round_num = maxi(0, int(args[0]) - 1)
			game.start_round()
			return "round %d" % game.round_num
		"kill":
			var n: int = game.alive().size()
			for z in game.alive():
				z.damage(1e9, "console", false, Vector3.ZERO)
			return "killed %d" % n
		"spawn":
			var kind: String = args[0] if args.size() > 0 else "infected"
			var count: int = int(args[1]) if args.size() > 1 and args[1].is_valid_int() else 1
			if not ["infected", "brute", "mite"].has(kind):
				return "kinds: infected, brute, mite"
			for i in clampi(count, 1, 30):
				game.spawn(kind)
			return "spawned %d %s" % [clampi(count, 1, 30), kind]
		"powerup":
			if args.is_empty() or not Pickup.KINDS.has(args[0]):
				return "usage: powerup " + "|".join(Pickup.KINDS.keys())
			game.collect(args[0])
			return "powerup " + args[0]
		"power":
			game.power = true
			return "power on"
		"speed":
			if args.is_empty() or not args[0].is_valid_float():
				return "usage: speed N (time scale, 1 = normal)"
			Engine.time_scale = clampf(float(args[0]), 0.1, 4.0)
			return "time scale %.2f" % Engine.time_scale
		"clear":
			_log.clear()
			return ""
		"close":
			set_open(false)
			return ""
	return "unknown command '%s' (help)" % cmd
