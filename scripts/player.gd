class_name Player
extends CharacterBody3D

const WALK := 4.4
const SPRINT := 6.8
const EYE := 1.62
const EYE_CROUCH := 1.05
const CROUCH_SPEED := 0.5
# ejection port of each case-throwing gun, in view-model space (the arc rifle is caseless)
const EJECT_PORTS := {"pistol": Vector3(0.022, 0.052, -0.042), "smg": Vector3(0.028, 0.033, -0.062),
	"hk433": Vector3(0.028, 0.030, -0.067),
	"shotgun": Vector3(0.03, 0.037, -0.04)}
const REGEN_LIMIT := 0.5
const SHELL_EJECT_DELAY := 0.4   # the moment the pump reaches the back of its stroke
# reload sounds, as fractions of the reload time, matched to the animation keys
const CUES := {
	"pistol": [[0.14, "mag_release"], [0.19, "mag_out"], [0.38, "cloth"], [0.60, "mag_in"]],
	"pistol_empty": [[0.14, "mag_release"], [0.19, "mag_out"], [0.38, "cloth"], [0.60, "mag_in"], [0.83, "slide_release"]],
	"smg": [[0.19, "mag_release"], [0.24, "mag_out"], [0.42, "cloth"], [0.72, "mag_in"]],
	"smg_empty": [[0.15, "mag_release"], [0.20, "mag_out"], [0.35, "cloth"], [0.60, "mag_in"], [0.76, "bolt_back"], [0.84, "bolt_forward"]],
	"hk433": [[0.19, "mag_release"], [0.24, "mag_out"], [0.42, "cloth"], [0.72, "mag_in"]],
	"hk433_empty": [[0.15, "mag_release"], [0.20, "mag_out"], [0.35, "cloth"], [0.60, "mag_in"], [0.76, "bolt_back"], [0.84, "bolt_forward"]],
	"ssg": [[0.20, "mag_release"], [0.30, "mag_out"], [0.52, "cloth"], [0.66, "mag_in"], [0.78, "slide_release"]],
	"arc": [[0.09, "vent_open"], [0.19, "cell_twist"], [0.27, "cell_out"], [0.44, "cloth"], [0.62, "cell_in"], [0.68, "cell_twist"],
		[0.78, "vent_close"], [0.80, "charge"]],
}

var game
var camera: Camera3D
var flashlight: SpotLight3D
var health := 100.0
var max_health := 100.0
var points := 500
var perks := {}
var down := false
var god := false
var slots: Array = []        # [{id, mag, reserve, upgraded}]
var slot := 0
var mode := "gun"            # gun, tether
var held: PhysProp
var yaw := 0.0
var pitch := 0.0
var sensitivity: float = GameMenu.sensitivity * 0.001

var _views := {}
var _view: Node3D
var _anim: AnimationPlayer
var _holder: Node3D
var _cool := 0.0
var _reloading := 0.0
var _shell_step := ""      # shell-by-shell reload: start, shell, end
var _was_empty := false
var _melee := 0.0
var _melee_hit := -1.0
var _since_hurt := 99.0
var _bob := 0.0
var _sway := Vector2.ZERO     # the weapon lags behind turning the view
var _land := 0.0              # dip when landing
var _was_air := 0.0
var _strafe := 0.0
var _pose := Vector3.ZERO
var _kick := 0.0
var _flash: OmniLight3D
var _flash_t := 0.0
var _muzzle: MeshInstance3D
const MUZZLE_SHADER := preload("res://shaders/muzzle.gdshader")
# barrel tips in each gun model's own space (measured from the meshes), ahead of the holder
const MUZZLE_TIP := {"pistol": Vector3(0, 0.037, -0.205), "smg": Vector3(0, 0.02, -0.432), "hk433": Vector3(0, 0.018, -0.534),
	"shotgun": Vector3(0, 0.045, -0.674), "ssg": Vector3(0, 0.043, -0.646), "arc": Vector3(0, 0.031, -0.467)}
# how far below the camera the gun sits when its sights line up with the eye (metres)
const ADS_POS := {"pistol": 0.066, "smg": 0.060, "hk433": 0.064, "shotgun": 0.070, "ssg": 0.068, "arc": 0.062}
const MUZZLE_TIME := 0.09
const MUZZLE_SIZE := {"pistol": 0.17, "smg": 0.22, "hk433": 0.25, "shotgun": 0.38, "ssg": 0.52, "arc": 0.34}
var _hum: AudioStreamPlayer
var _invuln := 0.0
var _shake := 0.0
var _cues: Array = []      # [seconds left, sound]
var _eject_in := -1.0      # shotgun shell waiting for the pump
var body: PlayerBody
var crouching := false
var _ads := 0.0          # 0 hip, 1 aimed down the sights
const ADS_POS_Z := -0.2
var grenades := 2
var _grenade_cool := 0.0
const MAX_GRENADES := 4
var _eye := EYE
var _shape: CollisionShape3D
var _cap: CapsuleShape3D

# Assembles the player. No assembly required, which is a lie: there are 700 lines of it.
func _ready() -> void:
	collision_layer = Defs.L_PLAYER
	collision_mask = Defs.L_WORLD | Defs.L_ZOMBIE | Defs.L_PROP | Defs.L_BLOCKER
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	_shape = cs
	_cap = cap
	camera = Camera3D.new()
	camera.fov = GameMenu.fov
	camera.near = 0.01
	camera.far = 400
	camera.position.y = EYE
	add_child(camera)
	camera.make_current()
	flashlight = SpotLight3D.new()
	flashlight.spot_range = 30
	flashlight.spot_angle = 34
	flashlight.spot_attenuation = 0.7
	flashlight.light_energy = 9.0
	flashlight.light_color = Color(0.95, 0.95, 0.88)
	flashlight.shadow_enabled = true
	flashlight.visible = false
	camera.add_child(flashlight)
	_holder = Node3D.new()
	_holder.position = Vector3(0.11, -0.108, -0.27)
	_holder.scale = Vector3.ONE * 0.62
	camera.add_child(_holder)
	# a soft key light that only touches the view model (render layer 2)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-0.15, 0.25, 0.05)
	fill.omni_range = 1.4
	fill.light_energy = 0.55
	fill.light_color = Color(0.85, 0.9, 1.0)
	fill.light_cull_mask = 2
	camera.add_child(fill)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.7, 0.35)
	_flash.omni_range = 7
	_flash.light_energy = 0.0
	_flash.position = Vector3(0.1, -0.05, -0.8)
	camera.add_child(_flash)
	_muzzle = MeshInstance3D.new()
	_muzzle.mesh = QuadMesh.new()
	_muzzle.material_override = ShaderMaterial.new()
	_muzzle.material_override.shader = MUZZLE_SHADER
	_muzzle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_muzzle.visible = false
	camera.add_child(_muzzle)
	_hum = AudioStreamPlayer.new()
	_hum.stream = Sfx.stream("hum")
	_hum.volume_db = -8
	add_child(_hum)
	_hum.finished.connect(func(): if held: _hum.play())
	body = PlayerBody.new()
	add_child(body)
	flashlight.shadow_caster_mask = 0xFFFFFFFF & ~(1 << (PlayerBody.LAYER - 1))
	slots = [_new_weapon("pistol")]
	_equip("pistol")

func _new_weapon(id: String) -> Dictionary:
	var d: Dictionary = Defs.WEAPONS[id]
	return {"id": id, "mag": d.mag, "reserve": d.start_reserve, "upgraded": false}

func current():
	return slots[slot] if mode == "gun" else null

func stat(w: Dictionary, key: String):
	var v = Defs.WEAPONS[w.id][key]
	if w.upgraded:
		if key == "damage":
			return v * 2.5
		if key == "mag" or key == "reserve":
			return int(v * 1.5)
	return v

func weapon_name() -> String:
	if mode == "tether":
		return "Mag-Tether"
	var w: Dictionary = slots[slot]
	return ("Overcharged " if w.upgraded else "") + Defs.WEAPONS[w.id].name

# ------------------------------------------------------------------ view models
func _equip(model_name: String) -> void:
	_cues.clear()
	_eject_in = -1.0
	if body:
		body.hold(model_name)
	if _view:
		_view.visible = false
	if not _views.has(model_name):
		var v: Node3D = PBR.spawn(model_name)
		_holder.add_child(v)
		PBR.viewmodel(v)
		var ap: AnimationPlayer = v.find_children("*", "AnimationPlayer", true, false)[0]
		for a in ["idle", "hold", "idle_empty"]:
			if ap.has_animation(a):
				ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		_views[model_name] = v
	_view = _views[model_name]
	_view.visible = true
	_anim = _view.find_children("*", "AnimationPlayer", true, false)[0]
	_anim.clear_queue()
	_play("raise")

func _play(name: String, speed := 1.0) -> void:
	if _anim.has_animation(name):
		_anim.stop()
		_anim.play(name, -1, speed)
		if name != "idle" and name != "hold" and name != "idle_empty" and name != "fire_last":
			_anim.queue(_idle_name())

## A pistol with nothing left keeps its slide locked back.
func _idle_name() -> String:
	if mode == "gun" and _melee <= 0 and _anim.has_animation("idle_empty") and slots[slot].mag == 0:
		return "idle_empty"
	return "idle"

# Pulls the pin with enthusiasm and no regard for the lever. Lever is fine. Lever is aware.
## Lob a frag grenade (G): arcs ahead, bounces, goes off after three seconds.
func throw_grenade() -> bool:
	if grenades <= 0 or down or _grenade_cool > 0.0 or held:
		return false
	grenades -= 1
	_grenade_cool = 0.8
	var g := Grenade.new()
	var fwd := -camera.global_transform.basis.z
	game.world.add_child(g)
	g.setup(game, camera.global_position + fwd * 0.5 + Vector3(0, -0.15, 0), fwd * 13.0 + Vector3(0, 2.5, 0) + velocity * 0.6)
	Sfx.play("pump_forward", -2.0, 1.3)
	pitch = clampf(pitch + 0.02, -1.5, 1.5)
	return true

# Admire your gun for a few seconds. The zombies will wait. They are very polite about it.
## Look the weapon over (T). Firing, reloading or switching cuts it short.
func inspect() -> void:
	if mode != "gun" or _melee > 0 or _reloading > 0 or _cool > 0 or not _anim.has_animation("inspect"):
		return
	_play("inspect")

func switch_to(index: int) -> void:
	if _melee > 0 or index >= slots.size() or (mode == "gun" and index == slot):
		return
	_drop_held()
	mode = "gun"
	slot = index
	_reloading = 0.0
	_cool = 0.35
	_equip(Defs.WEAPONS[slots[slot].id].model)

func equip_tether() -> void:
	if mode == "tether" or _melee > 0:
		return
	mode = "tether"
	_reloading = 0.0
	_cool = 0.3
	_equip("tether")

func cycle(step: int) -> void:
	var order := []
	for i in slots.size():
		order.append(i)
	order.append(-1)
	var at := order.find(slot if mode == "gun" else -1)
	var nxt: int = order[wrapi(at + step, 0, order.size())]
	if nxt < 0:
		equip_tether()
	else:
		switch_to(nxt)

# ------------------------------------------------------------------ inventory
func has_weapon(id: String) -> bool:
	return slots.any(func(w): return w.id == id)

func ammo_full(id: String) -> bool:
	for w in slots:
		if w.id == id:
			return w.reserve >= stat(w, "reserve")
	return false

func refill(id: String) -> void:
	for w in slots:
		if w.id == id:
			w.reserve = stat(w, "reserve")

func reserves_full() -> bool:
	return slots.all(func(w): return w.reserve >= stat(w, "reserve"))

func resupply() -> void:
	grenades = mini(MAX_GRENADES, grenades + 2)
	for w in slots:
		w.reserve = stat(w, "reserve")

func heal(amount: float) -> void:
	health = minf(max_health, health + amount)

func max_ammo() -> void:
	grenades = MAX_GRENADES
	for w in slots:
		w.mag = stat(w, "mag")
		w.reserve = stat(w, "reserve")
	_reloading = 0.0

func give_weapon(id: String) -> void:
	if has_weapon(id):
		refill(id)
		return
	_drop_held()
	var w := _new_weapon(id)
	if slots.size() < 2:
		slots.append(w)
		slot = slots.size() - 1
	else:
		slots[slot] = w
	mode = "gun"
	_reloading = 0.0
	_cool = 0.35
	_equip(Defs.WEAPONS[id].model)

func upgrade_current() -> void:
	var w: Dictionary = slots[slot]
	w.upgraded = true
	w.mag = stat(w, "mag")
	w.reserve = stat(w, "reserve")
	_play("raise", 0.5)

func add_perk(p: String) -> void:
	perks[p] = true
	if p == "vest":
		max_health = 200.0
		health = 200.0
	Sfx.play("powerup")
	game.hud.banner(Defs.PERKS[p].name.to_upper(), Defs.PERKS[p].color.lightened(0.3))

func shake(amount: float) -> void:
	_shake = minf(1.0, maxf(_shake, amount))

func earn(n: int) -> void:
	points += n

func spend(n: int) -> bool:
	if points < n:
		Sfx.play("deny")
		return false
	points -= n
	Sfx.play("buy")
	return true

# ------------------------------------------------------------------ damage
func hurt(amount: float, from: Vector3) -> void:
	if down or god or _invuln > 0:
		return
	health -= amount
	_since_hurt = 0.0
	_kick = 0.12 if randf() < 0.5 else -0.12
	Sfx.play("hurt", -2.0, randf_range(0.9, 1.1))
	game.hud.hurt_flash(from)
	if health <= 0:
		if perks.has("wind"):
			perks.clear()
			max_health = 100.0
			health = 100.0
			_invuln = 3.0
			game.explosion(global_position + Vector3(0, 0.5, 0), 4.5, Defs.zombie_health(game.round_num) * 0.6, false)
			game.hud.banner("SECOND WIND", Color(0.4, 0.7, 1.0))
		else:
			down = true
			health = 0
			_drop_held()
			game.game_over()

# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if down or not game.running:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * sensitivity
		pitch = clampf(pitch - event.relative.y * sensitivity, -1.5, 1.5)
		_sway += event.relative * sensitivity * 0.9
	elif event.is_action_pressed("slot1"):
		switch_to(0)
	elif event.is_action_pressed("slot2"):
		switch_to(1)
	elif event.is_action_pressed("tether"):
		if mode == "tether":
			switch_to(slot)
			mode = "gun"
		else:
			equip_tether()
	elif event.is_action_pressed("next_weapon"):
		cycle(1)
	elif event.is_action_pressed("prev_weapon"):
		cycle(-1)
	elif event.is_action_pressed("reload"):
		reload()
	elif event.is_action_pressed("melee"):
		melee()
	elif event.is_action_pressed("inspect"):
		inspect()
	elif event.is_action_pressed("grenade"):
		throw_grenade()
	elif event.is_action_pressed("flashlight"):
		flashlight.visible = not flashlight.visible
		Sfx.play("empty", -6.0, 1.4)

# Hold C to become 40 percent shorter and 100 percent less brave.
## Hold to crouch: a shorter body (fits under things, slower). Standing up needs headroom.
func _crouch(delta: float) -> void:
	_grenade_cool -= delta
	var want := Input.is_action_pressed("crouch")
	if want and is_on_floor():
		crouching = true
	elif crouching and not want and not test_move(global_transform, Vector3(0, 0.75, 0)):
		crouching = false
	var h := 1.1 if crouching else 1.8
	_cap.height = h
	_shape.position.y = h / 2.0
	_eye = lerpf(_eye, EYE_CROUCH if crouching else EYE, minf(1.0, delta * 12.0))

func _physics_process(delta: float) -> void:
	_since_hurt += delta
	_invuln = maxf(0.0, _invuln - delta)
	_cool = maxf(0.0, _cool - delta)
	_flash_t -= delta
	var flash_age := clampf(1.0 - _flash_t / MUZZLE_TIME, 0.0, 1.0)
	_flash.light_energy = (4.0 * (1.0 - flash_age) * randf_range(0.8, 1.15)) if _flash_t > 0 else 0.0
	_muzzle.visible = _flash_t > 0 and mode == "gun"
	if _muzzle.visible:
		(_muzzle.material_override as ShaderMaterial).set_shader_parameter("age", flash_age)
	body.visible = not down
	if down:
		camera.position.y = lerpf(camera.position.y, 0.35, delta * 4)
		camera.rotation.z = lerpf(camera.rotation.z, 1.0, delta * 3)
		return
	var recovers := max_health * REGEN_LIMIT   # beyond this it takes a medkit
	if _since_hurt > 3.5 and health < recovers:
		health = minf(recovers, health + delta * 55.0)

	var input := Input.get_vector("left", "right", "forward", "back")
	var wish := Basis(Vector3.UP, yaw) * Vector3(input.x, 0, input.y)
	_crouch(delta)
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look != Vector2.ZERO and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rate := 2.6 * GameMenu.sensitivity / 2.2 * delta
		yaw -= look.x * rate
		pitch = clampf(pitch - look.y * rate * 0.8, -1.5, 1.5)
		_sway += look * rate * 0.5
	var sprinting := Input.is_action_pressed("sprint") and input.y < -0.1 and _reloading <= 0 and not crouching
	var spd := SPRINT if sprinting else (WALK * CROUCH_SPEED if crouching else WALK)
	var accel := 14.0 if is_on_floor() else 3.0
	velocity.x = lerpf(velocity.x, wish.x * spd, minf(1.0, accel * delta))
	velocity.z = lerpf(velocity.z, wish.z * spd, minf(1.0, accel * delta))
	if is_on_floor():
		velocity.y = 5.0 if Input.is_action_just_pressed("jump") and not crouching else 0.0
	else:
		velocity.y -= 15.0 * delta
	move_and_slide()
	for i in get_slide_collision_count():
		var c = get_slide_collision(i).get_collider()
		if c is PhysProp and not c.held:
			c.apply_central_impulse(-get_slide_collision(i).get_normal() * 3.0)

	rotation.y = yaw
	_kick = lerpf(_kick, 0.0, minf(1.0, delta * 8.0))
	_shake = maxf(0.0, _shake - delta * 1.8)
	var jolt := _shake * _shake * 0.09
	camera.rotation = Vector3(pitch + randf_range(-jolt, jolt), randf_range(-jolt, jolt), _kick * 0.3 + randf_range(-jolt, jolt))
	var moving := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and moving > 0.5:
		_bob += delta * moving * 1.8
	camera.position.y = _eye + sin(_bob * 2.0) * 0.025
	var sprint_pose := Vector3(0.25, 0.55, 0) if sprinting and mode == "gun" and _melee <= 0 else Vector3.ZERO
	_pose = _pose.lerp(sprint_pose, minf(1.0, delta * 10))
	# weight: the weapon drags behind a turn, leans into a strafe and dips on landing
	_sway = _sway.lerp(Vector2.ZERO, minf(1.0, delta * 7.0)).limit_length(0.12)
	var side := (basis.inverse() * velocity).x
	_strafe = lerpf(_strafe, side, minf(1.0, delta * 6.0))
	if not is_on_floor():
		_was_air = minf(_was_air + delta, 1.0)
	elif _was_air > 0.25:
		_land = minf(_was_air * 0.9, 0.5)
		_was_air = 0.0
	else:
		_was_air = 0.0
	_land = lerpf(_land, 0.0, minf(1.0, delta * 6.0))
	var want_ads := mode == "gun" and Input.is_action_pressed("aim") and _reloading <= 0 and _melee <= 0 and not down \
			and not sprinting and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not _anim.current_animation.begins_with("inspect")
	_ads = lerpf(_ads, 1.0 if want_ads else 0.0, minf(1.0, delta * 11.0))
	camera.fov = lerpf(GameMenu.fov, GameMenu.fov * 0.8, _ads)
	var weight := (1.0 if _melee <= 0 else 0.5) * (1.0 - 0.8 * _ads)
	_holder.rotation = _pose * (1.0 - _ads) + Vector3(-_sway.y * 0.35, -_sway.x * 0.45, _sway.x * 0.2 - _strafe * 0.006) * weight
	var hip := Vector3(0.11 + cos(_bob) * 0.006 + _sway.x * 0.012 - _strafe * 0.0015,
		-0.108 - absf(sin(_bob)) * 0.008 - _land * 0.07 + _sway.y * 0.01, -0.27 + _land * 0.04)
	var sights := Vector3(0.0, -ADS_POS.get(slots[slot].id, 0.062) + hip.y * 0.0 - _land * 0.03, ADS_POS_Z + _land * 0.02)
	_holder.position = hip.lerp(sights, _ads)

	body.move(Basis(Vector3.UP, -yaw) * velocity, is_on_floor(), delta, crouching)
	_timed_effects(delta)
	_weapons(delta, sprinting)
	_interact()

func _weapons(delta: float, sprinting: bool) -> void:
	if _melee > 0:
		_melee -= delta
		if _melee_hit >= 0:
			_melee_hit -= delta
			if _melee_hit < 0:
				_melee_strike()
		if _melee <= 0:
			_equip("tether" if mode == "tether" else Defs.WEAPONS[slots[slot].id].model)
		return
	if mode == "tether":
		_tether(delta)
		return
	var w: Dictionary = slots[slot]
	if _reloading > 0:
		if Defs.WEAPONS[w.id].has("shells"):
			_reload_shells(delta, w)
			return
		_reloading -= delta
		if _reloading <= 0:
			var take: int = mini(stat(w, "mag") - w.mag, w.reserve)
			w.mag += take
			w.reserve -= take
			_anim.clear_queue()
			_play("idle")
		return
	var auto: bool = Defs.WEAPONS[w.id].auto
	var trigger := Input.is_action_pressed("fire") if auto else Input.is_action_just_pressed("fire")
	if trigger and _cool <= 0 and not sprinting:
		fire()
	elif w.mag == 0 and w.reserve > 0 and _cool <= 0:
		reload()

# The most dangerous 2 seconds in the game, and the only ones the zombies seem to know about.
func reload() -> void:
	if mode != "gun" or _reloading > 0 or _melee > 0:
		return
	var w: Dictionary = slots[slot]
	if w.mag >= stat(w, "mag") or w.reserve <= 0:
		return
	if Defs.WEAPONS[w.id].has("shells"):
		_was_empty = w.mag == 0
		_shell_step = "start"
		_reloading = _shell_anim("reload_start", 0.35)
		_cues = [[0.05, "cloth"]]
		return
	var time: float = Defs.WEAPONS[w.id].reload
	if perks.has("hands"):
		time *= 0.5
	_reloading = time
	var clip := "reload_empty" if w.mag == 0 and _anim.has_animation("reload_empty") else "reload"
	_anim.clear_queue()
	_play(clip, _anim.get_animation(clip).length / time)
	_anim.clear_queue()
	_cues.clear()
	var set_name: String = w.id + ("_empty" if clip == "reload_empty" else "")
	for c in CUES.get(set_name, []):
		_cues.append([c[0] * time, c[1]])

func _shell_anim(name: String, time: float) -> float:
	if perks.has("hands"):
		time *= 0.5
	_play(name, _anim.get_animation(name).length / time)
	if name == "reload_shell" or name.begins_with("reload_end"):
		_anim.clear_queue()
	return time

## One cartridge per cycle. Pulling the trigger interrupts, as with a real pump gun.
func _reload_shells(delta: float, w: Dictionary) -> void:
	if Input.is_action_just_pressed("fire") and w.mag > 0:
		_reloading = 0.0
		_cool = 0.0
		fire()
		return
	var before := _reloading
	_reloading -= delta
	# the round counts at the moment the thumb pushes it home
	if _shell_step == "shell":
		var mark: float = Defs.WEAPONS[w.id].reload * (0.5 if perks.has("hands") else 1.0) * 0.25
		if before > mark and _reloading <= mark and w.reserve > 0 and w.mag < stat(w, "mag"):
			w.mag += 1
			w.reserve -= 1
			Sfx.play("shell_insert", -2.0, randf_range(0.93, 1.07))
	if _reloading > 0:
		return
	if _shell_step == "start" or (_shell_step == "shell" and w.mag < stat(w, "mag") and w.reserve > 0):
		_shell_step = "shell"
		_reloading = _shell_anim("reload_shell", Defs.WEAPONS[w.id].reload)
	elif _shell_step == "shell":
		_shell_step = "end"
		if _was_empty:
			_reloading = _shell_anim("reload_end_pump", 0.7)
			_cues = [[_reloading * 0.42, "pump_back"], [_reloading * 0.7, "pump_forward"]]
		else:
			_reloading = _shell_anim("reload_end", 0.35)
	else:
		_shell_step = ""
		_reloading = 0.0
		_play("idle")

# Pew. If you are reading this in the middle of a firefight, please look up.
func fire() -> void:
	var w: Dictionary = slots[slot]
	if w.mag <= 0:
		_cool = 0.25
		Sfx.play("empty")
		return
	game.noise(global_position)
	var d: Dictionary = Defs.WEAPONS[w.id]
	var barrels := mini(2, w.mag) if w.id == "ssg" else 1      # the Super Shotgun lets both barrels go at once
	w.mag -= barrels
	_cool = d.delay
	if w.id == "ssg" and w.mag == 0 and w.reserve > 0:
		_cool = 0.5            # the Super Shotgun starts reloading by itself right after the blast
	var clip := "fire_last" if w.mag == 0 and _anim.has_animation("fire_last") else "fire"
	_anim.clear_queue()
	_play(clip, maxf(1.0, _anim.get_animation(clip).length / d.delay))
	if d.has("shells"):
		_eject_in = SHELL_EJECT_DELAY
	elif EJECT_PORTS.has(w.id):
		_eject(w.id, "pistol" if w.id == "pistol" else "rifle")
	Sfx.play(d.sound, -3.0 + 3.0 * (barrels - 1), randf_range(0.95, 1.05) * (0.85 if w.upgraded else 1.0) * (0.9 if barrels > 1 else 1.0))
	if d.has("shells"):
		_cues = [[0.31, "pump_back"], [0.55, "pump_forward"]]
	_flash_t = MUZZLE_TIME
	var mc: Color = Color(0.3, 1.0, 0.4) if w.id == "arc" else (Color(0.4, 0.7, 1.0) if w.upgraded else Color(1.0, 0.7, 0.35))
	var msize: float = MUZZLE_SIZE.get(w.id, 0.2) * randf_range(0.85, 1.2) * (1.0 + 0.3 * (barrels - 1))
	_muzzle.scale = Vector3(msize, msize, 1.0)
	_muzzle.position = _muzzle_point(w.id)
	var mm: ShaderMaterial = _muzzle.material_override
	mm.set_shader_parameter("color", Vector3(mc.r, mc.g, mc.b))
	mm.set_shader_parameter("spin", randf() * TAU)
	mm.set_shader_parameter("seed", randf())
	mm.set_shader_parameter("age", 0.0)
	mm.set_shader_parameter("streak", 0.15 if w.id == "pistol" else (0.9 if w.id in ["hk433", "arc"] else 0.5))
	mm.set_shader_parameter("spikes", 4.0 if w.id == "pistol" else (8.0 if w.id in ["shotgun", "ssg"] else 6.0))
	_flash.light_color = Color(0.3, 1.0, 0.4) if w.id == "arc" else (Color(0.4, 0.7, 1.0) if w.upgraded else Color(1.0, 0.7, 0.35))
	var punch: float = {"pistol": 0.3, "smg": 0.45, "hk433": 0.55, "shotgun": 1.0, "ssg": 1.3, "arc": 0.6}.get(w.id, 0.5)
	game.fx.muzzle(camera.global_transform * _muzzle_point(w.id), -camera.global_transform.basis.z, punch, mc)
	pitch = clampf(pitch + ((0.06 * barrels) if w.id == "ssg" else (0.035 if w.id == "shotgun" else 0.008)), -1.5, 1.5)
	var total_hit := false
	var any_head := false
	var any_kill := false
	var hits := {}   # zombie -> [damage, headshot, dir]
	for i in d.pellets * barrels:
		var dir := -camera.global_transform.basis.z
		var spread: float = d.spread * (1.0 + Vector2(velocity.x, velocity.z).length() * 0.12) * (1.0 - 0.55 * _ads)
		dir = (dir + camera.global_transform.basis.x * randfn(0, spread * 0.6) + camera.global_transform.basis.y * randfn(0, spread * 0.6)).normalized()
		var r := raycast(camera.global_position, dir, 70.0)
		var end: Vector3 = camera.global_position + dir * 70.0
		if r:
			end = r.position
			var c = r.collider
			if c is Area3D and c.has_meta("zombie"):
				var z = c.get_meta("zombie")
				var head: bool = c.get_meta("head")
				if not hits.has(z):
					hits[z] = [0.0, false, dir]
				hits[z][0] += stat(w, "damage")
				hits[z][1] = hits[z][1] or head
				game.blood(r.position, head, dir)
			elif c is PhysProp:
				c.hit_by_bullet(dir)
			else:
				game.spark(r.position)
		game.shot_water(camera.global_position, end)
		if i < 3:
			var muzzle: Vector3 = camera.global_transform * _muzzle_point(w.id)
			game.tracer(muzzle, end, _flash.light_color, 0.025 if w.id == "arc" else 0.006)
		if w.id == "arc":
			_arc_chain(end, hits, stat(w, "damage"))
	for z in hits:
		total_hit = true
		var h: Array = hits[z]
		z.gib_on_death = w.id == "ssg" and z.global_position.distance_to(global_position) < 9.0
		z.damage(h[0], "arc" if w.id == "arc" else "bullet", h[1], h[2])
		any_head = any_head or h[1]
		any_kill = any_kill or z.dead
	if total_hit:
		game.hud.hitmarker(any_kill)
		Sfx.play("headshot" if any_head else "hit", -6.0)

func _eject(id: String, kind: String) -> void:
	var port: Vector3 = EJECT_PORTS[id]
	game.fx.casing(camera.global_transform * Transform3D(Basis(), view_point(_holder.position + port * _holder.scale.x)), velocity, kind)

## Where in camera space the world has to put something so that it lines up with the view model,
## which is drawn with its own field of view.
## Where the barrel ends, in camera space (the view model is drawn with its own FOV).
func _muzzle_point(id: String) -> Vector3:
	return view_point(_holder.position + MUZZLE_TIP.get(id, Vector3(0, 0.03, -0.4)) + Vector3(0, 0, -0.02))

# Fudges the maths so the gun looks right at any FOV. The gun is not actually that big. Do not tell the gun.
func view_point(p: Vector3) -> Vector3:
	var k := tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(PBR.VIEW_FOV) * 0.5)
	return Vector3(p.x * k, p.y * k, p.z)

func _timed_effects(delta: float) -> void:
	if _eject_in > 0.0:
		_eject_in -= delta
		if _eject_in <= 0.0:
			_eject("shotgun", "shell")
	for c in _cues:
		c[0] -= delta
		if c[0] <= 0.0:
			Sfx.play(c[1], -3.0, randf_range(0.97, 1.03))
	_cues = _cues.filter(func(c): return c[0] > 0.0)

func _arc_chain(from: Vector3, hits: Dictionary, dmg: float) -> void:
	var count := 0
	for z in get_tree().get_nodes_in_group("zombies"):
		var p: Vector3 = z.global_position + Vector3(0, z.center_height(), 0)
		if count < 4 and not hits.has(z) and p.distance_to(from) < 3.5:
			hits[z] = [dmg * 0.6, false, (p - from).normalized()]
			game.tracer(from, p, Color(0.3, 1.0, 0.4), 0.02)
			count += 1

func raycast(from: Vector3, dir: Vector3, dist: float, mask := Defs.L_WORLD | Defs.L_PROP | Defs.L_HITBOX, skip: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * dist, mask, skip)
	q.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(q)

func melee() -> void:
	if _melee > 0:
		return
	_drop_held()
	_reloading = 0.0
	_melee = 0.65
	_melee_hit = 0.24
	_equip("wrench")
	_play("fire", 1.15)
	Sfx.play("swing")

func _melee_strike() -> void:
	var best: Zombie = null
	var best_d := 2.3
	var fwd := -camera.global_transform.basis.z
	for z in get_tree().get_nodes_in_group("zombies"):
		var to: Vector3 = z.global_position + Vector3(0, z.center_height(), 0) - camera.global_position
		var flat := Vector2(to.x, to.z)
		if flat.length() < best_d and flat.normalized().dot(Vector2(fwd.x, fwd.z).normalized()) > 0.65:
			best = z
			best_d = flat.length()
	if best:
		game.blood(best.global_position + Vector3(0, best.center_height() + 0.3, 0), true, fwd)
		best.damage(150.0, "melee", false, fwd)
		game.hud.hitmarker(best.dead)
		Sfx.play("headshot")

# ------------------------------------------------------------------ mag-tether
func aimed_prop(max_dist := 14.0) -> PhysProp:
	var fwd := -camera.global_transform.basis.z
	var best: PhysProp = null
	var best_score := 0.965
	for p in get_tree().get_nodes_in_group("props"):
		if p.exploded:
			continue
		var to: Vector3 = p.global_position - camera.global_position
		var d := to.length()
		if d > max_dist:
			continue
		var score := to.normalized().dot(fwd) + (0.03 if d < 3.0 else 0.0)
		if score > best_score and raycast(camera.global_position, to.normalized(), d, Defs.L_WORLD).is_empty():
			best = p
			best_score = score
	return best

func _tether(delta: float) -> void:
	if held:
		if held.exploded:
			_drop_held()
			return
		# bulky junk is carried further out and lower so you can see past it
		var bulk := held.bulk()
		var target: Vector3 = camera.global_transform * Vector3(0.12 + bulk * 0.25, -0.28 - bulk * 0.3, -1.7 - bulk * 0.7)
		target.y = maxf(target.y, held.half_height() + 0.08)
		held.linear_velocity = (target - held.global_position) * 14.0
		held.angular_velocity = held.angular_velocity.lerp(Vector3.ZERO, minf(1.0, delta * 8))
		if Input.is_action_just_pressed("fire") and _cool <= 0:
			var p := held
			_drop_held()
			var fwd := -camera.global_transform.basis.z
			var aim := raycast(camera.global_position, fwd, 60.0, Defs.L_WORLD | Defs.L_PROP | Defs.L_HITBOX, [p.get_rid()])
			var point: Vector3 = aim.position if aim else camera.global_position + fwd * 30.0
			# never aim back at ourselves when something is closer than the held object
			if (point - camera.global_position).dot(fwd) < 4.0:
				point = camera.global_position + fwd * 4.0
			p.launch((point - p.global_position).normalized() * 25.0)
			_play("fire")
			_cool = 0.45
			Sfx.play("launch")
			_flash_t = 0.08
			_flash.light_color = Color(0.3, 0.8, 1.0)
		elif Input.is_action_just_pressed("aim"):
			_drop_held()
			_play("raise")
		return
	if _cool > 0:
		return
	if Input.is_action_pressed("aim"):
		var p := aimed_prop()
		if p:
			held = p
			p.grab()
			add_collision_exception_with(p)
			_play("hold")
			_hum.play()
			Sfx.play("grab")
			_cool = 0.25
	elif Input.is_action_just_pressed("fire"):
		# empty-handed punt: shove whatever is right in front of you
		_play("fire")
		_cool = 0.7
		Sfx.play("launch", -6.0, 1.4)
		var fwd := -camera.global_transform.basis.z
		var p := aimed_prop(4.0)
		if p:
			p.launch(fwd * 18.0)
		for z in get_tree().get_nodes_in_group("zombies"):
			var to: Vector3 = z.global_position - global_position
			if to.length() < 3.0 and to.normalized().dot(Vector3(fwd.x, 0, fwd.z).normalized()) > 0.6:
				if z.state == "chase" and z.kind != "brute":
					var push := Vector3(fwd.x, 0, fwd.z).normalized()
					z.move_and_collide(push * 1.6)
				z.damage(40.0, "tether", false, fwd)

func _drop_held() -> void:
	if held:
		var p := held
		held.release()
		held = null
		# let it clear our body before it can bump into us again
		get_tree().create_timer(0.4, false).timeout.connect(func():
			if is_instance_valid(p) and held != p:
				remove_collision_exception_with(p))
	if _hum:
		_hum.stop()

# ------------------------------------------------------------------ interaction
func _interact() -> void:
	var best: Interactable = null
	var best_d := 99.0
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	for it in get_tree().get_nodes_in_group("interact"):
		var to: Vector3 = it.focus_point() - global_position
		to.y = 0
		var d := to.length()
		if d < it.reach and d < best_d and (d < 0.9 or to.normalized().dot(fwd) > 0.45) and it.prompt(self) != "":
			best = it
			best_d = d
	game.hud.set_prompt(best.prompt(self) if best else "")
	if best:
		if Input.is_action_just_pressed("use") or (best.hold and Input.is_action_pressed("use")):
			best.use(self)
