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
# the brute's own brain: it charges, and hurts itself on walls
var _b_state := ""          # "", windup, charge, stun
var _b_t := 0.0
var _b_cd := randf_range(2.5, 5.0)
var _b_dir := Vector3.FORWARD
var _b_hit := false
var _dazed := false         # slammed into a wall: soft for a moment
var _enraged := false
# Tung Tung Tung Sahur's brain: stay out of reach, drum, dodge, fake charges, and now and then bonk a zombie
var _t_mode := "taunt"      # taunt, bait, strike, retreat, brawl
var _t_t := randf_range(3.0, 6.0)
var _t_side := 1.0
var _t_flip := 3.0
var _t_line := randf_range(5.5, 8.0)
var _t_dodge := 0.0
var _t_dodge_cd := 0.0
var _t_dodge_dir := Vector3.ZERO
var _t_swing := -1.0
var _t_hits := 0
var _t_target: Zombie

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
	if kind == "mite" and not dead:
		Lore.unlock(game, "parasite")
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
	if kind == "brute" and _brute_ai(delta, to, dist):
		return
	if tung and _tung_ai(delta, to, dist):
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

## Move along a flat direction at a speed, with gravity and a little crowd separation.
func _drive(dir: Vector3, sp: float, delta: float) -> void:
	dir.y = 0
	if dir.length() > 0.01:
		dir = (dir.normalized() + _separation(delta) * 0.5).normalized()
	velocity.x = dir.x * sp
	velocity.z = dir.z * sp
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()

func _anim_is(clip: String, spd := 1.0) -> void:
	if _anim.has_animation(clip) and _anim.current_animation != clip:
		_anim.play(clip, 0.15, spd)

## The brute does not just walk. From a distance, with a clear run at you, it stops, paws the ground and then
## charges in a straight line it hardly steers. Dodge it. If it hits a wall it dazes itself and takes more damage.
## Hurt badly, it goes into a rage and gets faster. Its armour also shrugs off bullets that hit the front.
func _brute_ai(delta: float, to: Vector3, dist: float) -> bool:
	var player = game.player
	if not _enraged and health < max_health * 0.4:
		_enraged = true
		speed *= 1.3
		_alert = 1.1
		_b_state = ""
		_b_cd = 0.8
		Sfx.play_at("zdie", global_position + Vector3(0, 1.5, 0), 4.0, 0.4)
		player.shake(0.5)
		return true
	_b_cd -= delta
	match _b_state:
		"windup":
			_b_t -= delta
			_face(to, delta)
			_drive(Vector3.ZERO, 0.0, delta)
			_anim_is("idle", 1.4)
			if _b_t <= 0.0:
				_b_state = "charge"
				_b_t = 1.9
				_b_dir = to.normalized()
				_b_hit = false
				Sfx.play_at("zattack", global_position + Vector3(0, 1.5, 0), 4.0, 0.5)
			return true
		"charge":
			_b_t -= delta
			_b_dir = _b_dir.slerp(to.normalized(), minf(1.0, delta * 0.6)).normalized()
			rotation.y = lerp_angle(rotation.y, atan2(_b_dir.x, _b_dir.z), minf(1.0, delta * 6.0))
			_anim_is("run", 1.1)
			_drive(_b_dir, 7.2, delta)
			for i in get_slide_collision_count():
				var c = get_slide_collision(i).get_collider()
				if c is PhysProp and not c.held:
					c.apply_central_impulse(_b_dir * 90.0 * delta * 60.0)
				elif c is StaticBody3D or c is CSGShape3D or c is GridMap:
					if absf(get_slide_collision(i).get_normal().y) < 0.5:
						_b_state = "stun"
						_b_t = 1.9
						_dazed = true
						player.shake(clampf(1.2 - dist / 25.0, 0.2, 0.8))
						Sfx.play_at("clank", global_position + Vector3(0, 1.2, 0), 5.0, 0.6)
						Sfx.play_at("zdie", global_position + Vector3(0, 1.4, 0), 0.0, 0.5)
						return true
			if not _b_hit and dist < 1.8 and absf(player.global_position.y - global_position.y) < 1.5 and not player.down:
				_b_hit = true
				player.hurt(75.0, global_position)
				player.velocity += _b_dir * 11.0
				player.velocity.y = 3.5
				player.shake(0.9)
				Sfx.play_at("hit", player.global_position, 4.0, 0.6)
				_b_state = "stun"      # winded after the hit, not dazed
				_b_t = 0.9
			elif _b_t <= 0.0:
				_b_state = "stun"
				_b_t = 1.0
			return true
		"stun":
			_b_t -= delta
			_drive(Vector3.ZERO, 0.0, delta)
			_anim_is("idle", 0.6 if _dazed else 1.0)
			if _b_t <= 0.0:
				_b_state = ""
				_dazed = false
				_b_cd = randf_range(5.5, 8.5)
			return true
	if _b_cd <= 0.0 and dist > 5.0 and dist < 18.0 and game.level.clear_line(global_position, player.global_position):
		_b_state = "windup"
		_b_t = 0.95
		Sfx.play_at("groan1", global_position + Vector3(0, 1.5, 0), 4.0, 0.5)
		return true
	return false

const TUNG_LINES := ["TUNG TUNG TUNG TUNG TUNG TUNG TUNG SAHUR!", "Tung tung tung... too slow.", "Tung. Tung. Tung.",
	"Tung tung tung (you missed).", "Tung tung tung tung... come closer.", "TUNG TUNG... SAHUR!"]

## Tung Tung Tung Sahur is a menace, not a threat: he stays at a distance, circling and drumming, dodges when you
## line him up, fakes charges and runs away at the last second, and only now and then really swings. Sometimes he
## decides a zombie is more fun and bonks that instead. Returns true while it is in charge of movement.
func _tung_ai(delta: float, to: Vector3, dist: float) -> bool:
	var player = game.player
	var seen: bool = dist < 22.0 and game.level.clear_line(global_position, player.global_position)
	if _t_mode == "brawl":
		return _tung_brawl(delta)
	if not seen:
		_t_mode = "taunt"
		return false
	_t_t -= delta
	_t_dodge -= delta
	_t_dodge_cd -= delta
	_t_flip -= delta
	_beat = minf(_beat, 0.4)
	var dir := to.normalized()
	if _t_swing >= 0.0:
		_t_swing -= delta
		if _t_swing < 0.0:
			if _t_mode == "strike" and dist < 2.1 and not player.down:
				player.hurt(24.0, global_position)
			_t_mode = "retreat"
			_t_t = 1.1
		_face(to, delta)
		_drive(Vector3.ZERO, 0.0, delta)
		return true
	# dodge: when you look right at him and shoot, he steps aside
	if _t_dodge > 0.0:
		_drive(_t_dodge_dir, 7.5, delta)
		_face(to, delta)
		_anim_is("run", 1.2)
		return true
	var look: Vector3 = -player.camera.global_transform.basis.z
	look.y = 0
	if _t_dodge_cd <= 0.0 and dist < 16.0 and look.normalized().dot(dir) > 0.985 and Time.get_ticks_msec() / 1000.0 - game.noise_at < 0.35:
		_t_dodge_cd = randf_range(1.4, 2.4)
		if randf() < 0.65:
			_t_dodge = 0.35
			_t_dodge_dir = dir.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
			return true
	match _t_mode:
		"taunt":
			if _t_flip <= 0.0:
				_t_flip = randf_range(2.0, 4.0)
				_t_side = -_t_side
			var radial := dir * clampf((dist - _t_line) * 0.7, -1.0, 1.0)
			var tangent := dir.cross(Vector3.UP) * _t_side
			_drive(tangent * 0.9 + radial, 2.7, delta)
			_face(to, delta)
			_anim_is("walk", 1.5)
			_tung_taunt(dist)
			if _t_t <= 0.0:
				_tung_next_move()
		"bait", "strike":
			_face(to, delta)
			_anim_is("run", 1.2)
			_drive(dir, 5.8 if _t_mode == "bait" else 5.2, delta)
			if dist < (3.1 if _t_mode == "bait" else 1.5) or _t_t <= 0.0:
				_t_swing = 0.38
				_anim.stop()
				_anim.play("attack", 0.08, 1.1)
				Sfx.play_at("zattack", global_position + Vector3(0, 1.2, 0), 0.0, 0.8)
				if _t_mode == "bait" and randf() < 0.5:
					_tung_taunt(dist, true)
		"retreat":
			_face(to, delta)
			_anim_is("run", 1.3)
			_drive(-dir + dir.cross(Vector3.UP) * _t_side * 0.5, 5.0, delta)
			if _t_t <= 0.0 or dist > _t_line + 1.0:
				_t_mode = "taunt"
				_t_t = randf_range(5.0, 9.0)
	return true

func _tung_taunt(dist: float, force := false) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if dist < 20.0 and (force or randf() < delta_chance()) and now - game.taunt_at > 8.0:
		game.taunt_at = now
		game.hud.subtitle("Tung Tung Tung Sahur: \"%s\"" % TUNG_LINES[randi() % TUNG_LINES.size()], 2.6)

func delta_chance() -> float:
	return 0.004     # per physics frame while taunting

## Next thing to do: mostly annoy the player; sometimes pick on a zombie nearby.
func _tung_next_move() -> void:
	var prey: Zombie = null
	var best := 10.0
	for o in game.alive():
		if o != self and not o.tung and o.kind != "mite" and not o.dead and o.state == "chase":
			var d := global_position.distance_to(o.global_position)
			if d < best and game.level.clear_line(global_position, o.global_position):
				best = d
				prey = o
	if prey and randf() < 0.3:
		_t_target = prey
		_t_mode = "brawl"
		_t_hits = 0
		_t_t = 6.0
		return
	var roll := randf()
	_t_mode = "bait" if roll < 0.7 else "strike"
	_t_t = 1.7

func _tung_brawl(delta: float) -> bool:
	if not is_instance_valid(_t_target) or _t_target.dead or _t_hits >= 3 or _t_t <= 0.0:
		_t_mode = "taunt"
		_t_t = randf_range(5.0, 9.0)
		return false
	_t_t -= delta
	var to := _t_target.global_position - global_position
	to.y = 0
	var d := to.length()
	if _t_swing >= 0.0:
		_t_swing -= delta
		_face(to, delta)
		_drive(Vector3.ZERO, 0.0, delta)
		if _t_swing < 0.0 and d < 2.0 and not _t_target.dead:
			_t_target.damage(70.0, "tung", false, to.normalized())
			_t_target._alert = 0.6
			Sfx.play_at("hit", _t_target.global_position + Vector3(0, 1, 0), 2.0, 0.8)
			_t_hits += 1
		return true
	_face(to, delta)
	if d > 1.5:
		_anim_is("run", 1.1)
		_drive(to.normalized(), 4.4, delta)
	else:
		_t_swing = 0.38
		_anim.stop()
		_anim.play("attack", 0.08, 1.1)
		Sfx.play_at("zattack", global_position + Vector3(0, 1.2, 0), 0.0, 0.8)
	return true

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
	if kind == "brute" and source in ["bullet", "arc"] and not headshot:
		var facing := Vector3(sin(rotation.y), 0, cos(rotation.y))
		if _dazed:
			amount *= 1.6          # reeling from a wall
		elif direction.dot(facing) < -0.35:
			amount *= 0.6          # the plates on its front turn bullets
			if randf() < 0.3:
				Sfx.play_at("clank", global_position + Vector3(0, 1.3, 0), -4.0, randf_range(1.0, 1.4))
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
	if source != "nuke" and source != "tung":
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
