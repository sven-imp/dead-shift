extends Node3D
## Game flow: rounds, spawning, power-ups, effects, menus.

var world: Node3D
var level: Level
var player: Player
var hud: HUD
var fx: FX
var menu_scene: MenuScene
var console: DevConsole
const TRACER_SHADER := preload("res://shaders/tracer.gdshader")
static var skip_title := false
var round_num := 0
var running := false
var over := false
var power := false
var instakill := 0.0
var double_points := 0.0
var repair_budget := 80
var kills := 0
var headshots := 0

var _to_spawn := 0
var _brutes := 0
var _spawn_t := 0.0
var _break_t := 0.0
var _drops := 0

# Welcome to the shift. Please keep your arms and legs inside the building.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	randomize()
	GameMenu.load_settings()
	GameMenu.apply_fullscreen()
	_input_map()
	AudioServer.set_bus_volume_db(0, linear_to_db(GameMenu.volume))
	world = Node3D.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	level = Level.new()
	level.game = self
	world.add_child(level)
	level.build()
	fx = FX.new()
	fx.game = self
	world.add_child(fx)
	player = Player.new()
	player.game = self
	world.add_child(player)
	player.position = Vector3(0, 0.05, 15)
	hud = HUD.new()
	hud.game = self
	add_child(hud)
	level.apply_quality(HUD.quality)
	console = DevConsole.new()
	console.game = self
	add_child(console)
	var amb := AudioStreamPlayer.new()
	amb.stream = Sfx.stream("ambience")
	amb.volume_db = -9
	add_child(amb)
	amb.finished.connect(amb.play)
	_open_title()
	var args := OS.get_cmdline_user_args()
	if Intro.seen or "--bot" in args or "--shots" in args:
		amb.play()
		menu_scene.play_music()
	else:
		Intro.seen = true
		var intro := Intro.new()
		intro.finished.connect(amb.play)
		intro.finished.connect(menu_scene.play_music)
		add_child(intro)
	if skip_title:
		skip_title = false
		menu_button.call_deferred()
	for a in args:
		if a == "--bot" or a == "--shots":
			var bot = load("res://tools/bot.gd").new()
			bot.game = self
			bot.shots = a == "--shots"
			add_child(bot)

func _input_map() -> void:
	var keys := {"forward": [KEY_W], "back": [KEY_S], "left": [KEY_A], "right": [KEY_D], "sprint": [KEY_SHIFT],
		"jump": [KEY_SPACE], "reload": [KEY_R], "use": [KEY_E], "melee": [KEY_V], "flashlight": [KEY_F],
		"slot1": [KEY_1], "slot2": [KEY_2], "tether": [KEY_Q, KEY_3], "pause": [KEY_ESCAPE],
		"crouch": [KEY_CTRL, KEY_C], "inspect": [KEY_T], "grenade": [KEY_G]}
	var extra := ["fire", "aim", "next_weapon", "prev_weapon", "look_left", "look_right", "look_up", "look_down"]
	for a in extra + keys.keys():
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		InputMap.action_erase_events(a)
	for a in keys:
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	for pair in [["fire", MOUSE_BUTTON_LEFT], ["aim", MOUSE_BUTTON_RIGHT], ["next_weapon", MOUSE_BUTTON_WHEEL_DOWN], ["prev_weapon", MOUSE_BUTTON_WHEEL_UP]]:
		var e := InputEventMouseButton.new()
		e.button_index = pair[1]
		InputMap.action_add_event(pair[0], e)
	_gamepad_map()

# Maps a controller. Yes, the Share button throws grenades. Yes, it is a good use of the Share button.
## Controller: sticks move and look, triggers shoot and aim, face buttons act.
func _gamepad_map() -> void:
	var sticks := {"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0], "forward": [JOY_AXIS_LEFT_Y, -1.0],
		"back": [JOY_AXIS_LEFT_Y, 1.0], "look_left": [JOY_AXIS_RIGHT_X, -1.0], "look_right": [JOY_AXIS_RIGHT_X, 1.0],
		"look_up": [JOY_AXIS_RIGHT_Y, -1.0], "look_down": [JOY_AXIS_RIGHT_Y, 1.0],
		"fire": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "aim": [JOY_AXIS_TRIGGER_LEFT, 1.0]}
	for a in sticks:
		var m := InputEventJoypadMotion.new()
		m.axis = sticks[a][0]
		m.axis_value = sticks[a][1]
		InputMap.action_add_event(a, m)
		InputMap.action_set_deadzone(a, 0.25 if a not in ["fire", "aim"] else 0.4)
	var buttons := {"jump": JOY_BUTTON_A, "melee": JOY_BUTTON_B, "reload": JOY_BUTTON_X, "use": JOY_BUTTON_Y,
		"sprint": JOY_BUTTON_LEFT_STICK, "crouch": JOY_BUTTON_RIGHT_STICK, "next_weapon": JOY_BUTTON_RIGHT_SHOULDER,
		"prev_weapon": JOY_BUTTON_LEFT_SHOULDER, "tether": JOY_BUTTON_DPAD_UP, "flashlight": JOY_BUTTON_DPAD_DOWN,
		"inspect": JOY_BUTTON_BACK, "grenade": JOY_BUTTON_MISC1, "slot1": JOY_BUTTON_DPAD_LEFT, "slot2": JOY_BUTTON_DPAD_RIGHT, "pause": JOY_BUTTON_START}
	for a in buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = buttons[a]
		InputMap.action_add_event(a, e)

func _open_title() -> void:
	menu_scene = MenuScene.new()
	add_child(menu_scene)
	player.visible = false
	level.process_mode = Node.PROCESS_MODE_ALWAYS   # keep the water moving behind the menu
	hud.show_menu("title")
	get_tree().paused = true

func _close_title() -> void:
	if menu_scene == null:
		return
	menu_scene.queue_free()
	menu_scene = null
	level.process_mode = Node.PROCESS_MODE_INHERIT
	player.visible = true
	player.camera.make_current()

## Reload the map, either straight into a new shift or back to the title.
func restart(play: bool) -> void:
	skip_title = play
	get_tree().paused = false
	get_tree().reload_current_scene()

func menu_button() -> void:
	if over:
		restart(true)
		return
	_close_title()
	hud.hide_menu()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not running:
		running = true
		_break_t = 3.0

func pause() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_menu("pause")

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		GameMenu.fullscreen = not GameMenu.fullscreen
		GameMenu.apply_fullscreen()
		GameMenu.save_settings()
		if is_instance_valid(hud.fullscreen_box):
			hud.fullscreen_box.set_pressed_no_signal(GameMenu.fullscreen)
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_QUOTELEFT and running and not over \
			and (console.is_open or not get_tree().paused):
		console.toggle()
		get_viewport().set_input_as_handled()
		return
	if console.is_open:
		return
	if event.is_action_pressed("pause") and running and not over:
		if get_tree().paused:
			menu_button()
		else:
			pause()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and running and not over and not get_tree().paused:
		if not ("--bot" in OS.get_cmdline_user_args()):
			pause()

func game_over() -> void:
	over = true
	await get_tree().create_timer(2.2).timeout
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_menu("over", "You survived %d round%s.\nKills: %d    Headshots: %d" % [round_num, "" if round_num == 1 else "s", kills, headshots])

# ------------------------------------------------------------------ rounds
func alive() -> Array:
	return get_tree().get_nodes_in_group("zombies")

func remaining() -> int:
	return _to_spawn + _brutes + alive().size()

func start_round() -> void:
	round_num += 1
	_to_spawn = Defs.zombie_count(round_num)
	_brutes = round_num / 5 if round_num % 5 == 0 else 0
	_spawn_t = 2.0
	_drops = 0
	repair_budget = 80
	Sfx.play("round_start")
	match round_num:
		3: Lore.unlock(self, "windows")
		5: Lore.unlock(self, "broadcast")
		10: Lore.unlock(self, "dawn")
	hud.banner("ROUND %d" % round_num, Color(0.85, 0.15, 0.08), 3.5)

func _process(delta: float) -> void:
	if get_tree().paused or not running or over:
		return
	instakill = maxf(0, instakill - delta)
	double_points = maxf(0, double_points - delta)
	if _break_t > 0:
		_break_t -= delta
		if _break_t <= 0:
			start_round()
		return
	if remaining() == 0:
		_break_t = 7.0
		Sfx.play("round_end")
		return
	_spawn_t -= delta
	if _spawn_t <= 0 and alive().size() < mini(8 + round_num * 2, 22):
		_spawn_t = maxf(0.5, 2.4 - round_num * 0.16)
		if _brutes > 0 and _to_spawn <= Defs.zombie_count(round_num) / 2:
			_brutes -= 1
			spawn("brute")
		elif _to_spawn > 0:
			_to_spawn -= 1
			var z := spawn("infected")
			if z.tung:
				hud.banner("TUNG TUNG TUNG SAHUR", Color(0.9, 0.6, 0.25), 2.5)

func spawn(kind: String, window: Barrier = null) -> Zombie:
	if window == null:
		var open := level.open_zones()
		var choices := level.windows.filter(func(w): return open.has(w.zone))
		choices.sort_custom(func(a, b): return a.center.distance_to(player.global_position) < b.center.distance_to(player.global_position))
		window = choices.slice(0, 4).pick_random()
	var z := Zombie.new()
	z.setup(self, kind, round_num, window)
	z.position = _free_spawn(window)
	world.add_child(z)
	if kind == "brute":
		Lore.unlock(self, "brute")
	elif z.tung:
		Lore.unlock(self, "tung")
	return z

## A spot at the window that no other zombie is standing in: tries a few, then backs further out.
func _free_spawn(window: Barrier) -> Vector3:
	var others := alive()
	var pos := window.spawn_point()
	for attempt in 40:
		pos = window.spawn_point() - window.inward * (attempt * 0.25)
		var clear := true
		for o in others:
			if is_instance_valid(o) and not o.dead and o.global_position.distance_squared_to(pos) < 1.3:
				clear = false
				break
		if clear:
			break
	return pos

## Gunfire and blasts: zombies that have not noticed you yet turn toward the sound.
var noise_pos := Vector3.ZERO
var noise_at := -100.0
var taunt_at := -100.0
var plea_at := -100.0      # when an infected last begged out loud
func noise(pos: Vector3) -> void:
	noise_pos = pos
	noise_at = Time.get_ticks_msec() / 1000.0

func zombie_died(z: Zombie, source: String, headshot: bool) -> void:
	kills += 1
	if z.kind == "infected" and source != "tung":
		Lore.unlock(self, "infected")
	if headshot:
		headshots += 1
	if source == "nuke":
		return
	var inside := z.state == "chase"
	var pos := z.global_position
	# a body kill sometimes leaves the parasite alive
	if z.kind == "infected" and inside and not headshot and source in ["bullet", "melee"] and round_num >= 2 and randf() < 0.16:
		var m := Zombie.new()
		m.setup(self, "mite", round_num, null)
		m.position = pos + Vector3(0, 0.1, 0)
		world.add_child.call_deferred(m)
	var chance := 1.0 if z.kind == "brute" else 0.04
	if z.kind != "mite" and _drops < 4 and randf() < chance:
		_drops += 1
		var spot := pos
		if not inside and z.barrier:
			spot = z.barrier.inside_point()
		drop(Pickup.KINDS.keys().pick_random(), spot)

func fire(pos: Vector3) -> Fire:
	var f := Fire.new()
	world.add_child(f)
	f.start(self, pos)
	return f

func drop(kind: String, pos: Vector3) -> void:
	var p := Pickup.new()
	p.setup(self, kind, Vector3(pos.x, 0, pos.z))
	world.add_child.call_deferred(p)

func award(n: int) -> void:
	player.earn(n * (2 if double_points > 0 else 1))

func collect(kind: String) -> void:
	Sfx.play("powerup")
	hud.banner(Pickup.KINDS[kind][0], Pickup.KINDS[kind][1])
	match kind:
		"ammo": player.max_ammo()
		"instakill": instakill = 25.0
		"double": double_points = 30.0
		"nuke":
			for z in alive():
				z.damage(1e9, "nuke", false, Vector3.ZERO)
			award(400)
			Sfx.play("explode", -4.0, 1.5)

# ------------------------------------------------------------------ effects
func explosion(pos: Vector3, radius: float, dmg: float, hurts_player := true) -> void:
	noise(pos)
	Sfx.play_at("explode", pos, 8.0)
	for z in alive():
		var d: float = (z.global_position + Vector3(0, 0.8, 0)).distance_to(pos)
		if d < radius:
			z.damage(dmg * (1.0 - d / radius * 0.5), "blast", false, (z.global_position - pos).normalized())
	if hurts_player:
		var d := (player.global_position + Vector3(0, 0.8, 0)).distance_to(pos)
		if d < radius * 0.8:
			player.hurt(55.0 * (1.0 - d / radius), pos)
	for p in get_tree().get_nodes_in_group("props"):
		var to: Vector3 = p.global_position - pos
		if to.length() < radius and not p.exploded and to.length() > 0.05:
			p.apply_central_impulse((to.normalized() + Vector3(0, 0.5, 0)) * 90.0)
			if p.kind == "barrel":
				get_tree().create_timer(0.18, false).timeout.connect(p.explode)
	for b in get_tree().get_nodes_in_group("ragdoll_bones"):
		var away: Vector3 = b.global_position - pos
		if away.length() < radius:
			b.linear_velocity += (away.normalized() + Vector3(0, 0.8, 0)) * 7.0 * (1.0 - away.length() / radius)
	fx.explosion(pos, radius)
	for w: Water in level.waters:
		var at := w.closest(pos)
		if at.distance_to(pos) < radius:
			w.ring(at, 3.0)
			fx.splash(at, 2.2)
	var near := (player.global_position + Vector3(0, 0.8, 0)).distance_to(pos)
	player.shake(clampf(1.4 - near / (radius * 2.2), 0.0, 1.0))

func _burst(pos: Vector3, color: Color, amount: int, speed: float, size: float, life: float, glow: bool) -> void:
	var p := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if glow:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = m
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.94   # exactly 1.0 never draws
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9, 0)
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	world.add_child(p)
	p.global_position = pos
	p.restart()   # "emitting = true" alone drops most of a one-shot burst
	get_tree().create_timer(life + 0.2, false).timeout.connect(p.queue_free)

## If the shot from -> to broke a water surface, splash and ripple there.
func shot_water(from: Vector3, to: Vector3) -> bool:
	for w: Water in level.waters:
		var top: float = w.global_position.y
		if from.y <= top or to.y > top + 0.03:
			continue
		var p := from.lerp(to, clampf((from.y - top) / maxf(from.y - to.y, 0.001), 0.0, 1.0))
		if w.surface_at(p):
			w.ring(p, 1.8)
			fx.splash(p)
			Sfx.play_at("water_hit", p, 2.0, randf_range(0.85, 1.2))
			return true
	return false

func blood(pos: Vector3, big: bool, direction := Vector3.ZERO) -> void:
	fx.blood(pos, direction, big)

func spark(pos: Vector3) -> void:
	_burst(pos, Color(1.0, 0.75, 0.35), 5, 2.5, 0.025, 0.25, true)

# A glowing line that exists purely so you can feel better about your aim.
func tracer(from: Vector3, to: Vector3, color: Color, width: float) -> void:
	var length := from.distance_to(to)
	if length < 0.8:
		return
	var w := width * 3.0
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, w, length)
	var m := ShaderMaterial.new()
	m.shader = TRACER_SHADER
	m.set_shader_parameter("color", Vector3(color.r, color.g, color.b))
	m.set_shader_parameter("length_m", length)
	m.set_shader_parameter("half_width", w * 0.5)
	mesh.material = m
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)
	var up := Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT
	mi.look_at_from_position((from + to) / 2.0, to, up)
	get_tree().create_timer(0.07, false).timeout.connect(mi.queue_free)
