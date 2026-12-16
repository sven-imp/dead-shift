class_name Zombie
extends CharacterBody3D
## An infected citizen, an armoured brute, or the parasite ("mite") that crawls out.

var game
var kind := "infected"
var health := 100.0
var max_health := 100.0
var speed := 1.3
var runner := false
var dead := false
var state := "approach"   # approach, tear, climb, chase
var barrier: Barrier
var _anim: AnimationPlayer
var _ragdoll: Ragdoll
var _model: Node3D
var _areas: Array = []
var _goal := Vector3.ZERO
var _path := PackedVector2Array()
var _repath := 0.0
var _timer := 0.0
var _attack := 0.0
var _swing := -1.0
var _groan := 0.0
var _climb_from := Vector3.ZERO
var _stuck := 0.0
var _last_pos := Vector3.ZERO
var tung := false          # a wooden joke of an infected that drums as it comes
var _beat := 0.0
var _burn := 0.0
var _scream := 0.0
var gib_on_death := false   # set by the Super Shotgun when it fires from close range
var _flames: Node3D
var aware := false          # has noticed the player (sight, sound or a bullet); until then it shambles
var _plea := randf_range(4.0, 9.0)   # countdown to the next time it fights the parasite
var _alert := 0.0           # the beat it takes to stop and stare when it notices you
var _inside_for := 0.0
var _sep := Vector3.ZERO
var _sep_t := 0.0

func setup(p_game, p_kind: String, round_num: int, p_barrier: Barrier) -> void:
	game = p_game
	kind = p_kind
	barrier = p_barrier
	var hp := Defs.zombie_health(round_num)
	match kind:
		"brute":
			health = hp * 7.0 + 600.0
			speed = 1.9
		"mite":
			health = 30.0 + round_num * 8.0
			speed = 3.9
			state = "chase"
		_:
			health = hp
			runner = randf() < clampf((round_num - 2) * 0.14, 0.0, 0.85)
			speed = randf_range(3.4, 4.3) if runner else randf_range(1.2, 1.7) + minf(round_num * 0.08, 0.6)
	if kind == "infected" and round_num >= 3 and randf() < 0.05:
		tung = true
		runner = false
		health *= 4.0
		speed = 2.6
	max_health = health

func _ready() -> void:
	add_to_group("zombies")
	floor_snap_length = 0.3
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = {"infected": 0.30, "brute": 0.48, "mite": 0.25}[kind]
	cap.height = {"infected": 1.7, "brute": 2.0, "mite": 0.5}[kind]
	cs.shape = cap
	cs.position.y = cap.height / 2
	add_child(cs)
	_model = PBR.spawn(kind)
	add_child(_model)
	_anim = _model.find_children("*", "AnimationPlayer", true, false)[0]
	for a in ["idle", "walk", "run"]:
		if _anim.has_animation(a):
			_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	if tung:
		_make_tung()
	_play_move()
	_desync()
	_hitboxes()
	collision_layer = Defs.L_ZOMBIE
	_set_collision(state == "chase")
	_groan = randf_range(0.5, 5.0)
	if barrier:
		_goal = barrier.outside_point()
	_play_move()

# Tung tung tung tung tung tung tung tung tung Sahur. This function is a joke and also a threat.
## Tung tung tung sahur: swaps the infected for its own Blender model (models/tung.glb): a log with a face,
## stick limbs and a bat, on the same skeleton so every animation carries over.
func _make_tung() -> void:
	if _model:
		remove_child(_model)
		_model.free()
	var had_boxes := not _areas.is_empty()
	_areas.clear()
	_model = PBR.spawn("tung")
	add_child(_model)
	if had_boxes:
		_hitboxes()          # the old ones went with the old skeleton
	_anim = _model.find_children("*", "AnimationPlayer", true, false)[0]
	for a in ["idle", "walk", "run"]:
		if _anim.has_animation(a):
			_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR

func _set_collision(on: bool) -> void:
	collision_mask = (Defs.L_WORLD | Defs.L_PLAYER | Defs.L_ZOMBIE | Defs.L_PROP) if on else 0

func center_height() -> float:
	return {"infected": 1.1, "brute": 1.35, "mite": 0.25}[kind]  # aim height

func _area(shape: Shape3D, pos: Vector3, parent: Node, head: bool) -> void:
	var a := Area3D.new()
	a.collision_layer = Defs.L_HITBOX
	a.collision_mask = 0
	a.monitoring = false
	a.set_meta("zombie", self)
	a.set_meta("head", head)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	a.add_child(cs)
	parent.add_child(a)
	a.position = pos
	_areas.append(a)

func _hitboxes() -> void:
	if kind == "mite":
		var s := SphereShape3D.new()
		s.radius = 0.34
		_area(s, Vector3(0, 0.22, 0), self, false)
		return
	var skel: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	var head_att := BoneAttachment3D.new()
	skel.add_child(head_att)
	head_att.bone_name = "head"
	var hs := SphereShape3D.new()
	hs.radius = 0.17
	_area(hs, Vector3(0, 0.12, 0), head_att, true)
	var body_att := BoneAttachment3D.new()
	skel.add_child(body_att)
	body_att.bone_name = "spine"
	var torso := CapsuleShape3D.new()
	torso.radius = 0.36 if kind == "brute" else 0.24
	torso.height = 0.78
	_area(torso, Vector3(0, 0.14, 0), body_att, false)
	var legs := CapsuleShape3D.new()
	legs.radius = 0.2
	legs.height = 0.95
	_area(legs, Vector3(0, 0.48, 0), self, false)

func _play_move() -> void:
	if kind == "mite":
		_anim.play("walk", 0.15, 1.6)
	elif runner:
		_anim.play("run", 0.2, speed / 3.6)
	else:
		_anim.play("walk", 0.2, clampf(speed / (1.9 if kind == "brute" else 1.25), 0.8, 1.7))
	_anim.speed_scale *= _pace

## Each infected keeps its own gait, so a crowd never shuffles in step.
var _pace := randf_range(0.88, 1.12)
func _desync() -> void:
	var clip := _anim.current_animation
	if clip != "":
		_anim.seek(randf() * _anim.get_animation(clip).length, true)

func _face(dir: Vector3, delta: float) -> void:
	if Vector2(dir.x, dir.z).length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 9.0))

# The zombie brain: walk toward the player, repeat. It has never needed a second step.
func _physics_process(delta: float) -> void:
	_scream -= delta
	if _burn > 0.0 and not dead:
		_burn -= delta
		damage(maxf(45.0, max_health * 0.07) * delta * (0.35 if kind == "brute" else 1.0), "fire", false, Vector3.ZERO)
		if _burn <= 0.0 and _flames:
			_flames.queue_free()
			_flames = null
		if dead:
			return
	if dead:
		return
	_groan -= delta
	if _groan <= 0:
		_groan = randf_range(3.5, 9.0)
		Sfx.play_at("mite" if kind == "mite" else "groan%d" % (randi() % 3), global_position + Vector3(0, 1, 0), -3.0, 0.7 if kind == "brute" else randf_range(0.85, 1.15))
	_attack = maxf(0.0, _attack - delta)
	if tung:
		_beat -= delta
		if _beat <= 0.0:
			_beat = 0.55
			Sfx.play_at("tung", global_position + Vector3(0, 1, 0), 2.0, randf_range(0.95, 1.05))
	match state:
		"approach": _approach(delta)
		"tear": _tear(delta)
		"climb": _climb(delta)
		"chase": _chase(delta)

## Push away from zombies standing too close, so nobody ends up inside anybody else.
func _separation(delta: float) -> Vector3:
	_sep_t -= delta
	if _sep_t <= 0.0:
		_sep_t = 0.1
		_sep = Vector3.ZERO
		for o in game.alive():
			if o == self or not is_instance_valid(o) or o.dead:
				continue
			var off: Vector3 = global_position - o.global_position
			off.y = 0
			var d := off.length()
			if d < 0.85:
				_sep += (off / maxf(d, 0.05) if d > 0.05 else Vector3(randf() - 0.5, 0, randf() - 0.5).normalized()) * (0.85 - d) / 0.85
	return _sep

## Notices the player by sight, by gunfire, or after a while inside: like a Half-Life 2 zombie, it
## stops and stares for a moment first.
func _notice(delta: float, dist: float) -> void:
	_inside_for += delta
	var heard: bool = (Time.get_ticks_msec() / 1000.0 - game.noise_at) < 4.0 and global_position.distance_to(game.noise_pos) < 48.0
	var seen: bool = dist < 26.0 and game.level.clear_line(global_position, game.player.global_position)
	if heard or seen or dist < 7.0 or _inside_for > 6.0:
		aware = true
		_alert = 0.45
		Sfx.play_at("groan%d" % (randi() % 3), global_position + Vector3(0, 1, 0), 1.0, randf_range(0.8, 0.95) * (0.85 if kind == "brute" else 1.0))

## The infected know. Now and then the person underneath fights the parasite for a moment: it stops, shakes,
## and begs through the groaning (a subtitle if you are close enough to hear it).
const PLEAS := ["I can't stop... it's in my head.", "Something is steering me. I can't make it let go.",
	"Please... it's using my hands.", "I'm still in here. Please.", "Run. I can't stop myself.",
	"It wants me to hurt you. Run.", "I can feel it moving in my skull.", "Kill me before it uses me."]
const BRUTE_PLEAS := ["It's wearing me like the armour.", "Stop... me... please.", "It made me strong. I didn't ask."]
func _fight_parasite(dist: float) -> void:
	_alert = 0.8
	Sfx.play_at("groan%d" % (randi() % 3), global_position + Vector3(0, 1, 0), 0.0, randf_range(0.7, 0.85))
	var now := Time.get_ticks_msec() / 1000.0
	if dist < 14.0 and now - game.plea_at > 9.0:
		game.plea_at = now
		var lines: Array = BRUTE_PLEAS if kind == "brute" else PLEAS
		game.hud.subtitle("%s: \"%s\"" % ["Armoured infected" if kind == "brute" else "Infected", lines[randi() % lines.size()]], 3.8)

func _approach(delta: float) -> void:
	var d := _goal - global_position
	d.y = 0
	if d.length() < 0.12:
		state = "tear"
		_timer = 0.9
		return
	_face(d, delta)
	var step := d.normalized() + _separation(delta) * 1.2
	global_position += step.normalized() * minf(speed * delta, d.length())

func _tear(delta: float) -> void:
	_face(barrier.inward, delta)
	if barrier.count <= 0:
		state = "climb"
		_timer = 0.0
		_climb_from = global_position
		_anim.play("climb", 0.1, 1.1 / 1.15)
		return
	_timer -= delta
	var sep := _separation(delta)
	if sep != Vector3.ZERO:
		global_position += Vector3(sep.x, 0, sep.z).limit_length(1.0) * 0.8 * delta     # shuffle along the window
	if _anim.current_animation != "attack":
		_anim.play("attack", 0.15, 0.7)
	# swipe at a player standing too close to the window
	_try_attack(delta, 1.9)
	if _timer <= 0:
		_timer = 0.7 if kind == "brute" else 1.4
		barrier.tear()
		_anim.stop()
		_anim.play("attack", 0.1, 0.7)

func _climb(delta: float) -> void:
	_timer += delta / 1.15
	var t := minf(_timer, 1.0)
	var p := _climb_from.lerp(barrier.inside_point(), t)
	p.y = sin(t * PI) * 0.55
	global_position = p
	_face(barrier.inward, delta)
	if t >= 1.0:
		global_position.y = 0.0
		state = "chase"
		_set_collision(true)
		_play_move()

func _try_attack(delta: float, reach: float) -> void:
	var player = game.player
	var to: Vector3 = player.global_position - global_position
	if _swing >= 0.0:
		_swing -= delta
		if _swing < 0.0 and to.length() < reach + 0.35 and not player.down:
			player.hurt({"infected": 34.0, "brute": 60.0, "mite": 12.0}[kind], global_position)
		return
	if to.length() < reach and absf(to.y) < 1.4 and _attack <= 0 and not player.down:
		_attack = 1.15 if kind != "mite" else 0.9
		_swing = 0.38
		_anim.stop()
		_anim.play("attack", 0.08, 1.1)
		Sfx.play_at("mite" if kind == "mite" else "zattack", global_position + Vector3(0, 1.2, 0), 0.0, randf_range(0.9, 1.1))

func _chase(delta: float) -> void:
	var player = game.player
	var to: Vector3 = player.global_position - global_position
	to.y = 0
	var reach := 1.9 if kind == "brute" else 1.4
	var dir := to.normalized()
	var dist := to.length()
	if not aware and kind != "mite":
		_notice(delta, dist)
		if not aware:
			_unaware(delta)
			return
	if kind != "mite":
		_plea -= delta
		if _plea <= 0.0:
			_plea = randf_range(7.0, 14.0)
			_fight_parasite(dist)
	if _alert > 0.0:
		_alert -= delta
		_face(to, delta)
		velocity = Vector3(0, velocity.y, 0)
		if _anim.current_animation != "idle" and _anim.has_animation("idle"):
			_anim.play("idle", 0.15)
		return
	_try_attack(delta, reach)
	_repath -= delta
	if _repath <= 0:
		_repath = randf_range(0.25, 0.45)
		if game.level.clear_line(global_position, player.global_position):
			_path = PackedVector2Array()
		else:
			_path = game.level.path(global_position, player.global_position)
			if _path.size() > 1:
				_path.remove_at(0)
	if _path.size() > 0:
		var next := Vector3(_path[0].x, global_position.y, _path[0].y)
		if next.distance_to(global_position) < 0.45:
			_path.remove_at(0)
		dir = (next - global_position).normalized()
	var move := speed
	if dist < reach * 0.65:
		move = 0.0
	if _swing >= 0.0:
		move *= 0.35
	dir = (dir + _separation(delta) * 0.8).normalized()
	_face(dir if move > 0 else to, delta)
	velocity.x = dir.x * move
	velocity.z = dir.z * move
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()
	for i in get_slide_collision_count():
		var c = get_slide_collision(i).get_collider()
		if c is PhysProp and not c.held:
			c.apply_central_impulse(dir * 40.0 * delta * (3.0 if kind == "brute" else 1.0))
	# unstick: sidestep if we wanted to move but did not
	_stuck += delta
	if _stuck > 1.0:
		if move > 0 and global_position.distance_to(_last_pos) < speed * 0.2:
			global_position += Vector3(-dir.z, 0, dir.x) * (0.25 if randf() < 0.5 else -0.25)
			_repath = 0.0
		_stuck = 0.0
		_last_pos = global_position
	if _swing < 0.0 and _anim.current_animation != "attack":
		var want := "run" if runner else "walk"
		if _anim.current_animation != want:
			_play_move()
	elif _swing < 0.0 and not _anim.is_playing():
		_play_move()

## Not noticed anyone yet: stand and sway, or shuffle toward a noise.
func _unaware(delta: float) -> void:
	var heard: bool = (Time.get_ticks_msec() / 1000.0 - game.noise_at) < 12.0
	var to: Vector3 = (game.noise_pos - global_position) if heard else Vector3.ZERO
	to.y = 0
	var move := 0.0
	if to.length() > 2.5:
		move = speed * 0.5
		_face(to, delta)
	velocity.x = to.normalized().x * move
	velocity.z = to.normalized().z * move
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()
	var want := "walk" if move > 0 else "idle"
	if _anim.has_animation(want) and _anim.current_animation != want:
		_anim.play(want, 0.2, 0.6 if move > 0 else 1.0)

## How hard the corpse is thrown, in metres per second.
func _push(source: String, headshot: bool, direction: Vector3) -> Vector3:
	var flat := Vector3(direction.x, 0, direction.z).normalized()
	var v: Vector3 = {"bullet": flat * 1.8, "arc": flat * 3.0 + Vector3(0, 1.5, 0), "melee": flat * 3.5 + Vector3(0, 1.0, 0),
		"tether": flat * 7.0 + Vector3(0, 2.0, 0), "saw": flat * 5.0 + Vector3(0, 1.0, 0), "fire": flat * 0.5, "blast": flat * 6.5 + Vector3(0, 5.0, 0),
		"nuke": Vector3(randf_range(-1, 1), 2.0, randf_range(-1, 1))}.get(source, flat)
	if headshot:
		v += flat * 1.0
	if kind == "mite":
		return v * 1.2 + Vector3(0, 2.5, 0)
	return v * (0.5 if kind == "brute" else 1.0)

## Burning hurts. Loud, high and repeated every second or so (the death sound sped up is a very good scream).
func _scream_in_pain() -> void:
	if _scream > 0.0:
		return
	_scream = randf_range(0.9, 1.5)
	var pos := global_position + Vector3(0, 1, 0)
	if kind == "mite":
		Sfx.play_at("mite", pos, 2.0, randf_range(1.5, 1.8))
		return
	var low := 0.8 if kind == "brute" else 1.0
	Sfx.play_at("zdie", pos, 3.0, randf_range(1.55, 1.8) * low)
	Sfx.play_at("groan%d" % (randi() % 3), pos, 0.0, randf_range(1.4, 1.6) * low)

## Set alight: burns for a few seconds after leaving the flames.
func ignite() -> void:
	if dead:
		return
	_burn = 3.5
	if _flames == null:
		_flames = Fire.flames(self, 1.0)
		_flames.position.y = 0.9 if kind != "mite" else 0.15

# Ouch, but for them. Headshots hurt extra because science.
## source: "bullet", "melee", "tether", "saw", "fire", "blast", "arc", "nuke"
func damage(amount: float, source: String, headshot: bool, direction: Vector3) -> void:
	if dead:
		return
	if headshot:
		amount *= 2.5
	if game.instakill > 0 and source != "nuke":
		amount = health + 1
	health -= amount
	aware = true
	if source == "fire" and health > 0.0:
		_scream_in_pain()
	if health <= 0:
		_die(source, headshot, direction)
	elif source in ["bullet", "arc"]:
		game.award(10)

func _die(source: String, headshot: bool, direction: Vector3) -> void:
	dead = true
	remove_from_group("zombies")
	collision_layer = 0
	collision_mask = 0
	for a in _areas:
		a.collision_layer = 0
	if source != "nuke":
		var points := 60
		if headshot:
			points = 100
		elif source == "melee":
			points = 130
		if kind == "brute":
			points = 500
		game.award(points)
	Sfx.play_at("mite" if kind == "mite" else "zdie", global_position + Vector3(0, 1, 0), 0.0, 0.7 if kind == "brute" else randf_range(0.9, 1.15))
	if gib_on_death and source != "nuke":
		_gib(direction)
		game.zombie_died(self, source, headshot)
		return
	_anim.pause()
	_ragdoll = Ragdoll.new()
	var struck := "body" if kind == "mite" else ("head" if headshot else "chest")
	_ragdoll.start(self, _model, _push(source, headshot, direction), struck, source == "saw")
	if _flames:
		_flames.queue_free()
	if source == "saw":
		var waist := global_position + Vector3(0, 1.0, 0)
		game.fx.blood(waist, direction, true)
		game.fx.blood(waist, -direction + Vector3(0, 0.4, 0), true)
		game.fx.pool(global_position, 2.6)
	if source != "nuke":
		game.fx.blood(global_position + Vector3(0, center_height() + (0.4 if headshot else 0.0), 0), direction, headshot or source == "blast")
		# once the body has come to rest, a pool spreads beneath it
		var doll := _ragdoll
		var size := {"infected": 1.9, "brute": 2.8, "mite": 1.0}[kind] as float
		var puddle := create_tween()
		puddle.tween_interval(1.3)
		puddle.tween_callback(func(): game.fx.pool(doll.bodies[0].global_position, size))
	game.zombie_died(self, source, headshot)
	# burn away into embers (shaders/dissolve.gdshader)
	var tw := create_tween()
	tw.tween_interval(6.0)
	var burning := []
	tw.tween_callback(func(): burning.append_array(PBR.make_dissolvable(_model)))
	tw.tween_method(func(v: float):
		for m in burning:
			m.set_shader_parameter("amount", v), 0.0, 1.0, 1.6)
	tw.tween_callback(queue_free)

## Super Shotgun kills at close range: the body bursts into the Blender gib models (torso, head, limbs, meat),
## with blood on everything nearby. Chunks bleed where they land.
const GIBS := [
	["gib_torso", Vector3(.36, .34, .2), 1.6], ["gib_head", Vector3(.24, .26, .24), 1.0],
	["gib_arm", Vector3(.1, .6, .1), 0.8], ["gib_arm", Vector3(.1, .6, .1), 0.8],
	["gib_leg", Vector3(.12, .8, .12), 1.2], ["gib_leg", Vector3(.12, .8, .12), 1.2],
	["gib_meat0", Vector3(.2, .18, .18), 0.4], ["gib_meat1", Vector3(.22, .2, .2), 0.4], ["gib_meat2", Vector3(.26, .24, .24), 0.5],
	["gib_meat0", Vector3(.2, .18, .18), 0.4], ["gib_meat2", Vector3(.26, .24, .24), 0.5]]
# the armoured brute: bigger meat, and bent plates of riot armour
const BRUTE_GIBS := [
	["gib_b_torso", Vector3(.52, .46, .22), 3.0], ["gib_b_head", Vector3(.3, .3, .3), 1.4],
	["gib_b_arm", Vector3(.2, .7, .2), 1.4], ["gib_b_arm", Vector3(.2, .7, .2), 1.4],
	["gib_b_leg", Vector3(.2, .9, .2), 1.8], ["gib_b_leg", Vector3(.2, .9, .2), 1.8],
	["gib_plate0", Vector3(.22, .17, .03), 0.7], ["gib_plate1", Vector3(.3, .23, .03), 0.8], ["gib_plate0", Vector3(.22, .17, .03), 0.7],
	["gib_meat1", Vector3(.22, .2, .2), 0.5], ["gib_meat2", Vector3(.26, .24, .24), 0.6], ["gib_meat0", Vector3(.2, .18, .18), 0.5]]
# Tung Tung Tung Sahur is wood all the way through: logs, sticks, the snapped bat and splinters
const TUNG_GIBS := [
	["gib_t_torso", Vector3(.38, .34, .38), 1.6], ["gib_t_torso", Vector3(.38, .34, .38), 1.2], ["gib_t_head", Vector3(.37, .27, .37), 1.0],
	["gib_t_arm", Vector3(.1, .5, .1), 0.5], ["gib_t_arm", Vector3(.1, .5, .1), 0.5],
	["gib_t_leg", Vector3(.12, .7, .12), 0.8], ["gib_t_leg", Vector3(.12, .7, .12), 0.8],
	["gib_t_bat", Vector3(.1, .6, .1), 0.7], ["gib_t_bat", Vector3(.1, .6, .1), 0.5],
	["gib_splinter0", Vector3(.06, .3, .06), 0.1], ["gib_splinter1", Vector3(.06, .34, .06), 0.1], ["gib_splinter0", Vector3(.06, .3, .06), 0.1]]

func _gib(direction: Vector3) -> void:
	_model.visible = false
	if _flames:
		_flames.queue_free()
	var origin := global_position + Vector3(0, center_height(), 0)
	var flat := Vector3(direction.x, 0, direction.z).normalized()
	if tung:
		game.fx.wood_chips(origin, direction)
		Sfx.play_at("board_break", origin, 3.0, 0.8)
		Sfx.play_at("tung", origin, 2.0, 0.6)
	else:
		game.fx.blood(origin, direction, true)
		game.fx.blood(origin, -direction + Vector3(0, 0.5, 0), true)
		game.fx.blood(origin + Vector3(0, 0.4, 0), Vector3.UP, true)
		game.fx.pool(global_position, 2.2 if kind != "brute" else 3.0)
		Sfx.play_at("hit", origin, 2.0, 0.6)
		Sfx.play_at("zdie", origin, 0.0, 0.55)
		if kind == "brute":
			Sfx.play_at("clank", origin, 2.0, 0.7)
	var scale_k := 0.5 if kind == "mite" else 1.0
	var chunks: Array[RigidBody3D] = []
	for g in (TUNG_GIBS if tung else (BRUTE_GIBS if kind == "brute" else GIBS)):
		if kind == "mite" and chunks.size() >= 3:
			break
		var rb := RigidBody3D.new()
		var vis := PBR.spawn(g[0])
		vis.scale = Vector3.ONE * scale_k * randf_range(0.9, 1.1)
		rb.add_child(vis)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = (g[1] as Vector3) * scale_k
		cs.shape = box
		rb.add_child(cs)
		rb.collision_layer = Defs.L_RAGDOLL
		rb.collision_mask = 1
		rb.mass = g[2]
		rb.physics_material_override = PhysicsMaterial.new()
		rb.physics_material_override.bounce = 0.15
		rb.physics_material_override.friction = 0.9
		rb.contact_monitor = true
		rb.max_contacts_reported = 1
		rb.position = origin + Vector3(randf_range(-0.25, 0.25), randf_range(-0.45, 0.35), randf_range(-0.25, 0.25))
		rb.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		game.world.add_child(rb)
		rb.linear_velocity = flat * randf_range(2.5, 7.0) + Vector3(randf_range(-2.5, 2.5), randf_range(2.5, 6.0), randf_range(-2.5, 2.5))
		rb.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
		var splat := [false]
		rb.body_entered.connect(func(_b):
			if splat[0] or not is_instance_valid(rb):
				return
			splat[0] = true
			if tung:
				game.fx.wood_chips(rb.global_position, Vector3.UP, false)
				Sfx.play_at("tung", rb.global_position, -10.0, randf_range(0.8, 1.2))
				return
			game.fx.blood(rb.global_position, Vector3.UP, false)
			game.fx.pool(rb.global_position + Vector3(0, -0.05, 0), 0.7 if g[2] > 1.0 else 0.4)
			Sfx.play_at("clank" if str(g[0]).begins_with("gib_plate") or str(g[0]).begins_with("gib_b_") else "hit", rb.global_position, -8.0, randf_range(0.5, 0.7)))
		chunks.append(rb)
	# the big pieces trail blood while they fly
	var drip := create_tween().set_loops(5)
	drip.tween_interval(0.12)
	drip.tween_callback(func():
		for rb in chunks:
			if not tung and is_instance_valid(rb) and rb.mass > 0.7 and rb.linear_velocity.length() > 2.0:
				game.fx.blood(rb.global_position, -rb.linear_velocity.normalized(), false))
	var tw := create_tween()
	tw.tween_interval(10.0)
	tw.tween_callback(func():
		for rb in chunks:
			if is_instance_valid(rb):
				rb.queue_free()
		queue_free())
