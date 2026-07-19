extends Node
## WWI battle bed + layered SFX + formant speech cries.

var music: AudioStreamPlayer
var bed: AudioStreamPlayer
var bed2: AudioStreamPlayer
var sfx: Array = []
var _streams: Dictionary = {}
var _music_on: bool = true
var _cry_cd: float = 0.0
var _speech_cd: float = 0.0
var _battle_intensity: float = 0.0
var _pulse: float = 0.0

const ALLIES_CRIES := [
	"Over the top!", "Keep moving!", "Lewis gun!", "Stretcher!", "Fix bayonets!",
	"For King and Country!", "Gas! Gas!", "Come on, lads!", "Hold the trench!",
	"Tank up front!", "Whistle's gone!", "Bomb the dugout!", "Through the wire!",
	"Left flank!", "Entrench!", "Fire!", "Advance!", "Down!", "Masks!",
]
const GERMAN_CRIES := [
	"Feuer!", "Halten!", "Maschinengewehr!", "Gasangriff!", "Vorwärts!",
	"Deckung!", "Artillerie!", "Die Tommys kommen!", "Fest stehen!",
	"Granate!", "Flieger!", "Zurück in den Graben!", "Feuer frei!",
	"Angriff!", "Sperrenfeuer!", "Im Graben!", "Achtung!", "Gas!",
]
const ALLIES_LINES := [
	"Through the wire!", "Support line — take it!", "Masks on — gas!",
	"Follow the tanks!", "Don't bunch up!", "Ypres remembers.",
	"Whistle means go — now!", "Stretcher bearers!", "Hold that crater!",
	"Keep your heads down!", "Barrage is lifting!", "Push on, lads!",
]
const GERMAN_LINES := [
	"Die Linie hält!", "Sperrenfeuer!", "Kein Durchkommen!",
	"Gegenangriff!", "Im Graben bleiben!", "Für das Vaterland!",
	"Maschinengewehre — feuern!", "Die Tommys im Draht!", "Gasmasken auf!",
	"Artillerie anfordern!", "Haltet die Stellung!",
]

# map cry text keywords → speech wav basename
const ALLIES_SPEECH_MAP := {
	"over": "speech_allies_over_top",
	"gas": "speech_allies_gas_gas",
	"moving": "speech_allies_keep_moving",
	"keep": "speech_allies_keep_moving",
	"bayonet": "speech_allies_fix_bayonets",
	"come": "speech_allies_come_on",
	"hold": "speech_allies_hold_line",
	"stretcher": "speech_allies_stretcher",
	"charge": "speech_allies_charge",
	"advance": "speech_allies_charge",
}
const GERMAN_SPEECH_MAP := {
	"feuer": "speech_german_feuer",
	"vorwärts": "speech_german_vorwarts",
	"vorwarts": "speech_german_vorwarts",
	"gas": "speech_german_gasangriff",
	"gasangriff": "speech_german_gasangriff",
	"halten": "speech_german_halten",
	"deckung": "speech_german_deckung",
	"frei": "speech_german_feuer_frei",
	"granate": "speech_german_granat",
	"angriff": "speech_german_angriff",
}


func _ready() -> void:
	music = AudioStreamPlayer.new()
	music.volume_db = -15.0
	add_child(music)
	bed = AudioStreamPlayer.new()
	bed.volume_db = -30.0
	add_child(bed)
	bed2 = AudioStreamPlayer.new()
	bed2.volume_db = -34.0
	add_child(bed2)
	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.volume_db = -8.0
		add_child(p)
		sfx.append(p)
	_load_all()
	start_music()


func _process(delta: float) -> void:
	_cry_cd = maxf(0.0, _cry_cd - delta)
	_speech_cd = maxf(0.0, _speech_cd - delta)
	_pulse += delta
	if music and music.playing:
		var tdb := lerpf(-11.0, -23.0, _battle_intensity)
		if _battle_intensity > 0.55:
			tdb += sin(_pulse * 2.2) * 0.7
		music.volume_db = lerpf(music.volume_db, tdb, clampf(delta * 1.4, 0, 1))
	if bed:
		var bdb := lerpf(-42.0, -13.0, _battle_intensity)
		bed.volume_db = lerpf(bed.volume_db, bdb, clampf(delta * 2.0, 0, 1))
		if _battle_intensity > 0.18 and not bed.playing and _streams.has("ambient_trench"):
			bed.stream = _streams["ambient_trench"]
			_loop_wav(bed.stream)
			bed.play()
		elif _battle_intensity < 0.08 and bed.playing:
			bed.stop()
	if bed2:
		var b2 := lerpf(-50.0, -22.0, clampf((_battle_intensity - 0.4) / 0.6, 0, 1))
		bed2.volume_db = lerpf(bed2.volume_db, b2, clampf(delta * 1.6, 0, 1))
		if _battle_intensity > 0.5 and not bed2.playing and _streams.has("sfx_shell_far"):
			bed2.stream = _streams["sfx_shell_far"]
			_loop_wav(bed2.stream)
			bed2.pitch_scale = 0.85
			bed2.play()
		elif _battle_intensity < 0.35 and bed2.playing:
			bed2.stop()


func _loop_wav(st: AudioStream) -> void:
	if st is AudioStreamWAV:
		(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD


func _load_all() -> void:
	var names: Array = [
		"ambient_trench", "sfx_rifle", "sfx_mg", "sfx_arty", "sfx_explosion",
		"sfx_whistle", "sfx_tank", "sfx_plane", "sfx_gas", "sfx_whoosh",
		"sfx_victory", "sfx_ui", "sfx_scream", "sfx_shout",
		"sfx_shell_far", "sfx_bullet_whip", "sfx_dirt", "sfx_bolt",
		"sfx_shout_0", "sfx_shout_1", "sfx_shout_2", "sfx_shout_3", "sfx_shout_4",
	]
	for k in ALLIES_SPEECH_MAP.values():
		if not names.has(k):
			names.append(k)
	for k2 in GERMAN_SPEECH_MAP.values():
		if not names.has(k2):
			names.append(k2)
	for name in names:
		var path := "res://audio/%s.wav" % name
		var st: AudioStream = null
		if ResourceLoader.exists(path):
			st = load(path) as AudioStream
		if st == null:
			st = _load_wav_raw(path)
		if st:
			_streams[name] = st


func _load_wav_raw(path: String) -> AudioStreamWAV:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var data := f.get_buffer(f.get_length())
	f.close()
	if data.size() < 44:
		return null
	var channels := data.decode_u16(22)
	var rate := data.decode_u32(24)
	var bits := data.decode_u16(34)
	var data_ofs := 44
	var i := 12
	while i + 8 < data.size():
		var chunk_id := data.slice(i, i + 4).get_string_from_ascii()
		var chunk_size := data.decode_u32(i + 4)
		if chunk_id == "data":
			data_ofs = i + 8
			break
		i += 8 + chunk_size
	var stream := AudioStreamWAV.new()
	stream.mix_rate = rate
	stream.stereo = channels > 1
	stream.format = AudioStreamWAV.FORMAT_8_BITS if bits == 8 else AudioStreamWAV.FORMAT_16_BITS
	stream.data = data.slice(data_ofs)
	return stream


func start_music() -> void:
	if not _music_on:
		return
	var st: AudioStream = _streams.get("ambient_trench")
	if st == null:
		return
	_loop_wav(st)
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
		if bed2:
			bed2.stop()


func set_battle_intensity(v: float) -> void:
	_battle_intensity = clampf(v, 0.0, 1.0)


func bump_intensity(a: float) -> void:
	_battle_intensity = clampf(_battle_intensity + a, 0.0, 1.0)


func get_battle_intensity() -> float:
	return _battle_intensity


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
	p.volume_db = -7.0 + vol_off + randf_range(-1.8, 1.2)
	p.play()


func play_fire(kind: String) -> void:
	match kind:
		"mg":
			play_sfx("sfx_mg", 0.1)
			if randf() < 0.35:
				play_sfx("sfx_bullet_whip", 0.15, -4.0)
		"artillery":
			play_sfx("sfx_arty", 0.08)
			var t := get_tree().create_timer(randf_range(0.35, 0.7))
			t.timeout.connect(func():
				play_sfx("sfx_whoosh", 0.12, -2.0)
			)
		"tank":
			play_sfx("sfx_tank", 0.1, -1.0)
			play_sfx("sfx_arty", 0.12, -3.0)
			if randf() < 0.55:
				var t2 := get_tree().create_timer(0.15)
				t2.timeout.connect(func(): play_sfx("sfx_dirt", 0.1, -2.0))
		"biplane":
			play_sfx("sfx_plane", 0.08, -1.0)
			play_sfx("sfx_mg", 0.14, -2.0)
		"officer":
			play_sfx("sfx_rifle", 0.15)
			if randf() < 0.3:
				play_sfx("sfx_whistle", 0.1, -5.0)
		_:
			play_sfx("sfx_rifle", 0.16)
			if randf() < 0.25:
				play_sfx("sfx_bolt", 0.12, -4.0)
			if randf() < 0.2:
				play_sfx("sfx_bullet_whip", 0.18, -5.0)


func play_explosion() -> void:
	play_sfx("sfx_explosion", 0.12)
	if randf() < 0.6:
		var t := get_tree().create_timer(0.05)
		t.timeout.connect(func(): play_sfx("sfx_dirt", 0.15, -2.0))
	if randf() < 0.35:
		play_sfx("sfx_shell_far", 0.1, -6.0)


func play_gas() -> void:
	play_sfx("sfx_gas", 0.06)
	play_sfx("sfx_whoosh", 0.1, -2.0)
	# panic speech
	if randf() < 0.5:
		play_speech("allies" if randf() < 0.5 else "german", "Gas! Gas!")


func play_death(kind: String = "") -> void:
	if kind == "tank":
		play_sfx("sfx_explosion", 0.08)
		play_sfx("sfx_tank", 0.12, -3.0)
	elif kind == "biplane":
		play_sfx("sfx_plane", 0.12)
		var t := get_tree().create_timer(0.2)
		t.timeout.connect(func(): play_sfx("sfx_explosion", 0.1, -1.0))
	elif kind == "artillery":
		play_sfx("sfx_explosion", 0.1)
		play_sfx("sfx_dirt", 0.12)
	else:
		if randf() < 0.45:
			play_sfx("sfx_scream", 0.18)
		else:
			play_sfx("sfx_shout_%d" % (randi() % 5), 0.15)
		if randf() < 0.3:
			play_sfx("sfx_dirt", 0.15, -3.0)


func play_victory() -> void:
	play_sfx("sfx_whistle", 0.0)
	var t := get_tree().create_timer(0.2)
	t.timeout.connect(func(): play_sfx("sfx_victory", 0.0))
	var t2 := get_tree().create_timer(0.55)
	t2.timeout.connect(func(): play_sfx("sfx_shout_1", 0.1, -2.0))
	set_battle_intensity(0.25)


func play_ui() -> void:
	play_sfx("sfx_ui", 0.05)


func play_cry_burst(side: String) -> void:
	play_sfx("sfx_shout_%d" % (randi() % 5), 0.18)
	if side == "allies":
		play_sfx("sfx_whistle", 0.08, -3.0)
		if randf() < 0.5:
			play_speech(side, "Come on, lads!")
	else:
		play_sfx("sfx_mg", 0.1, -6.0)
		if randf() < 0.5:
			play_speech(side, "Vorwärts!")


## Play formant speech sample matching cry text when possible
func play_speech(side: String, text: String = "") -> void:
	if _speech_cd > 0.0 and randf() > 0.4:
		return
	_speech_cd = randf_range(0.45, 1.1)
	var key := text.to_lower()
	var stream_name := ""
	var map: Dictionary = ALLIES_SPEECH_MAP if side == "allies" else GERMAN_SPEECH_MAP
	for k in map.keys():
		if str(k) in key:
			stream_name = str(map[k])
			break
	if stream_name == "" or not _streams.has(stream_name):
		# fallback random speech from side bank
		var keys: Array = map.values()
		if keys.size() > 0:
			stream_name = str(keys[randi() % keys.size()])
	if stream_name != "" and _streams.has(stream_name):
		play_sfx(stream_name, 0.06, -1.5)
		# soft underscore shout
		if randf() < 0.4:
			var t := get_tree().create_timer(0.05)
			t.timeout.connect(func(): play_sfx("sfx_shout_%d" % (randi() % 5), 0.2, -6.0))
	else:
		play_sfx("sfx_shout_%d" % (randi() % 5), 0.15, -2.0)


func random_cry(side: String) -> String:
	if _cry_cd > 0.0 and randf() > 0.5:
		return ""
	_cry_cd = randf_range(0.2, 0.6)
	if randf() < 0.28 + _battle_intensity * 0.2:
		var lines: Array = ALLIES_LINES if side == "allies" else GERMAN_LINES
		return str(lines[randi() % lines.size()])
	var list: Array = ALLIES_CRIES if side == "allies" else GERMAN_CRIES
	return str(list[randi() % list.size()])


func random_narration_sting() -> void:
	match randi() % 5:
		0:
			play_sfx("sfx_whistle", 0.08, -2.0)
		1:
			play_sfx("sfx_arty", 0.1, -4.0)
		2:
			play_sfx("sfx_shell_far", 0.08, -3.0)
		3:
			play_sfx("sfx_whoosh", 0.1, -3.0)
		_:
			play_sfx("sfx_whistle", 0.06, -4.0)
			var t := get_tree().create_timer(0.15)
			t.timeout.connect(func(): play_sfx("sfx_explosion", 0.15, -6.0))
