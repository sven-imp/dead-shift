class_name MenuScene
extends Node3D
## What plays behind the title screen: a slow drift across the plaza, a few infected
## loitering by the burst main, and a low synth pad.

const EYE_POS := Vector3(-2.4, 1.7, -5.6)
const TARGET := Vector3(-8.7, 1.2, 1.0)

var camera: Camera3D
var _t := 0.0
var _music: AudioStreamPlayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	camera = Camera3D.new()
	camera.fov = 62.0
	add_child(camera)
	_aim()
	camera.make_current()
	for spot in [[Vector3(-7.3, 0, -1.2), 2.4, 0.0], [Vector3(-9.6, 0, -2.4), 1.3, 0.9], [Vector3(-5.2, 0, 2.6), -2.6, 1.6]]:
		var figure := PBR.spawn("infected")
		figure.position = spot[0]
		figure.rotation.y = spot[1]
		add_child(figure)
		var ap: AnimationPlayer = figure.find_children("*", "AnimationPlayer", true, false)[0]
		ap.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
		ap.play("idle")
		ap.seek(spot[2], true)
	_music = AudioStreamPlayer.new()
	_music.stream = Sfx.stream("menu_music")
	_music.volume_db = -8.0
	add_child(_music)
	_music.finished.connect(_music.play)

func play_music() -> void:
	if not _music.playing:
		_music.play()

func _aim() -> void:
	var drift := Vector3(sin(_t * 0.09) * 0.55, sin(_t * 0.13) * 0.08, cos(_t * 0.07) * 0.3 - 0.3)
	camera.look_at_from_position(EYE_POS + drift, TARGET + drift * 0.25)

func _process(delta: float) -> void:
	_t += delta
	_aim()
