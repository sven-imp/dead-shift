extends Node
## Tiny sound manager (autoload "Sfx").

var _cache := {}

func stream(name: String) -> AudioStream:
	if not _cache.has(name):
		_cache[name] = load("res://sounds/%s.wav" % name)
	return _cache[name]

# Makes a noise. Hopefully the right one. Sometimes a gun sounds like a door; we are working on it.
func play(name: String, volume := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream(name)
	p.volume_db = volume
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func play_at(name: String, pos: Vector3, volume := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(name)
	p.volume_db = volume
	p.pitch_scale = pitch
	p.unit_size = 6.0
	p.max_distance = 45.0
	add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
