class_name PlayerBody
extends Node3D
## The legs you see when you look down. The upper body is only drawn into shadows.

const LAYER := 3          # render layer, so the flashlight can skip our own shadow
const BACK := 0.3         # metres behind the eyes

var _model: Node3D
var _anim: AnimationPlayer
var _angle := 0.0
var _hand: BoneAttachment3D
var _held: Node3D
var _guns := {}
var held_name := ""
const SKIP := ["glove", "sleeve"]     # the world model carries no hands, the body has its own

func _ready() -> void:
	position = Vector3(0, 0, BACK)
	_model = PBR.spawn("player")
	_model.rotation.y = PI
	add_child(_model)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mi.layers = 1 << (LAYER - 1)
		mi.extra_cull_margin = 1.0
		if mi.name == "upper":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_anim = _model.find_children("*", "AnimationPlayer", true, false)[0]
	for a in ["idle", "walk", "run", "crouch", "crouch_walk"]:
		_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	_anim.play("idle")
	var skel: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	_hand = BoneAttachment3D.new()
	_hand.bone_name = "forearm.R"
	skel.add_child(_hand)

# Gives your invisible body an invisible gun. Only its shadow knows.
## Puts the weapon you are holding into the body's right hand (it only ever shows up in shadows).
func hold(model_name: String) -> void:
	if model_name == held_name:
		return
	held_name = model_name
	if _held:
		_held.visible = false
	if model_name == "":
		_held = null
		return
	if not _guns.has(model_name):
		var g: Node3D = PBR.spawn(model_name)
		for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
			mi.mesh = _without_hands(mi.mesh)
			mi.layers = 1 << (LAYER - 1)
			mi.extra_cull_margin = 1.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		for ap: AnimationPlayer in g.find_children("*", "AnimationPlayer", true, false):
			ap.queue_free()
		# barrel along the forearm, a little ahead of the glove
		g.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0.30, 0))
		_hand.add_child(g)
		_guns[model_name] = g
	_held = _guns[model_name]
	_held.visible = true

static func _without_hands(src: Mesh) -> Mesh:
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var m := src.surface_get_material(s)
		if m and SKIP.has(m.resource_name):
			continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(s))
		out.surface_set_material(out.get_surface_count() - 1, m)
	return out

func animation() -> String:
	return _anim.current_animation if _anim.current_animation != "" else _anim.assigned_animation

# Walks the legs you can only see if you look down. They are very good legs.
## local: our velocity in the player's own space (-Z is forward)
func move(local: Vector3, on_floor: bool, delta: float, crouching := false) -> void:
	var speed := Vector2(local.x, local.z).length()
	var want := "idle"
	var rate := 1.0
	var angle := 0.0
	if not on_floor:
		want = "jump"
	elif crouching and speed <= 0.5:
		want = "crouch"
	elif speed > 0.5:
		want = "run" if speed > 5.4 else "walk"
		rate = speed / (5.2 if want == "run" else 2.4)
		if crouching:
			want = "crouch_walk"
			rate = speed / 1.3
		var backwards := local.z > speed * 0.35
		var d := -local if backwards else local
		angle = clampf(atan2(d.x, -d.z), -1.1, 1.1)
		if backwards:
			rate = -rate
	_angle = lerp_angle(_angle, angle, minf(1.0, delta * 10.0))
	_model.rotation.y = PI - _angle
	if _anim.assigned_animation != want:
		_anim.play(want, 0.15)
	_anim.speed_scale = rate
