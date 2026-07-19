class_name YpresHUD
extends CanvasLayer
## Mud-and-khaki touch HUD for Ypres.

signal cmd_attack_move
signal cmd_hold
signal cmd_stop
signal cmd_select_all
signal cmd_pause
signal start_pressed
signal selfplay_toggled
signal brain_apply(text: String)
signal brain_reset
signal new_battle

var title_label: Label
var brief_label: Label
var log_label: RichTextLabel
var strength_label: Label
var select_label: Label
var hold_bar: ProgressBar
var time_label: Label
var victory_panel: PanelContainer
var victory_label: Label
var briefing_panel: PanelContainer
var btn_pause: Button
var btn_selfplay: Button
var brain_panel: PanelContainer
var brain_edit: TextEdit
var ai_status_label: Label
var btn_new_battle: Button
var _log_lines: PackedStringArray = PackedStringArray()


func _ready() -> void:
	layer = 20
	_build()


func _panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(4)
	return s


func _build() -> void:
	var top := PanelContainer.new()
	top.anchor_right = 1.0
	top.offset_bottom = 74
	add_child(top)
	top.add_theme_stylebox_override("panel", _panel_style(Color(0.12, 0.14, 0.1, 0.92), Color(0.55, 0.5, 0.3)))
	var top_m := MarginContainer.new()
	top_m.add_theme_constant_override("margin_left", 14)
	top_m.add_theme_constant_override("margin_right", 14)
	top_m.add_theme_constant_override("margin_top", 6)
	top_m.add_theme_constant_override("margin_bottom", 6)
	top.add_child(top_m)
	var top_v := VBoxContainer.new()
	top_m.add_child(top_v)
	title_label = Label.new()
	title_label.text = "YPRES SALIENT  ·  1917  ·  MODELS v3"
	title_label.add_theme_font_size_override("font_size", 22)
	title_label.add_theme_color_override("font_color", Color(0.85, 0.8, 0.55))
	top_v.add_child(title_label)
	brief_label = Label.new()
	brief_label.text = "Allies (khaki) vs German (feldgrau)  ·  trenches · fire · tanks · gas · planes"
	brief_label.add_theme_font_size_override("font_size", 13)
	brief_label.add_theme_color_override("font_color", Color(0.8, 0.85, 0.75))
	top_v.add_child(brief_label)

	strength_label = Label.new()
	strength_label.anchor_left = 1.0
	strength_label.anchor_right = 1.0
	strength_label.offset_left = -340
	strength_label.offset_right = -12
	strength_label.offset_top = 80
	strength_label.add_theme_font_size_override("font_size", 15)
	strength_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.8))
	add_child(strength_label)

	time_label = Label.new()
	time_label.offset_left = 16
	time_label.offset_top = 80
	time_label.add_theme_color_override("font_color", Color(0.75, 0.8, 0.7))
	add_child(time_label)

	hold_bar = ProgressBar.new()
	hold_bar.anchor_left = 0.5
	hold_bar.anchor_right = 0.5
	hold_bar.offset_left = -120
	hold_bar.offset_right = 120
	hold_bar.offset_top = 80
	hold_bar.offset_bottom = 100
	hold_bar.max_value = 1.0
	hold_bar.show_percentage = false
	add_child(hold_bar)

	# command row
	var row := HBoxContainer.new()
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.anchor_right = 1.0
	row.offset_top = -70
	row.offset_bottom = -12
	row.offset_left = 12
	row.offset_right = -12
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	_add_cmd(row, "ATTACK-MOVE", func(): cmd_attack_move.emit())
	_add_cmd(row, "HOLD", func(): cmd_hold.emit())
	_add_cmd(row, "STOP", func(): cmd_stop.emit())
	_add_cmd(row, "SELECT ALL", func(): cmd_select_all.emit())
	btn_pause = _add_cmd(row, "PAUSE", func(): cmd_pause.emit())
	btn_selfplay = _add_cmd(row, "▶ SELF-PLAY", func(): selfplay_toggled.emit())
	_add_cmd(row, "BRAIN", func(): _toggle_brain())
	btn_new_battle = _add_cmd(row, "NEW BATTLE", func(): new_battle.emit())

	select_label = Label.new()
	select_label.anchor_top = 1.0
	select_label.anchor_bottom = 1.0
	select_label.offset_top = -100
	select_label.offset_bottom = -78
	select_label.offset_left = 16
	select_label.add_theme_color_override("font_color", Color(0.85, 0.82, 0.6))
	add_child(select_label)

	# log
	var log_panel := PanelContainer.new()
	log_panel.anchor_left = 1.0
	log_panel.anchor_right = 1.0
	log_panel.anchor_top = 1.0
	log_panel.anchor_bottom = 1.0
	log_panel.offset_left = -420
	log_panel.offset_right = -12
	log_panel.offset_top = -320
	log_panel.offset_bottom = -80
	log_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.1, 0.08, 0.85), Color(0.4, 0.38, 0.25)))
	add_child(log_panel)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.fit_content = false
	log_label.custom_minimum_size = Vector2(380, 220)
	log_panel.add_child(log_label)

	ai_status_label = Label.new()
	ai_status_label.offset_left = 16
	ai_status_label.offset_top = 104
	ai_status_label.add_theme_font_size_override("font_size", 12)
	ai_status_label.add_theme_color_override("font_color", Color(0.65, 0.7, 0.55))
	add_child(ai_status_label)

	_build_briefing()
	_build_victory()
	_build_brain()


func _add_cmd(row: HBoxContainer, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(100, 44)
	b.pressed.connect(cb)
	row.add_child(b)
	return b


func _build_briefing() -> void:
	briefing_panel = PanelContainer.new()
	briefing_panel.anchor_left = 0.5
	briefing_panel.anchor_right = 0.5
	briefing_panel.anchor_top = 0.5
	briefing_panel.anchor_bottom = 0.5
	briefing_panel.offset_left = -320
	briefing_panel.offset_right = 320
	briefing_panel.offset_top = -200
	briefing_panel.offset_bottom = 200
	briefing_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.1, 0.12, 0.09, 0.96), Color(0.6, 0.55, 0.3)))
	add_child(briefing_panel)
	var v := VBoxContainer.new()
	briefing_panel.add_child(v)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 20)
	m.add_theme_constant_override("margin_right", 20)
	m.add_theme_constant_override("margin_top", 16)
	m.add_theme_constant_override("margin_bottom", 16)
	v.add_child(m)
	var inner := VBoxContainer.new()
	m.add_child(inner)
	var t := Label.new()
	t.text = "BATTLE OF THE YPRES SALIENT"
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", Color(0.9, 0.85, 0.5))
	inner.add_child(t)
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = "Flanders, 1917. Trenches matter: cover from small arms, duckboards for speed. Wire slows infantry; tanks crush through. Artillery suppresses. Gas drifts with the wind. Biplanes strafe. Seize the enemy support trench — or break their fighting strength.\n\nWASD pan · drag orbit · tap select · P self-play · B brain · M music"
	body.add_theme_color_override("font_color", Color(0.85, 0.88, 0.8))
	inner.add_child(body)
	var go := Button.new()
	go.text = "BEGIN BOMBARDMENT"
	go.custom_minimum_size = Vector2(0, 48)
	go.pressed.connect(func(): briefing_panel.visible = false; start_pressed.emit())
	inner.add_child(go)


func _build_victory() -> void:
	victory_panel = PanelContainer.new()
	victory_panel.visible = false
	victory_panel.anchor_left = 0.5
	victory_panel.anchor_right = 0.5
	victory_panel.anchor_top = 0.5
	victory_panel.anchor_bottom = 0.5
	victory_panel.offset_left = -260
	victory_panel.offset_right = 260
	victory_panel.offset_top = -100
	victory_panel.offset_bottom = 100
	victory_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.12, 0.14, 0.1, 0.95), Color(0.7, 0.6, 0.3)))
	add_child(victory_panel)
	victory_label = Label.new()
	victory_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	victory_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	victory_panel.add_child(victory_label)


func _build_brain() -> void:
	brain_panel = PanelContainer.new()
	brain_panel.visible = false
	brain_panel.anchor_left = 0.5
	brain_panel.anchor_right = 0.5
	brain_panel.anchor_top = 0.5
	brain_panel.anchor_bottom = 0.5
	brain_panel.offset_left = -360
	brain_panel.offset_right = 360
	brain_panel.offset_top = -240
	brain_panel.offset_bottom = 240
	brain_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.1, 0.08, 0.97), Color(0.5, 0.45, 0.25)))
	add_child(brain_panel)
	var v := VBoxContainer.new()
	brain_panel.add_child(v)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_bottom", 10)
	v.add_child(m)
	var inner := VBoxContainer.new()
	m.add_child(inner)
	var h := Label.new()
	h.text = "AI BRAIN — paste HANG_YPRES_BRAIN_V1 block"
	inner.add_child(h)
	brain_edit = TextEdit.new()
	brain_edit.custom_minimum_size = Vector2(680, 300)
	brain_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	inner.add_child(brain_edit)
	var row := HBoxContainer.new()
	inner.add_child(row)
	var apply := Button.new()
	apply.text = "APPLY PASTED BRAIN"
	apply.pressed.connect(func(): brain_apply.emit(brain_edit.text))
	row.add_child(apply)
	var reset := Button.new()
	reset.text = "RESET BRAIN"
	reset.pressed.connect(func(): brain_reset.emit())
	row.add_child(reset)
	var close := Button.new()
	close.text = "CLOSE"
	close.pressed.connect(func(): brain_panel.visible = false)
	row.add_child(close)


func _toggle_brain() -> void:
	brain_panel.visible = not brain_panel.visible


func push_log(text: String) -> void:
	_log_lines.append(text)
	if _log_lines.size() > 40:
		_log_lines = _log_lines.slice(_log_lines.size() - 40)
	log_label.text = "\n".join(_log_lines)


func set_strength(a: float, g: float, an: int, gn: int) -> void:
	strength_label.text = "ALLIES %.0f (%d)   |   GERMAN %.0f (%d)" % [a, an, g, gn]


func set_selection(units: Array) -> void:
	if units.is_empty():
		select_label.text = "No selection"
	else:
		select_label.text = "Selected: %d" % units.size()


func set_time(t: float) -> void:
	time_label.text = "T+%.0fs" % t


func set_hold(p: float) -> void:
	hold_bar.value = clampf(p, 0.0, 1.0)


func set_paused_ui(on: bool) -> void:
	if btn_pause:
		btn_pause.text = "RESUME" if on else "PAUSE"


func set_selfplay_ui(active: bool) -> void:
	if btn_selfplay:
		btn_selfplay.text = "■ STOP AI" if active else "▶ SELF-PLAY"


func set_brain_text(t: String) -> void:
	if brain_edit:
		brain_edit.text = t


func set_ai_status(t: String) -> void:
	if ai_status_label:
		ai_status_label.text = t


func show_victory(side: String, reason: String) -> void:
	victory_panel.visible = true
	victory_label.text = "%s VICTORY\n%s" % [side.to_upper(), reason]
