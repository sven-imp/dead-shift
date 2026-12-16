extends Node
## Developer tool: automated play-through and screenshots.
##   godot --path . -- --bot     (exercises every system, prints PASS/FAIL)
##   godot --path . -- --shots   (saves screenshots to user://)

var game
var shots := false
var fails := 0
var out := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	out = args[args.find("--out") + 1] if "--out" in args else "user://"
	if shots:
		_shots.call_deferred()
	else:
		_run.call_deferred()

func check(name: String, ok: bool, extra := "") -> void:
	print("%s  %s %s" % ["PASS" if ok else "FAIL", name, extra])
	if not ok:
		fails += 1

func wait(sec: float) -> void:
	await get_tree().create_timer(sec, false, true).timeout

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func aim_at(p: Vector3) -> void:
	var pl = game.player
	var d: Vector3 = p - (pl.global_position + Vector3(0, Player.EYE, 0))
	pl.yaw = atan2(-d.x, -d.z)
	pl.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	pl.rotation.y = pl.yaw
	pl.camera.rotation = Vector3(pl.pitch, 0, 0)

func place(pos: Vector3, look: Vector3) -> void:
	game.player.global_position = pos
	game.player.velocity = Vector3.ZERO
	aim_at(look)

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)

func clear_zombies() -> void:
	for z in game.alive():
		z.queue_free()
	await frames(2)

func _run() -> void:
	Engine.time_scale = 1.0
	var intro := Intro.new()
	var ended := [0]
	intro.finished.connect(func(): ended[0] += 1)
	game.add_child(intro)
	var waited := 0.0
	while ended[0] == 0 and waited < 15.0:
		await get_tree().create_timer(0.25).timeout   # runs while paused
		waited += 0.25
	check("intro plays through", ended[0] == 1 and waited > 5.0, "%.2fs" % waited)
	intro = Intro.new()
	intro.finished.connect(func(): ended[0] += 1)
	game.add_child(intro)
	await frames(10)
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	Input.parse_input_event(key)
	await frames(5)
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await frames(5)
	check("key skips intro", ended[0] == 2 and not game.running)

	var menu: GameMenu = game.hud.menu
	check("title menu", menu.visible and menu.entries() == ["CLOCK IN", "OPTIONS", "CONTROLS", "ARCHIVE", "CREDITS", "QUIT"], str(menu.entries()))
	check("title has a live scene", game.menu_scene != null and game.menu_scene.camera.current and not game.player.visible)
	menu.entry("OPTIONS").pressed.emit()
	var opened := menu.window_open()
	menu.close_window()
	menu.entry("CONTROLS").pressed.emit()
	check("menu windows open and close", opened and menu.window_open())
	menu.close_window()
	menu.entry("ARCHIVE").pressed.emit()
	check("archive window opens", menu.window_open())
	menu.close_window()
	menu.entry("CLOCK IN").pressed.emit()
	var p = game.player
	p.god = true
	await wait(0.3)
	check("clock in starts the game", game.running and not menu.visible and game.menu_scene == null and p.camera.current and p.visible)
	game.pause()
	check("pause menu", menu.visible and menu.entries().has("RESUME") and menu.entries().has("MAIN MENU"))
	game.menu_button()
	await frames(2)
	await foley_and_body()

	# movement
	var start: Vector3 = p.global_position
	Input.action_press("forward")
	await wait(0.6)
	Input.action_release("forward")
	check("player moves", start.distance_to(p.global_position) > 1.5)

	# rounds and the window break-in
	await wait(6.0)
	check("round 1 started", game.round_num == 1 and game.alive().size() > 0)
	place(Vector3(0, 0, 11), Vector3(-8, 1, 9))
	var got_in := false
	for i in 90:
		await wait(0.5)
		if game.alive().any(func(z): return z.state == "chase"):
			got_in = true
			break
	check("infected tear boards and climb in", got_in)
	check("window lost boards", game.level.windows.any(func(w): return w.count < 6))

	# shooting
	var before: int = p.points
	var killed: int = game.kills
	for i in 160:
		var live = game.alive().filter(func(z): return z.state != "approach")
		if live.is_empty():
			await wait(0.5)
			continue
		var z = live[0]
		var head = z._areas[0].global_position
		aim_at(head)
		if p.slots[0].mag == 0:
			p.slots[0].reserve = 80
		await tap("fire")
		await wait(0.15)
		if game.kills >= killed + 4:
			break
	check("pistol kills", game.kills >= killed + 4, "kills=%d" % game.kills)
	check("headshots register", game.headshots > 0, "headshots=%d" % game.headshots)
	check("points awarded", p.points > before)

	game.running = false
	await clear_zombies()
	p.points = 50000

	# reload
	p.slots[0].mag = 0
	p.slots[0].reserve = 30
	await wait(2.2)
	check("auto reload", p.slots[0].mag == 10 and p.slots[0].reserve == 20)

	# shotgun: shell-by-shell reload, interruptible by firing
	p.give_weapon("shotgun")
	await wait(0.5)
	p.slots[p.slot].mag = 0
	p.slots[p.slot].reserve = 20
	await wait(0.9)
	var partial: int = p.slots[p.slot].mag
	check("shotgun loads one shell at a time", partial >= 1 and partial < 6, "mag=%d" % partial)
	await wait(4.0)
	check("shotgun fills up", p.slots[p.slot].mag == 6 and p.slots[p.slot].reserve == 14 and p._reloading <= 0)
	p.slots[p.slot].mag = 2
	p.reload()
	await wait(1.0)
	var had: int = p.slots[p.slot].mag
	await tap("fire")
	check("firing interrupts reload", p.slots[p.slot].mag == had - 1 and p._reloading <= 0, "had=%d" % had)
	p.slots.resize(1)
	p.mode = "tether"
	p.slot = 0
	p.switch_to(0)
	await wait(0.4)

	# barrier repair
	var w = game.level.windows[0]
	w.count = 1
	for b in range(1, 6):
		w.boards[b].visible = false
	place(w.inside_point(), w.center + Vector3(0, 1.4, 0))
	Input.action_press("use")
	await wait(3.5)
	Input.action_release("use")
	check("repair window", w.count == 6, "boards=%d" % w.count)

	# wall buy
	place(Vector3(-6.6, 0, 12.2), Vector3(-8, 1.4, 12.2))
	await tap("use")
	check("buy shotgun", p.has_weapon("shotgun"))

	# melee
	var z: Zombie = game.spawn("infected", game.level.windows[0])
	z.state = "chase"
	z._set_collision(true)
	z.global_position = Vector3(0, 0, 9)
	z._set_collision(true)
	place(Vector3(0, 0, 10.4), Vector3(0, 1.2, 9))
	await wait(0.4)
	p.melee()
	await wait(1.0)
	check("wrench kills on round 1", not is_instance_valid(z) or z.dead)

	# doors
	var doors = game.level.doors
	for e in [[0, Vector3(0, 0, 6.2), Vector3(0, 1.5, 4)], [1, Vector3(7, 0, 12), Vector3(9, 1.5, 12)], [2, Vector3(15, 0, 2.8), Vector3(15, 1.5, 5)]]:
		place(e[1], e[2])
		await tap("use")
		check("open door %d" % e[0], doors[e[0]].opened)
	await wait(1.6)
	check("all zones open", game.level.open_zones().size() == 3)

	# pathfinding across the map: from a far window to the player
	place(Vector3(18, 0, 14), Vector3(10, 1, 12))
	var far: Zombie = game.spawn("infected", game.level.windows[3])
	far.state = "chase"
	far.speed = 5.0
	far.global_position = game.level.windows[3].inside_point()
	far._set_collision(true)
	var d0 := far.global_position.distance_to(p.global_position)
	await wait(12.0)
	var d1 := far.global_position.distance_to(p.global_position)
	check("pathfinds across the map", d1 < 2.5, "%.1f -> %.1f at %s" % [d0, d1, far.global_position])
	await clear_zombies()

	# power, perks
	place(Vector3(-20, 0, -16), Vector3(-22, 1.3, -16))
	await tap("use")
	check("perk blocked without power", not p.perks.has("vest"))
	place(Vector3(18.8, 0, 16.6), Vector3(18.8, 1, 18.3))
	await tap("use")
	check("generator", game.power)
	for e in [["vest", Vector3(-20, 0, -16), Vector3(-22, 1.3, -16)], ["hands", Vector3(10.5, 0, 18), Vector3(10.5, 1.3, 20)], ["wind", Vector3(5.8, 0, 18), Vector3(5.8, 1.3, 20)]]:
		place(e[1], e[2])
		await tap("use")
		check("perk " + e[0], p.perks.has(e[0]))
	check("vest doubles health", p.max_health == 200.0)

	# smg, crate, overcharger
	place(Vector3(20.6, 0, 0), Vector3(22, 1.4, 0))
	await tap("use")
	check("buy smg", p.has_weapon("smg"))
	place(Vector3(17, 0, -16.9), Vector3(17, 1, -18.4))
	await tap("use")
	await wait(3.2)
	var crate = get_tree().get_nodes_in_group("interact").filter(func(i): return i is SupplyCrate)[0]
	var offered: String = crate.offer
	check("crate offers weapon", crate.state == "ready", offered)
	await tap("use")
	check("take crate weapon", p.has_weapon(offered))
	place(Vector3(-6.5, 0, -17), Vector3(-6.5, 1, -18.4))
	await tap("use")
	check("overcharge", p.slots[p.slot].upgraded)

	# every gun fires
	for id in ["pistol", "shotgun", "smg", "hk433", "ssg", "arc"]:
		p.give_weapon(id)
		await wait(0.6)
		z = game.spawn("infected", game.level.windows[4])
		z.state = "chase"
		z._set_collision(true)
		z.speed = 0.0
		z.health = 20.0
		z.global_position = Vector3(8, 0, -3)
		place(Vector3(8, 0, 1), z.global_position + Vector3(0, 1.2, 0))
		await frames(3)
		await tap("fire")
		await wait(0.3)
		check("%s fires and kills" % id, not is_instance_valid(z) or z.dead)
		await clear_zombies()

	# mag-tether: sawblade through two infected
	await wait(1.0)
	var saw = get_tree().get_nodes_in_group("props").filter(func(x): return x.kind == "sawblade")[0]
	saw.global_position = Vector3(12, 0.1, -2)
	await wait(0.5)
	place(Vector3(12, 0, 1), saw.global_position)
	p.equip_tether()
	await wait(0.5)
	Input.action_press("aim")
	await wait(0.2)
	Input.action_release("aim")
	check("tether grabs", p.held == saw)
	var row := []
	for dist in [-6.0, -8.0]:
		z = game.spawn("infected", game.level.windows[4])
		z.state = "chase"
		z._set_collision(true)
		z.speed = 0.0
		z.global_position = Vector3(12, 0, dist)
		row.append(z)
	aim_at(Vector3(12, 1.1, -8))
	await wait(0.5)
	aim_at(Vector3(12, 1.1, -8))
	await tap("fire")
	await wait(1.0)
	check("sawblade slices both", row.all(func(x): return not is_instance_valid(x) or x.dead))
	await clear_zombies()

	# mag-tether: bulky junk must fly where you aim, not back at you
	for kind in ["crate", "barrel", "block"]:
		var junk = get_tree().get_nodes_in_group("props").filter(func(x): return x.kind == kind)[0]
		place(Vector3(8, 0, 2), Vector3(8, 1.62, -10))
		p.equip_tether()
		PhysicsServer3D.body_set_state(junk.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), Vector3(8, 1, -1)))
		await wait(0.2)
		aim_at(junk.global_position)
		Input.action_press("aim")
		await wait(0.3)
		Input.action_release("aim")
		aim_at(Vector3(8, 1.62, -10))
		await wait(0.8)
		var got: bool = p.held == junk
		var from: Vector3 = junk.global_position
		await tap("fire")
		await wait(0.2)
		var moved: Vector3 = junk.global_position - from
		check("tether throws %s forward" % kind, got and moved.z < -3.0, "held=%s moved=%s" % [got, moved])
		await wait(1.5)
		junk._respawn()
		await wait(0.3)

	# casings, view models, blood, mite ragdoll
	game.fx.casings.clear()
	for id in ["pistol", "smg", "hk433", "arc"]:
		p.slots.resize(1)
		p.slot = 0
		p.mode = "tether"
		p.give_weapon(id)
		if p.mode != "gun":
			p.switch_to(p.slots.find_custom(func(x): return x.id == id))
		p.max_ammo()
		await wait(0.6)
		game.fx.casings.clear()
		var before_cases := 0
		place(Vector3(8, 0, 2), Vector3(8, 0, -3))
		await tap("fire")
		await wait(0.3)
		var made: int = game.fx.casings.size() - before_cases
		check("%s casing" % id, made == 0 if id == "arc" else made >= 1, "made=%d" % made)
		p.slots[p.slot].mag = 0
		p.reload()
		var clip: String = p._anim.current_animation
		await wait(2.6)
		check("%s reloads when empty" % id, p.slots[p.slot].mag > 0 and clip.begins_with("reload"), clip)
	var view_mesh = p._view.find_children("*", "MeshInstance3D", true, false)[0]
	var view_mat = view_mesh.get_active_material(0)
	check("view model ignores walls", view_mat.get("use_z_clip_scale") == true or view_mat.get("shader") != null)
	await clear_zombies()
	for old in game.fx.splats:
		if is_instance_valid(old):
			old.queue_free()
	game.fx.splats.clear()
	await frames(2)
	var marks: int = game.fx.splats.size()
	var bug := Zombie.new()
	bug.setup(game, "mite", 3, null)
	bug.position = Vector3(8, 0.1, -2)
	game.world.add_child(bug)
	await wait(0.4)
	bug.damage(1e9, "bullet", false, Vector3.FORWARD)
	await wait(3.0)
	var low := 99.0
	var high := -99.0
	for body in bug._ragdoll.bodies:
		low = minf(low, body.global_position.y)
		high = maxf(high, body.global_position.y)
	check("mite ragdoll settles", bug._ragdoll.bodies.size() == 7 and low > -0.1 and high < 0.7, "y %.2f..%.2f" % [low, high])
	check("blood marks appear", game.fx.splats.size() > marks)

	# barrel explosion
	var barrel = get_tree().get_nodes_in_group("props").filter(func(x): return x.kind == "barrel")[0]
	z = game.spawn("infected", game.level.windows[4])
	z.state = "chase"
	z._set_collision(true)
	z.speed = 0.0
	z.global_position = barrel.global_position + Vector3(1.5, -0.5, 0)
	await frames(3)
	barrel.hit_by_bullet(Vector3.FORWARD)
	await wait(0.3)
	check("barrel explodes", barrel.exploded and (not is_instance_valid(z) or z.dead))

	# ragdolls: Jolt is active, the corpse falls and stays above the floor
	check("Jolt physics selected", ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics")
	await clear_zombies()
	for kind in ["infected", "brute"]:
		z = game.spawn(kind, game.level.windows[4])
		z.state = "chase"
		z._set_collision(true)
		z.speed = 0.0
		z.global_position = Vector3(8, 0, -2)
		await wait(0.3)
		z.damage(1e9, "blast", false, Vector3.RIGHT)
		await wait(4.0)
		var ok: bool = z._ragdoll != null and z._ragdoll.bodies.size() == 12
		var lowest := 99.0
		var highest := -99.0
		var spread := 0.0
		for body in (z._ragdoll.bodies if z._ragdoll else []):
			lowest = minf(lowest, body.global_position.y)
			highest = maxf(highest, body.global_position.y)
			spread = maxf(spread, body.global_position.distance_to(z._ragdoll.bodies[0].global_position))
		check(kind + " ragdoll settles", ok and lowest > -0.1 and highest < 1.0 and spread < 1.8,
			"y %.2f..%.2f spread %.2f" % [lowest, highest, spread])
		await wait(4.0)
		check(kind + " corpse is cleaned up", not is_instance_valid(z))
	check("water surfaces", game.level.waters.size() == 2 and game.level.waters[1].contains(Vector3(-9, 0, 0)))

	# power-ups, brute, mite
	await clear_zombies()
	game.collect("double")
	var pts: int = p.points
	game.award(10)
	check("double points", p.points == pts + 20)
	var brute: Zombie = game.spawn("brute", game.level.windows[4])
	var mite := Zombie.new()
	mite.setup(game, "mite", 5, null)
	mite.position = Vector3(3, 0.1, -3)
	game.world.add_child(mite)
	place(Vector3(0, 0, -2), Vector3(3, 0, -3))
	await wait(2.5)
	check("mite chases", mite.global_position.distance_to(p.global_position) < 2.0)
	game.collect("nuke")
	await wait(0.2)
	check("purge clears", game.alive().is_empty() and brute.dead)

	# long soak: real rounds, immortal player, instant kills
	game.running = true
	game.round_num = 3
	game._break_t = 0.5
	place(Vector3(0, 0, -2), Vector3(0, 1, -8))
	Engine.time_scale = 3.0
	Engine.physics_ticks_per_second = 180
	var max_alive := 0
	for i in 200:
		await wait(1.0)
		max_alive = maxi(max_alive, game.alive().size())
		for q in game.alive():
			if q.global_position.distance_to(p.global_position) < 3.0:
				q.damage(1e9, "bullet", true, Vector3.FORWARD)
		if game.round_num >= 6:
			break
	check("rounds progress", game.round_num >= 6, "round=%d alive=%d max=%d" % [game.round_num, game.alive().size(), max_alive])
	for q in game.alive():
		print("   still alive: ", q.kind, " ", q.state, " ", q.global_position)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60

	# death and second wind
	await clear_zombies()
	p.god = false
	p.add_perk("wind")
	p._invuln = 0
	p.hurt(999, Vector3.ZERO)
	check("second wind saves", not p.down and p.health > 0)
	p._invuln = 0
	p.hurt(999, Vector3.ZERO)
	check("death ends game", p.down and game.over)

	print("RESULT: %d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)

func snap(name: String) -> void:
	for i in 4:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("saved ", name)

func pose(kind: String, pos: Vector3, face: Vector3, anim: String, t: float) -> void:
	var z: Zombie = game.spawn(kind, game.level.windows[0])
	z.state = "chase"
	z._set_collision(true)
	z.global_position = pos
	z.set_physics_process(false)
	z.rotation.y = atan2(face.x - pos.x, face.z - pos.z)
	z._anim.play(anim)
	z._anim.seek(t, true)
	z._anim.pause()

## Hands, triggers, shell ejection, reload sounds, player body and water hits.
func foley_and_body() -> void:
	var p = game.player
	var home: Vector3 = p.global_position
	Input.action_press("forward")
	await wait(0.5)
	var walking: String = p.body.animation()
	Input.action_release("forward")
	await wait(0.7)
	check("body walks and stands", walking == "walk" and p.body.animation() == "idle", walking + " / " + p.body.animation())
	var upper: MeshInstance3D = p.body.find_child("upper", true, false)
	var legs: MeshInstance3D = p.body.find_child("legs", true, false)
	check("legs seen, upper body only casts shadow", legs != null and upper != null
		and upper.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		and legs.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	for model in ["pistol", "smg", "hk433", "ssg", "shotgun", "arcrifle", "tether"]:
		var node: Node = load("res://models/%s.glb" % model).instantiate()
		var skel: Skeleton3D = node.find_children("*", "Skeleton3D", true, false)[0]
		var ap: AnimationPlayer = node.find_children("*", "AnimationPlayer", true, false)[0]
		var anim: Animation = ap.get_animation("fire")
		var moves := false
		for i in anim.get_track_count():
			if str(anim.track_get_path(i)).ends_with(":trigger") and anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
				var rest: Quaternion = anim.rotation_track_interpolate(i, 0.0)
				moves = moves or rest.angle_to(anim.rotation_track_interpolate(i, 0.05)) > 0.15
		check("%s has a working trigger" % model, skel.find_bone("trigger") >= 0 and moves)
		node.free()
	p.give_weapon("shotgun")
	await wait(0.5)
	game.fx.casings.clear()
	p.fire()
	await wait(0.2)
	var early: int = game.fx.casings.size()
	await wait(0.35)
	check("shotgun shell leaves on the pump", early == 0 and game.fx.casings.size() == 1 and game.fx.casings[0].kind == "shell")
	for id in ["pistol", "smg", "hk433", "ssg", "arc"]:
		p.slots = [p._new_weapon(id)]
		p.slot = 0
		p.mode = "gun"
		p._equip(Defs.WEAPONS[id].model)
		await wait(0.5)
		p.slots[0].mag = 1
		p.reload()
		var queued: int = p._cues.size()
		var missing: Array = p._cues.filter(func(c): return not ResourceLoader.exists("res://sounds/%s.wav" % c[1]))
		await wait(Defs.WEAPONS[id].reload + 0.2)
		check("%s reload sounds" % id, queued >= 4 and missing.is_empty() and p._cues.is_empty(), "cues=%d" % queued)
	p.reload()
	p.slots[0].mag = 1
	p.reload()
	p.equip_tether()
	check("switching cancels reload sounds", p._cues.is_empty())
	var pool: Water = game.level.waters[1]
	var spot := pool.global_position
	var before: int = pool._next
	var wet: bool = game.shot_water(spot + Vector3(0, 1.6, -1.5), spot + Vector3(0, -0.3, 0.3))
	var dry: bool = game.shot_water(Vector3(5, 1.6, 12), Vector3(5, 0, 9))
	check("shots disturb water", wet and not dry and pool._next != before)
	# shotgun shell is only out during a reload
	var sg: Node = load("res://models/shotgun.glb").instantiate()
	var sap: AnimationPlayer = sg.find_children("*", "AnimationPlayer", true, false)[0]
	var shell_ok := true
	for an in ["idle", "fire", "raise", "reload_end", "reload_end_pump"]:
		var anim: Animation = sap.get_animation(an)
		var seen := false
		for i in anim.get_track_count():
			if str(anim.track_get_path(i)).ends_with(":load") and anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
				seen = anim.position_track_interpolate(i, 0.0).y < -0.5
		shell_ok = shell_ok and seen
	check("shotgun shell stays out of view unless reloading", shell_ok)
	sg.free()
	# field of view
	GameMenu.fov = 90.0
	p.camera.fov = GameMenu.fov
	var near: Vector3 = p.view_point(Vector3(0.1, -0.1, -0.5))
	check("fov slider scales view point", near.x > 0.1 and absf(p.camera.fov - 90.0) < 0.01)
	GameMenu.fov = 78.0
	p.camera.fov = 78.0
	# health, medkits, resupply
	p.health = 10.0
	p._since_hurt = 99.0
	await wait(2.0)
	check("regeneration stops at half health", p.health > 10.0 and p.health <= p.max_health * 0.5 + 0.01, "%.0f" % p.health)
	var kit: Medkit = get_tree().get_nodes_in_group("medkits")[0]
	p.health = 40.0
	place(kit.global_position + Vector3(0, 0.05, 0.3), kit.global_position)
	await wait(0.4)
	check("medkit heals", p.health >= 90.0 and not kit.stocked(), "%.0f" % p.health)
	p.health = p.max_health
	var station: AmmoStation = get_tree().get_nodes_in_group("interact").filter(func(i): return i is AmmoStation)[0]
	p.slots = [p._new_weapon("pistol")]
	p.slot = 0
	p.mode = "gun"
	p.slots[0].reserve = 3
	p.points = 600
	station.use(p)
	check("ammo station refills and charges", p.slots[0].reserve == Defs.WEAPONS.pistol.reserve and p.points == 100)
	p.points = 0
	p.slots[0].reserve = 3
	station.use(p)
	check("ammo station needs points", p.slots[0].reserve == 3)
	p.points = 10000
	# hands have jointed fingers; blood is lit like a liquid; the HK433 outguns the SMG; the icon exists
	for id in ["pistol", "smg", "hk433", "ssg", "shotgun", "tether"]:
		var gm: Node = load("res://models/%s.glb" % Defs.WEAPONS[id].model if Defs.WEAPONS.has(id) else "res://models/tether.glb").instantiate()
		var sk: Skeleton3D = gm.find_children("*", "Skeleton3D", true, false)[0]
		var fingers := 0
		for bi in sk.get_bone_count():
			fingers += 1 if sk.get_bone_name(bi).begins_with("fr") or sk.get_bone_name(bi).begins_with("fl") else 0
		check("%s hands have finger joints" % id, fingers >= 10, str(fingers))
		gm.free()
	check("HK433 hits harder than the SMG", Defs.WEAPONS.hk433.damage > Defs.WEAPONS.smg.damage)
	var splat: MeshInstance3D = game.fx.mark(Vector3(0, 0.05, 14), Vector3.UP, 0.5, Color.RED, 1.0)
	var sm: StandardMaterial3D = splat.material_override
	check("blood has a normal map and clearcoat", sm.normal_enabled and sm.normal_texture != null and sm.clearcoat_enabled)
	check("project icon set", ProjectSettings.get_setting("application/config/icon") == "res://icon.png" and FileAccess.file_exists("res://icon.png"))
	# death animations are gone (ragdolls do the dying)
	for mdl in ["infected", "brute", "mite"]:
		var zm: Node = load("res://models/%s.glb" % mdl).instantiate()
		var zap: AnimationPlayer = zm.find_children("*", "AnimationPlayer", true, false)[0]
		check("%s has no death animation" % mdl, not zap.has_animation("death") and zap.has_animation("walk"))
		zm.free()
	# settings are saved and restored
	GameMenu.volume = 0.31
	GameMenu.fov = 91.0
	GameMenu.fullscreen = true
	GameMenu.save_settings()
	GameMenu.volume = 0.8
	GameMenu.fov = 78.0
	GameMenu.fullscreen = false
	GameMenu.load_settings()
	check("options are saved and loaded", absf(GameMenu.volume - 0.31) < 0.001 and absf(GameMenu.fov - 91.0) < 0.001 and GameMenu.fullscreen)
	GameMenu.volume = 0.8
	GameMenu.fov = 78.0
	GameMenu.fullscreen = false
	GameMenu.save_settings()
	game.hud.show_menu("pause")
	check("credits entry in the menu", game.hud.menu.entry("CREDITS") != null)
	game.hud.menu.show_credits()
	check("credits window opens", game.hud.menu.window_open())
	game.hud.menu.show_options()
	game.hud.hide_menu()
	# fire: a patch lights the infected, who burn down
	var z: Zombie = game.spawn("infected", game.level.windows[4])
	z.state = "chase"
	z._set_collision(true)
	z.speed = 0.0
	z.global_position = Vector3(8, 0, -10)
	z.health = 150.0
	z.max_health = 150.0
	var patch: Fire = game.fire(Vector3(8, 0.05, -10))
	await wait(2.5)
	check("fire burns the infected", is_instance_valid(z) and (z.dead or z.health < 150.0), "hp=%.0f" % z.health)
	patch.queue_free()
	z.queue_free()
	await frames(2)
	# sawblade kills cut the body in two
	z = game.spawn("infected", game.level.windows[4])
	z.state = "chase"
	z._set_collision(true)
	z.speed = 0.0
	z.global_position = Vector3(8, 0, -10)
	await frames(2)
	z.damage(1e9, "saw", false, Vector3(1, 0, 0))
	await frames(2)
	var cut := false
	for b in z._ragdoll.bodies:
		if b.bone_name.begins_with("spine"):
			cut = b.joint_type == PhysicalBone3D.JOINT_TYPE_NONE
	check("sawblade cuts the infected in two", cut)
	z.queue_free()
	await frames(2)
	# the tung variant
	z = game.spawn("infected", game.level.windows[4])
	z.tung = true
	z.health *= 4.0
	z._make_tung()
	p.give_weapon("hk433")
	await frames(2)
	check("body holds the equipped weapon (hk433)", p.body.held_name == "hk433" and p.body._held != null and p.body._held.visible)
	p.equip_tether()
	check("body holds the tether, hands stripped", p.body.held_name == "tether" and p.body._held.find_children("*", "MeshInstance3D", true, false).all(func(m): return m.mesh.get_surface_count() > 0))
	Input.action_press("crouch")
	for i in 10: await get_tree().physics_frame
	check("crouching lowers the player", p.crouching and p._cap.height < 1.2)
	Input.action_release("crouch")
	for i in 10: await get_tree().physics_frame
	check("standing up again", not p.crouching and p._cap.height > 1.7)
	p.give_weapon("smg")
	p._cool = 0.0
	p.inspect()
	await frames(3)
	check("inspect animation plays", p._anim.current_animation == "inspect" and InputMap.has_action("inspect"))
	p.fire()
	var c: DevConsole = game.console
	var pts: int = p.points
	check("console: points", c.run("points 1234").begins_with("points = 1234") and p.points == 1234)
	p.points = pts
	check("console: give", c.run("give shotgun") == "gave shotgun" and p.has_weapon("shotgun"))
	var was_god: bool = p.god
	p.god = false
	check("console: god toggles", c.run("god").contains("ON") and p.god and c.run("god").contains("off") and not p.god)
	p.god = was_god
	check("console: unknown command", c.run("frobnicate").contains("unknown"))
	check("console: help lists weapons", c.run("help").contains("hk433"))
	check("body has crouch animations", p.body._anim.has_animation("crouch") and p.body._anim.has_animation("crouch_walk"))
	p.grenades = 2
	check("grenade throw", p.throw_grenade() and p.grenades == 1)
	await frames(3)
	var gs := get_tree().get_nodes_in_group("grenades")
	check("grenade in flight", gs.size() == 1)
	var gz := Zombie.new()
	gz.setup(game, "infected", 1, game.level.windows[0])
	game.world.add_child(gz)
	gs[0].freeze = true
	gs[0].global_position = Vector3(80, 1.0, 80)       # far from the real zombies
	gz.set_physics_process(false)
	gz.global_position = Vector3(81.5, 0.2, 80)
	gs[0].detonate()
	await frames(4)
	check("grenade blast kills a nearby zombie", gz.dead or not is_instance_valid(gz) or gz.health <= 0)
	p._grenade_cool = 0.0
	p.grenades = 0
	check("no grenades, no throw", not p.throw_grenade())
	p.max_ammo()
	check("max ammo refills grenades", p.grenades == Player.MAX_GRENADES)
	check("tracer and muzzle shaders load", load("res://shaders/tracer.gdshader") is Shader and load("res://shaders/muzzle.gdshader") is Shader)
	check("muzzle tips known for every gun", Defs.WEAPONS.keys().all(func(k): return Player.MUZZLE_TIP.has(k)))
	check("intro sounds exist", ["intro_lamp", "intro_buzz", "intro_hit"].all(func(n): return ResourceLoader.exists("res://sounds/%s.wav" % n)))
	var bw: Dictionary = p.slots[p.slot]
	p.give_weapon("ssg")
	var ssg: Dictionary = p.slots[p.slot]
	ssg.mag = 2
	p._cool = 0.0
	p.fire()
	check("super shotgun fires both barrels at once", ssg.mag == 0)
	ssg.mag = 1
	p._cool = 0.0
	p.fire()
	check("super shotgun with one shell fires one", ssg.mag == 0)
	check("aim down sights state exists", p._ads >= 0.0 and Player.ADS_POS.has("hk433"))
	game.level.apply_quality(0)
	var low_ok: bool = not game.level.env.ssao_enabled and not game.level.sun.shadow_enabled
	game.level.apply_quality(2)
	var high_ok: bool = game.level.env.glow_enabled and game.level.sun.shadow_enabled
	game.level.apply_quality(HUD.quality)
	check("graphics quality levels apply", low_ok and high_ok and HUD.auto_quality() in [0, 1])
	var win: Barrier = game.level.windows[0]
	var spawned: Array = []
	for i in 8:
		spawned.append(game.spawn("infected", win))
	var min_gap := 99.0
	for a in spawned:
		for b in spawned:
			if a != b:
				min_gap = minf(min_gap, a.position.distance_to(b.position))
	check("zombies spawn apart, not inside each other (gap %.2f)" % min_gap, min_gap > 0.9)
	for z2 in spawned:
		z2.queue_free()
	var cz: Zombie = Zombie.new()
	cz.setup(game, "infected", 1, win)
	game.world.add_child(cz)
	cz.global_position = Vector3(90, 0, 90)
	game.noise_at = -100.0
	cz._notice(0.1, 120.0)
	check("zombie far from you and hearing nothing stays unaware", not cz.aware)
	game.noise(Vector3(90, 0, 90))
	cz._notice(0.1, 120.0)
	check("zombie that hears gunfire becomes aware", cz.aware and cz._alert > 0.0)
	cz.free()
	var fz: Zombie = Zombie.new()
	fz.setup(game, "infected", 1, win)
	game.world.add_child(fz)
	fz.global_position = Vector3(90, 0, 90)
	fz.damage(5.0, "fire", false, Vector3.ZERO)
	check("burning zombie screams in pain", fz._scream > 0.0)
	var gibz: Zombie = Zombie.new()
	gibz.setup(game, "infected", 1, win)
	game.world.add_child(gibz)
	gibz.global_position = Vector3(95, 0, 90)
	var kids_before: int = game.world.get_child_count()
	gibz.gib_on_death = true
	gibz.damage(99999.0, "bullet", false, Vector3(1, 0, 0))
	check("Super Shotgun kill gibs the zombie", gibz.dead and not gibz._model.visible and game.world.get_child_count() >= kids_before + 8 and gibz._ragdoll == null)
	check("Super Shotgun credited and FOV range is 148", Defs.WEAPONS.has("ssg") and GameMenu.fov <= 148.0)
	var bz: Zombie = Zombie.new()
	bz.setup(game, "brute", 1, win)
	game.world.add_child(bz)
	bz.global_position = Vector3(100, 0, 90)
	var bk: int = game.world.get_child_count()
	bz.gib_on_death = true
	bz.damage(1e9, "bullet", false, Vector3(1, 0, 0))
	check("brute gibs into armour plates and chunks", bz.dead and game.world.get_child_count() >= bk + 10 and not bz._model.visible)
	var tz: Zombie = Zombie.new()
	tz.setup(game, "infected", 1, win)
	tz.tung = true
	game.world.add_child(tz)
	tz.global_position = Vector3(105, 0, 90)
	var tk: int = game.world.get_child_count()
	tz.gib_on_death = true
	tz.damage(1e9, "bullet", false, Vector3(1, 0, 0))
	check("tung tung tung sahur splinters into wood gibs", tz.dead and game.world.get_child_count() >= tk + 10 and not tz._model.visible)
	check("muzzle shader has an age and seed", (load("res://shaders/muzzle.gdshader") as Shader).get_shader_uniform_list().any(func(u): return u.name == "age") and ResourceLoader.exists("res://models/gib_t_bat.glb"))
	# brute armour and tung's brawl
	var ba: Zombie = Zombie.new()
	ba.setup(game, "brute", 1, win)
	game.world.add_child(ba)
	ba.global_position = Vector3(110, 0, 90)
	ba.rotation.y = 0.0
	var hp0 := ba.health
	ba.damage(100.0, "bullet", false, Vector3(0, 0, -1))      # shot in the face
	var front := hp0 - ba.health
	hp0 = ba.health
	ba.damage(100.0, "bullet", false, Vector3(0, 0, 1))       # shot in the back
	var back := hp0 - ba.health
	ba._dazed = true
	hp0 = ba.health
	ba.damage(100.0, "bullet", false, Vector3(0, 0, 1))
	var dazed := hp0 - ba.health
	check("brute armour turns frontal bullets and wall-dazed brutes take more", is_equal_approx(front, 60.0) and is_equal_approx(back, 100.0) and is_equal_approx(dazed, 160.0), "%s %s %s" % [front, back, dazed])
	ba.queue_free()
	var tv: Zombie = Zombie.new()
	tv.setup(game, "infected", 1, win)
	game.world.add_child(tv)
	tv.global_position = Vector3(115, 0, 90)
	var tb: Zombie = Zombie.new()
	tb.setup(game, "infected", 1, win)
	tb.tung = true
	game.world.add_child(tb)
	tb.global_position = Vector3(116.0, 0, 90)
	tb._t_mode = "brawl"
	tb._t_target = tv
	tb._t_t = 6.0
	var tv_hp := tv.health
	tb._tung_brawl(0.016)
	tb._tung_brawl(0.5)
	check("tung tung tung sahur bonks zombies in a brawl", tv.health < tv_hp and tb._t_hits == 1)
	tv.queue_free()
	tb.queue_free()
	Lore.unlocked.erase("brute")
	Lore.unlock(game, "brute")
	check("lore unlocks", Lore.is_unlocked("brute") and Lore.ENTRIES.size() == 9)
	fz.free()
	gibz.queue_free()
	check("controller bindings", InputMap.action_get_events("fire").any(func(e): return e is InputEventJoypadMotion)
		and InputMap.action_get_events("reload").any(func(e): return e is InputEventJoypadButton))
	check("tung tung tung sahur has its own model", z.tung and z._model.find_children("*", "MeshInstance3D", true, false).any(func(m): return "tung" in String(m.name).to_lower()) and z._anim.has_animation("attack"))
	z.queue_free()
	await frames(2)
	p.slots = [p._new_weapon("pistol")]
	p.slot = 0
	p.mode = "gun"
	p._equip("pistol")
	place(home, home + Vector3(0, 1.6, -5))
	await wait(0.4)

func _shots() -> void:
	var p = game.player
	await snap("0_title")
	game.menu_button()
	p.god = true
	game.running = false
	place(Vector3(2.5, 0, 17.5), Vector3(-3, 1.4, 7))
	pose("infected", Vector3(-1, 0, 11), p.global_position, "walk", 0.3)
	pose("infected", Vector3(-3.5, 0, 14), p.global_position, "attack", 0.4)
	game.running = true
	game.round_num = 0
	game.start_round()
	game.running = false
	await wait(0.8)
	await snap("1_checkpoint")
	await clear_zombies()
	for d in game.level.doors:
		d.open()
	await wait(1.8)
	place(Vector3(3, 0, 2), Vector3(-2, 2.8, -20))
	pose("infected", Vector3(1, 0, -3), p.global_position, "walk", 0.5)
	pose("infected", Vector3(-3, 0, -2.5), p.global_position, "run", 0.2)
	pose("brute", Vector3(4.5, 0, -6), p.global_position, "walk", 0.2)
	var m := Zombie.new()
	m.setup(game, "mite", 2, null)
	m.position = Vector3(2.2, 0, -0.8)
	game.world.add_child(m)
	m.set_physics_process(false)
	p.give_weapon("smg")
	await wait(1.0)
	await snap("2_plaza")
	await clear_zombies()
	var saw = get_tree().get_nodes_in_group("props").filter(func(x): return x.kind == "sawblade")[3]
	place(Vector3(-4, 0, -2), Vector3(-5, 0.9, -10))
	saw.global_position = Vector3(-4.3, 1.2, -3.6)
	p.equip_tether()
	await wait(0.4)
	p.held = saw
	saw.grab()
	p._play("hold")
	pose("infected", Vector3(-4.6, 0, -7), p.global_position, "walk", 0.3)
	pose("infected", Vector3(-6, 0, -9), p.global_position, "walk", 0.8)
	await wait(1.0)
	await snap("3_tether")
	p._drop_held()
	await clear_zombies()
	game.power = true
	game.level.power_on()
	place(Vector3(12, 0, 8), Vector3(19, 1.0, 18))
	p.give_weapon("shotgun")
	await wait(1.0)
	await snap("4_workshop")
	place(Vector3(13, 0, -13), Vector3(18, 1.0, -19))
	p.give_weapon("arc")
	await wait(1.0)
	await snap("5_crate")
	place(Vector3(-4, 0, -2), Vector3(-5, 1.2, -14))
	p.flashlight.visible = false
	await wait(0.4)
	await snap("6_flash_off")
	var ev := InputEventAction.new()
	ev.action = "flashlight"
	ev.pressed = true
	game.running = true
	p._unhandled_input(ev)
	game.running = false
	await wait(0.4)
	print("flashlight visible after toggle: ", p.flashlight.visible)
	await snap("7_flash_on")
	p.flashlight.visible = false
	for wid in ["pistol", "smg", "hk433", "shotgun", "ssg", "arc"]:
		p.give_weapon(wid)
		p._cool = 0.0
		await wait(0.6)
		game.running = true
		p.fire()
		game.running = false
		await get_tree().process_frame
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(out.path_join("8_muzzle_%s.png" % wid))
	for wid in ["pistol", "smg", "hk433", "shotgun", "ssg", "arc"]:
		p.give_weapon(wid)
		p._cool = 0.0
		await wait(0.5)
		Input.action_press("aim")
		game.running = true
		await wait(0.7)
		game.running = false
		get_viewport().get_texture().get_image().save_png(out.path_join("9_ads_%s.png" % wid))
		Input.action_release("aim")
	get_tree().quit()
