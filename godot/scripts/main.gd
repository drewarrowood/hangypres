extends Node3D
## Hang Ypres — trench warfare RTS + self-play.

const BattlefieldScript = preload("res://scripts/battlefield.gd")
const CameraRigScript = preload("res://scripts/camera_rig.gd")
const GameWorldScript = preload("res://scripts/game_world.gd")
const HUDScript = preload("res://scripts/hud.gd")
const LearningAIScript = preload("res://scripts/learning_ai.gd")
const DirectorScript = preload("res://scripts/cinematic_director.gd")

var battlefield
var camera_rig
var world
var hud
var ai
var director
var scenario: Dictionary = {}
var _attack_move_mode: bool = false
var _started: bool = false
var _selfplay: bool = false
var _selfplay_auto: bool = false
var _pending_restart: bool = false
var _restart_cooldown: float = 0.0
var _allies_n: int = 0
var _german_n: int = 0
var _a_str: float = 0.0
var _g_str: float = 0.0


func _ready() -> void:
	_load_scenario()
	ai = LearningAIScript.new()

	battlefield = BattlefieldScript.new()
	battlefield.name = "Battlefield"
	add_child(battlefield)
	battlefield.build(scenario)

	world = GameWorldScript.new()
	world.name = "GameWorld"
	add_child(world)
	world.learning_ai = ai
	world.battlefield = battlefield
	world.setup(scenario)
	world.paused = true

	camera_rig = CameraRigScript.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_rig.focus_on(Vector3(0, 0, 8))
	camera_rig.ground_clicked.connect(_on_ground_clicked)
	camera_rig.unit_clicked.connect(_on_unit_clicked)

	director = DirectorScript.new()
	director.name = "CinematicDirector"
	add_child(director)
	director.setup(camera_rig, world, scenario)
	director.narration.connect(_on_narration)

	hud = HUDScript.new()
	add_child(hud)
	hud.start_pressed.connect(_on_start)
	hud.cmd_attack_move.connect(func(): _attack_move_mode = true; hud.push_log("Attack-move: tap ground."))
	hud.cmd_hold.connect(func(): world.order_hold())
	hud.cmd_stop.connect(func(): world.order_stop())
	hud.cmd_select_all.connect(func(): world.select_all_player())
	hud.cmd_pause.connect(_toggle_pause)
	hud.selfplay_toggled.connect(_on_selfplay_toggle)
	hud.brain_apply.connect(_on_brain_apply)
	hud.brain_reset.connect(_on_brain_reset)
	hud.new_battle.connect(_on_new_battle)
	world.selection_changed.connect(hud.set_selection)
	world.strength_changed.connect(_on_strength)
	world.unit_count_changed.connect(_on_counts)
	world.battle_log.connect(hud.push_log)
	world.victory.connect(_on_victory)
	world.phase_changed.connect(_on_phase)
	world.unit_fallen.connect(_on_unit_fallen)

	_allies_n = world.count_side("allies")
	_german_n = world.count_side("german")
	hud.set_strength(world.total_strength("allies"), world.total_strength("german"), _allies_n, _german_n)
	hud.set_brain_text(ai.export_text())
	hud.set_ai_status(ai.status_text())
	hud.push_log("Ypres Salient — mud, wire, and fire. Trenches are life.")
	hud.push_log("MODELS v3: detailed infantry · tanks · guns · gas · biplanes.")
	hud.push_log("P self-play · B brain · M music · artillery phase then assault.")
	if ai.games_played > 0:
		hud.push_log("Loaded AI brain: %s" % ai.status_text())
	if AudioManager:
		AudioManager.start_music()


func _load_scenario() -> void:
	var path := "res://data/scenario_ypres.json"
	if FileAccess.file_exists(path):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(raw) == TYPE_DICTIONARY:
			scenario = raw
			return
	scenario = {"player_side": "allies", "map": {}, "allies": {"units": []}, "german": {"units": []}}


func _on_start() -> void:
	_started = true
	world.paused = false
	if _selfplay:
		world.control_mode = "selfplay"
		world.time_scale = 2.0
		ai.begin_selfplay()
		hud.push_log("SELF-PLAY — both sides learning AI + cinematic director.")
	else:
		world.control_mode = "human"
		world.time_scale = 1.0
		hud.push_log("Bombardment begins. Form for the assault when the whistle goes.")
	camera_rig.focus_on(Vector3(0, 0, 0))
	hud.set_selfplay_ui(_selfplay)
	hud.set_ai_status(ai.status_text())
	if AudioManager:
		AudioManager.set_battle_intensity(0.45)
		AudioManager.play_sfx("sfx_arty", 0.05)


func _on_phase(phase: String, detail: String) -> void:
	hud.push_log("— %s — %s" % [phase.to_upper(), detail])
	if hud.brief_label:
		match phase:
			"bombard":
				hud.brief_label.text = "Phase: BOMBARD — guns open the way"
			"assault":
				hud.brief_label.text = "Phase: ASSAULT — over the top"
			"battle":
				hud.brief_label.text = "Phase: BATTLE — take and hold the trench"
			_:
				hud.brief_label.text = detail
	if director and _selfplay:
		director.on_phase(phase)


func _on_narration(text: String) -> void:
	if hud:
		hud.push_log("◉ %s" % text)
		if _selfplay and hud.brief_label:
			hud.brief_label.text = "◉ %s" % text


func _on_unit_fallen(side: String, kind: String, pos: Vector3, display_name: String) -> void:
	if director and _selfplay:
		director.on_unit_death(side, kind, pos, display_name)
	if AudioManager and _selfplay and kind in ["tank", "artillery", "officer"]:
		AudioManager.bump_intensity(0.06)


func _on_selfplay_toggle() -> void:
	if _selfplay:
		_stop_selfplay()
	else:
		_start_selfplay()


func _start_selfplay() -> void:
	_selfplay = true
	_selfplay_auto = true
	ai.reset_session()
	ai.begin_selfplay()
	world.control_mode = "selfplay"
	world.time_scale = 2.0
	if not _started:
		if hud.briefing_panel:
			hud.briefing_panel.visible = false
		_on_start()
	else:
		if world.game_over:
			_restart_keep_selfplay()
		else:
			world.paused = false
	hud.set_selfplay_ui(true)
	hud.push_log("SELF-PLAY ON — director tracks barrages, tanks, gas, planes.")
	hud.set_ai_status(ai.status_text())
	hud.set_brain_text(ai.export_text())
	if director:
		director.setup(camera_rig, world, scenario)
		director.set_active(true)
	if AudioManager:
		AudioManager.set_battle_intensity(0.5)
		AudioManager.play_sfx("sfx_whistle", 0.0)


func _stop_selfplay() -> void:
	_selfplay = false
	_selfplay_auto = false
	_pending_restart = false
	world.control_mode = "human"
	world.time_scale = 1.0
	world.paused = true
	ai.save_brain()
	if director:
		director.set_active(false)
	if AudioManager:
		AudioManager.set_battle_intensity(0.0)
	hud.set_selfplay_ui(false)
	hud.set_brain_text(ai.export_text())
	hud.set_ai_status(ai.status_text())
	hud.push_log("SELF-PLAY STOPPED — %s" % ai.status_text())


func _restart_keep_selfplay() -> void:
	world.restart_battle()
	world.control_mode = "selfplay"
	world.time_scale = 2.0
	world.paused = false
	_started = true
	if hud.victory_panel:
		hud.victory_panel.visible = false
	_allies_n = world.count_side("allies")
	_german_n = world.count_side("german")
	hud.set_strength(world.total_strength("allies"), world.total_strength("german"), _allies_n, _german_n)
	hud.push_log("—— Self-play war %d ——" % (ai.session_games + 1))
	if director:
		director.setup(camera_rig, world, scenario)
		director.set_active(true)
		director.on_phase(world.phase)
	if AudioManager:
		AudioManager.set_battle_intensity(0.45)


func _on_new_battle() -> void:
	if _selfplay:
		_restart_keep_selfplay()
		return
	world.restart_battle()
	world.control_mode = "human"
	world.time_scale = 1.0
	world.paused = false
	_started = true
	if hud.victory_panel:
		hud.victory_panel.visible = false
	if hud.briefing_panel:
		hud.briefing_panel.visible = false
	_allies_n = world.count_side("allies")
	_german_n = world.count_side("german")
	hud.set_strength(world.total_strength("allies"), world.total_strength("german"), _allies_n, _german_n)
	hud.push_log("New battle — trenches refilled.")


func _on_brain_apply(text: String) -> void:
	if ai.import_text(text):
		hud.set_brain_text(ai.export_text())
		hud.set_ai_status(ai.status_text())
		hud.push_log("Brain imported. %s" % ai.status_text())
	else:
		hud.push_log("Brain import FAILED — need HANG_YPRES_BRAIN_V1 block.")


func _on_brain_reset() -> void:
	ai.reset_brain()
	hud.set_brain_text(ai.export_text())
	hud.set_ai_status(ai.status_text())
	hud.push_log("AI brain reset.")


func _toggle_pause() -> void:
	if not _started or world.game_over:
		return
	world.paused = not world.paused
	hud.set_paused_ui(world.paused)


func _on_ground_clicked(pos: Vector3, _shift: bool) -> void:
	if not _started or world.game_over or world.paused or _selfplay:
		return
	if world.selected.is_empty():
		hud.push_log("Select Allied troops first.")
		return
	if _attack_move_mode:
		world.order_attack_move(pos)
		_attack_move_mode = false
	else:
		world.order_move(pos)


func _on_unit_clicked(unit, shift: bool) -> void:
	if not _started or world.game_over or world.paused or _selfplay:
		return
	world.select_unit(unit, shift)


func _on_strength(a: float, g: float) -> void:
	_a_str = a
	_g_str = g
	hud.set_strength(a, g, _allies_n, _german_n)


func _on_counts(an: int, gn: int) -> void:
	_allies_n = an
	_german_n = gn
	hud.set_strength(_a_str, _g_str, an, gn)


func _on_victory(side: String, reason: String) -> void:
	if AudioManager:
		AudioManager.play_victory()
	if director and _selfplay:
		director.on_victory(side)
	if _selfplay and ai:
		var summary: Dictionary = ai.end_selfplay_episode(side, world)
		hud.set_brain_text(str(summary.get("export", ai.export_text())))
		hud.set_ai_status(ai.status_text())
		hud.push_log("SELF-PLAY END: %s — %s" % [side.to_upper(), reason])
		if hud.victory_panel:
			hud.victory_panel.visible = true
		hud.victory_label.text = "SELF-PLAY · %s wins\n%s\n%s" % [side.to_upper(), reason, ai.status_text()]
		if _selfplay_auto:
			_pending_restart = true
			_restart_cooldown = 1.4
		return
	hud.show_victory(side, reason)
	hud.push_log(reason)


func _process(delta: float) -> void:
	if world == null or hud == null:
		return
	hud.set_time(world.elapsed)
	hud.set_hold(world.get_hold_progress())
	if _selfplay:
		hud.set_ai_status(ai.status_text() + "\nSELF-PLAY ×%.1f" % world.time_scale)
	if _pending_restart:
		_restart_cooldown -= delta
		if _restart_cooldown <= 0.0:
			_pending_restart = false
			if _selfplay and _selfplay_auto:
				_restart_keep_selfplay()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if hud and hud.brain_panel and hud.brain_panel.visible:
			hud.brain_panel.visible = false
			return
		_toggle_pause()
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			_toggle_pause()
		elif event.keycode == KEY_M:
			if AudioManager:
				AudioManager.toggle_music()
		elif event.keycode == KEY_A and _started and not _selfplay:
			_attack_move_mode = true
			hud.push_log("Attack-move armed.")
		elif event.keycode == KEY_H and _started and not _selfplay:
			world.order_hold()
		elif event.keycode == KEY_F1 and _started and not _selfplay:
			world.select_all_player()
		elif event.keycode == KEY_P:
			_on_selfplay_toggle()
		elif event.keycode == KEY_B:
			if hud:
				hud._toggle_brain()
