class_name MatchAudio
extends Node3D
## Sound for a match: weapon shots (per weapon type, pitched variants of CC0
## recordings), reload, footsteps, hits, explosions and the music loop.
## Local-player sounds play non-positional; everything else is 3D and
## distances out by ~70 m.

const SFX := "res://assets/audio/sfx/"
const MUSIC_MATCH := "res://assets/audio/music/match_theme.ogg"
## weapon id -> [sample, volume dB, pitch]
const SHOTS := {
	&"ak47": ["shot_rifle.wav", -4.0, 0.95],
	&"mp5": ["shot_pistol.wav", -7.0, 0.82],
	&"shotgun": ["shot_heavy.wav", -2.0, 1.12],
	&"m14": ["shot_marksman.wav", -3.0, 0.92],
	&"m700": ["shot_marksman.wav", -1.0, 0.68],
	&"suomi": ["shot_rifle.wav", -5.0, 0.88],
	&"m1911": ["shot_pistol.wav", -8.0, 1.05],
	&"lever": ["shot_heavy.wav", -2.0, 0.72],
	&"melee": ["reload_1.ogg", -10.0, 1.7],
	# A grenade throw raises a "fire" event too; without this entry it fell back
	# to shot_rifle.wav (a gunshot for a thrown grenade).
	&"frag_grenade": ["reload_1.ogg", -12.0, 0.9],
}
const STEPS: Array[String] = ["step_1.ogg", "step_2.ogg", "step_3.ogg", "step_4.ogg"]

var _streams: Dictionary = {}  ## file name -> AudioStream
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _next3d: int = 0
var _next2d: int = 0
var _music: AudioStreamPlayer


func _ready() -> void:
	for i in 18:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 9.0
		p.max_distance = 85.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_pool3d.append(p)
	for i in 8:
		var p2 := AudioStreamPlayer.new()
		add_child(p2)
		_pool2d.append(p2)
	var ms: AudioStream = _stream(MUSIC_MATCH)
	if ms != null:
		if ms is AudioStreamOggVorbis:
			(ms as AudioStreamOggVorbis).loop = true
		elif ms is AudioStreamMP3:
			(ms as AudioStreamMP3).loop = true
		_music = AudioStreamPlayer.new()
		_music.stream = ms
		_music.volume_db = -17.0
		add_child(_music)
		_music.play()


func _stream(file: String) -> AudioStream:
	if not _streams.has(file):
		var path := file if file.begins_with("res://") else SFX + file
		_streams[file] = load(path) if ResourceLoader.exists(path) else null
	return _streams[file]


func _play2d(file: String, db: float, pitch: float) -> void:
	var s := _stream(file)
	if s == null or _pool2d.is_empty():
		return
	var p := _pool2d[_next2d]
	_next2d = (_next2d + 1) % _pool2d.size()
	p.stream = s
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func _play3d(file: String, at: Vector3, db: float, pitch: float, far: float = 85.0) -> void:
	var s := _stream(file)
	if s == null or _pool3d.is_empty():
		return
	var p := _pool3d[_next3d]
	_next3d = (_next3d + 1) % _pool3d.size()
	p.stream = s
	p.volume_db = db
	p.pitch_scale = pitch
	p.max_distance = far
	p.global_position = at
	p.play()


func shot(weapon: StringName, at: Vector3, local: bool) -> void:
	var def: Array = SHOTS.get(weapon, ["shot_rifle.wav", -5.0, 0.95])
	var pitch: float = float(def[2]) * randf_range(0.96, 1.04)
	if local:
		_play2d(str(def[0]), float(def[1]) + 2.0, pitch)
	else:
		_play3d(str(def[0]), at, float(def[1]) + 3.0, pitch)


func reload(local: bool, at: Vector3) -> void:
	var file := "reload_1.ogg" if randf() < 0.5 else "reload_2.ogg"
	if local:
		_play2d(file, -6.0, randf_range(0.95, 1.05))
	else:
		_play3d(file, at, -2.0, 1.0, 22.0)


func step(local: bool, at: Vector3, sprint: bool) -> void:
	var file: String = STEPS[randi() % STEPS.size()]
	var db := -16.0 if not sprint else -12.0
	if local:
		_play2d(file, db, randf_range(0.92, 1.06))
	else:
		_play3d(file, at, db + 4.0, randf_range(0.92, 1.06), 30.0)


func hit_confirm(headshot: bool) -> void:
	# Short tick made from the reload click sample, brighter for headshots.
	_play2d("reload_2.ogg", -4.0 if headshot else -8.0, 2.3 if headshot else 1.9)


func impact(at: Vector3) -> void:
	_play3d("reload_1.ogg", at, -14.0, 1.5, 20.0)


func explosion(at: Vector3) -> void:
	_play3d("explosion.wav", at, 4.0, randf_range(0.92, 1.02), 140.0)
