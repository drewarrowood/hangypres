extends Node
## WWI battle bed: guns, MG, whistle, tank, plane, gas, trench ambient.

var music: AudioStreamPlayer
var bed: AudioStreamPlayer
var sfx: Array = [] ## AudioStreamPlayer pool
var _streams: Dictionary = {}
var _music_on: bool = true
var _cry_cd: float = 0.0
var _battle_intensity: float = 0.0

const ALLIES_CRIES := [
	"Over the top!", "Keep moving!", "Lewis gun!", "Stretcher!", "Fix bayonets!",
	"For King and Country!", "Gas! Gas!", "Come on, lads!", "Hold the trench!",
	"Tank up front!", "Whistle's gone!", "Bomb the dugout!",
]
const GERMAN_CRIES := [
	"Feuer!", "Halten!", "Maschinengewehr!", "Gasangriff!", "Vorwärts!",
	"Deckung!", "Artillerie!", "Die Tommys kommen!", "Fest stehen!",
	"Granate!", "Flieger!", "Zurück in den Graben!",
]
const ALLIES_LINES := [
	"Through the wire!", "Support line — take it!", "Masks on — gas!",
	"Follow the tanks!", "Don't bunch up!", "Ypres remembers.",
]
const GERMAN_LINES := [
	"Die Linie hält!", "Sperrenfeuer!", "Kein Durchkommen!",
	"Gegenangriff!", "Im Graben bleiben!", "Für das Vaterland!",
]


func _ready() -> void:
	music = AudioStreamPlayer.new()
	music.volume_db = -15.0
	add_child(music)
	bed = AudioStreamPlayer.new()
	bed.volume_db = -30.0
	add_child(bed)
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.volume_db = -8.0
		add_child(p)
		sfx.append(p)
	_load_all()
	start_music()


func _process(delta: float) -> void:
	_cry_cd = maxf(0.0, _cry_cd - delta)
	if music and music.playing:
		music.volume_db = lerpf(music.volume_db, lerpf(-12.0, -22.0, _battle_intensity), clampf(delta * 1.4, 0, 1))
	if bed:
		bed.volume_db = lerpf(bed.volume_db, lerpf(-40.0, -14.0, _battle_intensity), clampf(delta * 2.0, 0, 1))
		if _battle_intensity > 0.2 and not bed.playing and _streams.has("ambient_trench"):
			bed.stream = _streams["ambient_trench"]
			if bed.stream is AudioStreamWAV:
				(bed.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			bed.play()
		elif _battle_intensity < 0.1 and bed.playing:
			bed.stop()


func _load_all() -> void:
	for name in [
		"ambient_trench", "sfx_rifle", "sfx_mg", "sfx_arty", "sfx_explosion",
		"sfx_whistle", "sfx_tank", "sfx_plane", "sfx_gas", "sfx_whoosh",
		"sfx_victory", "sfx_ui", "sfx_scream", "sfx_shout",
	]:
		var path := "res://audio/%s.wav" % name
		var st: AudioStream = null
		if ResourceLoader.exists(path):
			st = load(path) as AudioStream
		if st == null:
			st = _load_wav_raw(path)
		if st:
			_streams[name] = st


func _load_wav_raw(path: String) -> AudioStreamWAV:
	## Load PCM WAV without editor import (headless / first run).
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var data := f.get_buffer(f.get_length())
	f.close()
	if data.size() < 44:
		return null
	# Minimal RIFF/WAVE PCM reader
	var channels := data.decode_u16(22)
	var rate := data.decode_u32(24)
	var bits := data.decode_u16(34)
	var data_ofs := 44
	# find "data" chunk
	var i := 12
	while i + 8 < data.size():
		var chunk_id := data.slice(i, i + 4).get_string_from_ascii()
		var chunk_size := data.decode_u32(i + 4)
		if chunk_id == "data":
			data_ofs = i + 8
			break
		i += 8 + chunk_size
	var pcm := data.slice(data_ofs)
	var stream := AudioStreamWAV.new()
	stream.mix_rate = rate
	stream.stereo = channels > 1
	if bits == 8:
		stream.format = AudioStreamWAV.FORMAT_8_BITS
	else:
		stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.data = pcm
	return stream


func start_music() -> void:
	if not _music_on:
		return
	var st: AudioStream = _streams.get("ambient_trench")
	if st == null:
		return
	if st is AudioStreamWAV:
		(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	music.stream = st
	if not music.playing:
		music.play()


func toggle_music() -> void:
	_music_on = not _music_on
	if _music_on:
		start_music()
	else:
		music.stop()
		if bed:
			bed.stop()


func set_battle_intensity(v: float) -> void:
	_battle_intensity = clampf(v, 0.0, 1.0)


func bump_intensity(a: float) -> void:
	_battle_intensity = clampf(_battle_intensity + a, 0.0, 1.0)


func play_sfx(name: String, pitch_var: float = 0.1, vol_off: float = 0.0) -> void:
	var st: AudioStream = _streams.get(name)
	if st == null:
		return
	var p: AudioStreamPlayer = sfx[0]
	for cand in sfx:
		if not cand.playing:
			p = cand
			break
	p.stream = st
	p.pitch_scale = randf_range(1.0 - pitch_var, 1.0 + pitch_var)
	p.volume_db = -7.0 + vol_off + randf_range(-1.5, 1.0)
	p.play()


func play_fire(kind: String) -> void:
	match kind:
		"mg":
			play_sfx("sfx_mg", 0.12)
		"artillery":
			play_sfx("sfx_arty", 0.08)
		"tank":
			play_sfx("sfx_tank", 0.1)
			if randf() < 0.5:
				play_sfx("sfx_explosion", 0.15, -4.0)
		"biplane":
			play_sfx("sfx_plane", 0.1, -2.0)
			play_sfx("sfx_mg", 0.15, -3.0)
		_:
			play_sfx("sfx_rifle", 0.18)


func play_explosion() -> void:
	play_sfx("sfx_explosion", 0.12)


func play_gas() -> void:
	play_sfx("sfx_gas", 0.08)
	play_sfx("sfx_whoosh", 0.1, -3.0)


func play_death(kind: String = "") -> void:
	if kind == "tank":
		play_sfx("sfx_explosion", 0.1)
	elif kind == "biplane":
		play_sfx("sfx_plane", 0.15)
		play_sfx("sfx_explosion", 0.12, -2.0)
	else:
		play_sfx("sfx_scream" if randf() < 0.5 else "sfx_shout", 0.2)


func play_victory() -> void:
	play_sfx("sfx_whistle", 0.0)
	var t := get_tree().create_timer(0.25)
	t.timeout.connect(func(): play_sfx("sfx_victory", 0.0))
	set_battle_intensity(0.25)


func play_ui() -> void:
	play_sfx("sfx_ui", 0.05)


func play_cry_burst(side: String) -> void:
	play_sfx("sfx_shout", 0.2)
	if side == "allies":
		play_sfx("sfx_whistle", 0.08, -4.0)
	else:
		play_sfx("sfx_mg", 0.1, -5.0)


func random_cry(side: String) -> String:
	if _cry_cd > 0.0 and randf() > 0.45:
		return ""
	_cry_cd = randf_range(0.25, 0.7)
	if randf() < 0.25 + _battle_intensity * 0.15:
		var lines: Array = ALLIES_LINES if side == "allies" else GERMAN_LINES
		return str(lines[randi() % lines.size()])
	var list: Array = ALLIES_CRIES if side == "allies" else GERMAN_CRIES
	return str(list[randi() % list.size()])


func random_narration_sting() -> void:
	if randf() < 0.5:
		play_sfx("sfx_whistle", 0.08, -3.0)
	else:
		play_sfx("sfx_arty", 0.1, -4.0)
