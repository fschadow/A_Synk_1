class_name TurnHud
extends Control
## Zeigt an, wer am Zug ist, wie viele Schritte noch uebrig sind, und hat den
## "Zug beenden"-Knopf. Beim Spielerwechsel auf demselben Geraet (Hotseat)
## erscheint ein Uebergabe-Bildschirm, damit der naechste Spieler bewusst
## uebernimmt. Im LAN-Spiel zusaetzlich: Restzeit des Zuges, wer danach dran
## ist, und ein Pausen-Hinweis, wenn der Spieler am Zug die Verbindung
## verloren hat (der Host entscheidet: warten oder KI).
## Veraendert den Spielstand nur ueber die GameSession.

## "Zur Figur" gedrueckt: die Welt soll die Kamera auf die aktive Figur setzen.
signal focus_requested
## "Charakter" gedrueckt: Charakterbogen zeigen.
signal sheet_requested
## "Handel" gedrueckt: Handel mit Spielern oeffnen.
signal trade_requested
## "Team" gedrueckt: Team-Fenster oeffnen.
signal team_requested
## Schalter "Erkundungsweite" (Ring um die Figur) umgelegt.
signal ring_toggled(on: bool)
## "Hauptmenü" gedrueckt: die Welt fragt erst nach ("Spiel verlassen?").
signal menu_requested
## Zug automatisch beenden, wenn alle Schritte verbraucht sind (an/aus).
var auto_end := false

var _session: GameSession
var _info: Label
var _clock_label: Label
var _clock_num: Label
var _hint: Label
var _hint_icons: Array = []
## Bildmodus: Label -> Bildzeile daneben (Text-Label bleibt fuer Text/Beides).
var _pics := {}
var _state: GameState
## [Knopf, Text, Taste] aller Knoepfe: Tastenkuerzel-Hinweise (nicht im Bildmodus) und Moduswechsel.
var _kbtns: Array = []
var _team_badge: Label
var _trade_badge: Label
var _goal_turns: HBoxContainer
var _notice_box: VBoxContainer
var _notice_pic: HBoxContainer
var _notice_on := false
var _notice_text := ""
var _notice_player := -1
var _overlay_pic: HBoxContainer
var _overlay_player := -1
var _pause_pic: HBoxContainer
var _end_pic: HBoxContainer
var _end_rank_rows: VBoxContainer
var _last_result: Dictionary = {}
var _end_button: Button
var _panel: PanelContainer
var _overlay: ColorRect
var _overlay_label: Label
var _hint_timer: SceneTreeTimer
var _pause_panel: PanelContainer
var _pause_label: Label
var _wait_button: Button
var _ai_button: Button
## Host hat "Weiter warten" gewaehlt (fuer diesen Spieler).
## Zuletzt angezeigter Spieler am Uebergabe-Bildschirm (LAN-Hotseat).
var _last_local := -1
var _season_label: Label
var _last_season := -2
var _weather_label: Label
var _last_weather := "-"
var _forecast_label: Label
var _vorrat_label: Label
var _trade_button: Button
var _team_button: Button
var _goal_box: HBoxContainer
var _goal_go: Button
var _end_overlay: ColorRect
var _end_label: Label
var _end_rank_scroll: ScrollContainer
var _end_rank: Label
var _mode_label: Label
## Seitenmenue ausblenden/einblenden (Knopf oben links am Menue / oben rechts in der Ecke).
var _hide_button: Button
var _settings_overlay: Control
var _drive_label: Label
var _drive_button: Button
var _takeover_button: Button
var _settings: SettingsPanel
var _show_button: Button
## Kindermodus (Anzeige.kinder): diese Knoepfe sind dann ausgeblendet.
var _sheet_button: Button
var _ring_button: CheckButton
var _auto_button: CheckButton
var _ping_button: CheckButton
## Gespeicherter Wert des Auto-Zugende-Schalters (im Kindermodus gilt "aus").
var _auto_saved := false
## "Du bist dran": Hinweis in der Bildschirmmitte + Pling (abschaltbar, gespeichert).
var _turn_notice: Label
var _notice_tween: Tween
var _ping: AudioStreamPlayer
var ping_on := true
const PING_SOUND := "res://assets/sounds/turn_ping.wav"
## Farbe je Spieler fuer die Spieler-Marke (Bildmodus: Figur + farbige Nummer).
const PLAYER_COLORS := [Color("3d8fd9"), Color("e0463a"), Color("5fb040"), Color("e8a820"),
	Color("a463c9"), Color("20b0a8"), Color("e8803a"), Color("d868a8")]


## Spieler-Marke fuer den Bildmodus: Figur + Nummer in der Spielerfarbe (Name = Tooltip).
static func badge(index: int, name: String, px := 26, font_size := 18) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.tooltip_text = name
	row.add_child(Toast.icon_rect("ui_spieler", px))
	var l := Label.new()
	l.text = str(index + 1)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", PLAYER_COLORS[index % PLAYER_COLORS.size()])
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.04, 0.9))
	l.add_theme_constant_override("outline_size", maxi(3, font_size / 5))
	row.add_child(l)
	return row


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.game_started.connect(_refresh)
		_session.move_applied.connect(func(_m, s): _refresh(s))
		_session.move_applied.connect(_on_find)
		_session.turn_started.connect(_on_turn_started)
		# move_rejected zeigt jetzt der Toast (world_control.gd), nicht mehr der Hinweis hier.
		_session.game_over.connect(_on_game_over)
	Net.lobby_changed.connect(_on_lobby_changed)
	Anzeige.changed.connect(_on_mode_changed)


func _on_lobby_changed() -> void:
	if _session and _session.state:
		_refresh(_session.state)


## true, solange der Uebergabe-Bildschirm offen ist: dann keine Eingabe in die Welt.
func is_blocking() -> bool:
	return _overlay.visible or _end_overlay.visible or _settings_overlay.visible or _settings_overlay.visible


## Einstellungen ueber dem Spiel oeffnen (Seitenmenue "Einstellungen").
func open_settings() -> void:
	_settings.refresh()
	_settings_overlay.visible = true


func close_settings() -> void:
	_settings_overlay.visible = false
	Glob.MouseOnUI = false


func is_settings_open() -> bool:
	return _settings_overlay.visible


## true, wenn der Bildschirmpunkt auf diesem HUD liegt (wichtig fuer Touch,
## wo es kein "Maus ist ueber dem Knopf" gibt).
func covers(screen_pos: Vector2) -> bool:
	return _overlay.visible or _end_overlay.visible \
		or (_panel.visible and _panel.get_global_rect().has_point(screen_pos)) \
		or (_show_button.visible and _show_button.get_global_rect().has_point(screen_pos)) \
		or (_pause_panel.visible and _pause_panel.get_global_rect().has_point(screen_pos))


## Seitenmenue aus-/einblenden (Einstellung wird gespeichert).
func set_panel_hidden(hide: bool) -> void:
	_panel.visible = not hide
	_show_button.visible = hide
	Glob.MouseOnUI = false
	Net.save_setting("hud_hidden", hide)


func is_panel_hidden() -> bool:
	return not _panel.visible


## Am PC das Tastenkuerzel hinter den Knopftext setzen ("Zug beenden  [E]"),
## am Handy und im Bildmodus nur den Text.
static func key_hint(text: String, key: String) -> String:
	return "%s  [%s]" % [text, key] if has_keyboard() and Anzeige.mode != Anzeige.BILD else text


static func has_keyboard() -> bool:
	return OS.has_feature("pc") and not OS.has_feature("mobile")


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_right = -16
	_panel.offset_left = -16
	_panel.offset_top = 16
	# Gleiche Optik wie die Rohstoffanzeige links: Pergament, braune Knoepfe.
	_panel.add_theme_stylebox_override("panel", MenuStyle.parchment(14, 10))
	_panel.theme = MenuStyle.parchment_theme()
	add_child(_panel)
	var box := VBoxContainer.new()
	# Auf kleinen Bildschirmen scrollt das Seitenmenue (unten Platz fuer die Leisten).
	MenuStyle.scroll(_panel, box, Vector2(48, 120))
	# Oben links: Menue ausblenden
	var top := HBoxContainer.new()
	box.add_child(top)
	_hide_button = Button.new()
	_btn(_hide_button, "ui_weiter", "▶ Ausblenden")
	MenuStyle.parchment_flat(_hide_button)
	_hide_button.pressed.connect(func(): set_panel_hidden(true))
	_hide_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	top.add_child(MenuStyle.touch(_hide_button))
	_info = Label.new()
	_pair(box, _info)
	_mode_label = Label.new()
	_mode_label.add_theme_color_override("font_color", Color("8a4b12"))
	_mode_label.visible = false
	_pair(box, _mode_label)
	_season_label = Label.new()
	_season_label.visible = false
	_season_label.add_theme_color_override("font_color", Color("2f5566"))
	_pair(box, _season_label)
	_weather_label = Label.new()
	_weather_label.visible = false
	_weather_label.add_theme_color_override("font_color", Color("2f5566"))
	_pair(box, _weather_label)
	_forecast_label = Label.new()
	_forecast_label.visible = false
	_forecast_label.add_theme_color_override("font_color", Color("2f5566"))
	_pair(box, _forecast_label)
	_vorrat_label = Label.new()
	_vorrat_label.visible = false
	_pair(box, _vorrat_label)
	_clock_label = Label.new()
	_clock_label.visible = false
	_pair(box, _clock_label)
	var clock_row: HBoxContainer = _pics[_clock_label]
	clock_row.add_child(Toast.icon_rect("st_uhr", 26))
	_clock_num = Label.new()
	_clock_num.add_theme_font_size_override("font_size", 20)
	clock_row.add_child(_clock_num)
	_end_button = Button.new()
	_btn(_end_button, "akt_zugende", "Zug beenden", "E", 40)
	_end_button.pressed.connect(func(): _session.request_end_turn())
	box.add_child(MenuStyle.touch(_end_button))
	# Gemerktes Ziel (ueber mehrere Runden): weiterlaufen oder loeschen
	_goal_box = HBoxContainer.new()
	_goal_box.add_theme_constant_override("separation", 6)
	_goal_box.visible = false
	box.add_child(_goal_box)
	_goal_go = Button.new()
	_btn(_goal_go, "feet", "Loslaufen")
	_goal_go.pressed.connect(func(): _session.request_continue_goal())
	_goal_box.add_child(MenuStyle.touch(_goal_go))
	_goal_turns = HBoxContainer.new()  # Bildmodus: Runden bis zum Ziel als Zahl
	_goal_turns.visible = false
	_goal_turns.alignment = BoxContainer.ALIGNMENT_CENTER
	_goal_box.add_child(_goal_turns)
	var goal_clear := Button.new()
	_btn(goal_clear, "st_nein", "Ziel löschen")
	goal_clear.pressed.connect(func(): _session.request_clear_goal())
	_goal_box.add_child(MenuStyle.touch(goal_clear))
	var focus := Button.new()
	_btn(focus, "ui_spieler", "Zur Figur", "Leertaste")
	focus.pressed.connect(func(): focus_requested.emit())
	focus.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(focus))
	_trade_button = Button.new()
	_btn(_trade_button, "akt_handeln", "Handel")
	_trade_badge = _count_badge(_trade_button)
	_trade_button.pressed.connect(func(): trade_requested.emit())
	_trade_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(_trade_button))
	_team_button = Button.new()
	_btn(_team_button, "ui_team", "Team")
	_team_badge = _count_badge(_team_button)
	_team_button.pressed.connect(func(): team_requested.emit())
	_team_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(_team_button))
	var sheet := Button.new()
	_sheet_button = sheet
	_btn(sheet, "ui_charakter", "Charakter", "I")
	sheet.pressed.connect(func(): sheet_requested.emit())
	sheet.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(sheet))
	# Vorraete stehen jetzt als Pips an den Feldern (ResourcePips), der Ring
	# zeigt die Erkundungsweite.
	var ring := CheckButton.new()
	_ring_button = ring
	_btn(ring, "ui_sicht", "Erkundungsweite")
	ring.button_pressed = true
	ring.toggled.connect(func(on): ring_toggled.emit(on))
	ring.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(ring))
	var auto := CheckButton.new()
	_auto_button = auto
	_btn(auto, "ui_auto", "Zug automatisch beenden")
	_auto_saved = bool(Net.load_setting("auto_end_turn", false))
	auto_end = _auto_saved
	auto.button_pressed = auto_end
	auto.toggled.connect(func(on):
		_auto_saved = on
		auto_end = on and not Anzeige.kinder
		Net.save_setting("auto_end_turn", on))
	auto.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(auto))
	var ping := CheckButton.new()
	_ping_button = ping
	_btn(ping, "ui_sound", "Pling, wenn ich dran bin")
	ping_on = bool(Net.load_setting("turn_ping", true))
	ping.button_pressed = ping_on
	ping.toggled.connect(func(on):
		ping_on = on
		Net.save_setting("turn_ping", on))
	ping.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(ping))
	# Drive-Spiel: Stand der Abfrage und Knopf zum sofortigen Abfragen.
	_drive_label = Label.new()
	_drive_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_drive_label.custom_minimum_size.x = 260
	_drive_label.add_theme_color_override("font_color", Color("2f4f6b"))
	_drive_label.visible = false
	_pair(box, _drive_label)
	_drive_button = Button.new()
	_btn(_drive_button, "ui_wolke", "Drive aktualisieren")
	_drive_button.visible = false
	_drive_button.pressed.connect(func(): Drive.sync_now())
	_drive_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(_drive_button))
	_takeover_button = Button.new()
	_btn(_takeover_button, "ui_ki", "KI übernimmt diesen Zug")
	_takeover_button.visible = false
	_takeover_button.pressed.connect(func(): Drive.take_over())
	_takeover_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(_takeover_button))
	Drive.status_changed.connect(func(t: String):
		_drive_label.text = "Drive: " + t
		(_pics[_drive_label] as Control).tooltip_text = _drive_label.text
		_takeover_button.visible = Drive.can_take_over())
	var opts := Button.new()
	_btn(opts, "ui_einstellungen", "Einstellungen")
	opts.pressed.connect(open_settings)
	opts.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(opts))
	var menu := Button.new()
	_btn(menu, "ui_beenden", "Hauptmenü", "Esc")
	MenuStyle.parchment_flat(menu)
	menu.pressed.connect(func(): menu_requested.emit())
	menu.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(menu))
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.x = 260
	_hint.add_theme_color_override("font_color", Color("a0401a"))
	_pair(box, _hint)
	_panel.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	_panel.mouse_exited.connect(func(): Glob.MouseOnUI = false)
	_end_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)

	# Oben rechts in der Ecke: Menue wieder einblenden (nur sichtbar, wenn ausgeblendet)
	_show_button = Button.new()
	_btn(_show_button, "ui_menue", "☰ Menü")
	_show_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_show_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_show_button.offset_right = -16
	_show_button.offset_left = -16
	_show_button.offset_top = 16
	_show_button.visible = false
	_show_button.theme = MenuStyle.parchment_theme()
	_show_button.pressed.connect(func(): set_panel_hidden(false))
	_show_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	_show_button.mouse_exited.connect(func(): Glob.MouseOnUI = false)
	add_child(MenuStyle.touch(_show_button))
	if bool(Net.load_setting("hud_hidden", false)):
		_panel.visible = false
		_show_button.visible = true
	_apply_kinder()

	# --- "Du bist dran" (Mitte, blendet sich aus) ---
	var ncenter := CenterContainer.new()
	ncenter.set_anchors_preset(Control.PRESET_FULL_RECT)
	ncenter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ncenter)
	_notice_box = VBoxContainer.new()
	_notice_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_box.visible = false
	ncenter.add_child(_notice_box)
	_notice_pic = HBoxContainer.new()
	_notice_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_pic.alignment = BoxContainer.ALIGNMENT_CENTER
	_notice_box.add_child(_notice_pic)
	_turn_notice = Label.new()
	_turn_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn_notice.add_theme_font_size_override("font_size", 44)
	_turn_notice.add_theme_color_override("font_color", MenuStyle.ACCENT)
	_turn_notice.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_turn_notice.add_theme_constant_override("outline_size", 10)
	_turn_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_notice.visible = false
	_notice_box.add_child(_turn_notice)
	_ping = AudioStreamPlayer.new()
	if ResourceLoader.exists(PING_SOUND):
		_ping.stream = load(PING_SOUND)
	_ping.volume_db = -4.0
	add_child(_ping)

	# --- Pause (LAN: Spieler am Zug hat keine Verbindung) ---
	_pause_panel = PanelContainer.new()
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_pause_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pause_panel.position.y = 16
	_pause_panel.visible = false
	add_child(_pause_panel)
	var pbox := VBoxContainer.new()
	pbox.add_theme_constant_override("separation", 8)
	_pause_panel.add_child(pbox)
	_pause_label = Label.new()
	_pause_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_label.add_theme_font_size_override("font_size", 20)
	pbox.add_child(_pause_label)
	_pause_pic = HBoxContainer.new()
	_pause_pic.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_pic.add_theme_constant_override("separation", 8)
	_pause_pic.visible = false
	pbox.add_child(_pause_pic)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	pbox.add_child(buttons)
	_wait_button = Button.new()
	_btn(_wait_button, "st_uhr", "Weiter warten")
	_wait_button.pressed.connect(func(): Net.cast_vote("wait"))
	buttons.add_child(MenuStyle.touch(_wait_button))
	_ai_button = Button.new()
	_btn(_ai_button, "ui_ki", "KI übernimmt")
	_ai_button.pressed.connect(func(): Net.cast_vote("ai"))
	buttons.add_child(MenuStyle.touch(_ai_button))

	# --- Einstellungen (ueber dem Spiel) ---
	_settings_overlay = Control.new()
	_settings_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.visible = false
	add_child(_settings_overlay)
	var spages := MenuStyle.screen(_settings_overlay, Color(0, 0, 0, 0.6))
	_settings = SettingsPanel.new()
	spages.add_child(_settings)
	_settings.closed.connect(close_settings)

	# --- Uebergabe-Bildschirm (Hotseat) ---
	_overlay = ColorRect.new()
	_overlay.color = Color(0, 0, 0, 0.8)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	add_child(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var obox := VBoxContainer.new()
	obox.add_theme_constant_override("separation", 24)
	center.add_child(obox)
	_overlay_pic = HBoxContainer.new()
	_overlay_pic.alignment = BoxContainer.ALIGNMENT_CENTER
	_overlay_pic.add_theme_constant_override("separation", 16)
	_overlay_pic.visible = false
	obox.add_child(_overlay_pic)
	_overlay_label = Label.new()
	_overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_label.add_theme_font_size_override("font_size", 32)
	obox.add_child(_overlay_label)
	var go := Button.new()
	_btn(go, "st_ok", "Los geht's", "", 48)
	go.add_theme_font_size_override("font_size", 28)
	go.pressed.connect(func(): _overlay.visible = false)
	obox.add_child(MenuStyle.touch(go))

	# --- Spielende ---
	_end_overlay = ColorRect.new()
	_end_overlay.color = Color(0, 0, 0, 0.85)
	_end_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_end_overlay.visible = false
	add_child(_end_overlay)
	var ecenter := CenterContainer.new()
	ecenter.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.add_child(ecenter)
	var ebox := VBoxContainer.new()
	ebox.add_theme_constant_override("separation", 24)
	ecenter.add_child(ebox)
	_end_label = Label.new()
	_end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_label.add_theme_font_size_override("font_size", 32)
	_end_label.add_theme_color_override("font_color", MenuStyle.ACCENT)
	_end_pic = HBoxContainer.new()
	_end_pic.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_pic.add_theme_constant_override("separation", 12)
	_end_pic.visible = false
	ebox.add_child(_end_pic)
	ebox.add_child(_end_label)
	_end_rank_scroll = ScrollContainer.new()
	_end_rank_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_end_rank_scroll.visible = false
	ebox.add_child(_end_rank_scroll)
	var rank_box := VBoxContainer.new()
	rank_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_end_rank_scroll.add_child(rank_box)
	_end_rank_rows = VBoxContainer.new()
	_end_rank_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_end_rank_rows.add_theme_constant_override("separation", 6)
	_end_rank_rows.visible = false
	rank_box.add_child(_end_rank_rows)
	_end_rank = Label.new()
	_end_rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_rank.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_end_rank.custom_minimum_size.x = 320
	_end_rank.add_theme_font_size_override("font_size", 22)
	_end_rank.add_theme_color_override("font_color", Color("f3e6c8"))
	rank_box.add_child(_end_rank)
	var look := Button.new()
	_btn(look, "ui_karte", "Karte ansehen")
	look.pressed.connect(func(): _end_overlay.visible = false)
	ebox.add_child(MenuStyle.touch(look))
	var to_menu := Button.new()
	_btn(to_menu, "ui_beenden", "Hauptmenü", "", 40)
	to_menu.add_theme_font_size_override("font_size", 24)
	to_menu.pressed.connect(func(): Glob.go_to_menu())
	ebox.add_child(MenuStyle.touch(to_menu))


func _process(_delta: float) -> void:
	var left := Net.time_left()
	var running := Net.clock_running()
	_clock_label.visible = left >= 0.0 and Anzeige.shows_text()
	(_pics[_clock_label] as Control).visible = left >= 0.0 and Anzeige.shows_icon()
	if left >= 0.0:
		var secs := int(ceil(left))
		_clock_label.text = "Zeit: %d:%02d%s" % [secs / 60, secs % 60, "" if running else " (angehalten)"]
		var color: Color = Color("b02818") if left <= 10.0 and running else MenuStyle.PARCHMENT_TEXT
		_clock_label.add_theme_color_override("font_color", color)
		_clock_num.text = "%d:%02d" % [secs / 60, secs % 60]
		_clock_num.add_theme_color_override("font_color", color)
		(_pics[_clock_label] as Control).modulate.a = 1.0 if running else 0.5
		(_pics[_clock_label] as Control).tooltip_text = _clock_label.text


# --- Hilfen fuer Bild-/Textmodus ---


## Knopf nach Anzeige-Modus belegen; mit key: Tastenkuerzel-Hinweis (nur Text-Modi, PC).
func _btn(b: Button, icon: String, text: String, key := "", px := 32) -> Button:
	_kbtns.append([b, text, key])
	Anzeige.apply(b, icon, key_hint(text, key) if key != "" else text, px)
	return b


## Label + Bildzeile daneben: Text-Label (Text/Beides) und Bildzeile (Bild/Beides).
func _pair(box: Container, l: Label) -> void:
	box.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.visible = false
	box.add_child(row)
	_pics[l] = row


## Zeile zeigen/verstecken. build(row) fuellt die Bildzeile; ohne build (oder ohne
## Bild) bleibt der Text auch im Bildmodus sichtbar.
func _show_pair(l: Label, on: bool, build := Callable()) -> void:
	var row: HBoxContainer = _pics[l]
	for c in row.get_children():
		c.queue_free()
		row.remove_child(c)
	var pic := on and Anzeige.shows_icon() and build.is_valid()
	l.visible = on and (Anzeige.shows_text() or not pic)
	row.visible = pic
	if pic:
		build.call(row)
		row.tooltip_text = l.text


func _num(text: String, size := 20, color := MenuStyle.PARCHMENT_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Kleine rote Zaehl-Plakette in der Knopfecke (nur Bildmodus, sagt "N neu").
func _count_badge(b: Button) -> Label:
	var l := Label.new()
	l.visible = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color.WHITE)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("d02a1c")
	style.set_corner_radius_all(10)
	style.content_margin_left = 6
	style.content_margin_right = 6
	l.add_theme_stylebox_override("normal", style)
	l.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l.offset_top = 2
	l.offset_right = -2
	b.add_child(l)
	return l


func _set_badge(l: Label, n: int) -> void:
	l.text = str(n)
	l.visible = n > 0 and Anzeige.mode == Anzeige.BILD


func _season_id(season: int) -> String:
	return ["fruehling", "sommer", "herbst", "winter"][clampi(season, 0, 3)]


## Kindermodus: Experten-Knoepfe (Charakter, Handel, Team, Erkundungsweite,
## Auto-Zugende, Pling, Ausblenden) aus; sonst wie bisher. Regeln unveraendert.
func _apply_kinder() -> void:
	var kids := Anzeige.kinder
	for b in [_sheet_button, _ring_button, _auto_button, _ping_button, _hide_button]:
		b.visible = not kids
	auto_end = _auto_saved and not kids
	if kids and not _panel.visible:
		set_panel_hidden(false)
	if kids:
		_trade_button.visible = false
		_team_button.visible = false
	elif _state != null:
		_team_button.visible = _state.players.size() > 1
		_trade_button.visible = _state.players.size() > 1


func _on_mode_changed() -> void:
	_apply_kinder()
	# Jeden Knopf selbst nachziehen (Anzeige.apply verbindet nur den ersten zuverlaessig).
	for r in _kbtns:
		var b: Button = r[0]
		if is_instance_valid(b):
			Anzeige.retext(b, key_hint(r[1], r[2]) if r[2] != "" else str(b.get_meta("an_text", r[1])))
	if _state != null:
		_refresh(_state)
	_render_notice()
	_build_overlay_pic()
	_update_hint()
	if not _last_result.is_empty() and _session != null and _session.state != null:
		_render_end(_session.state, _last_result)


func _exit_tree() -> void:
	if Anzeige.changed.is_connected(_on_mode_changed):
		Anzeige.changed.disconnect(_on_mode_changed)


func _refresh(state: GameState) -> void:
	_state = state
	var drive_on := Drive.is_active()
	_drive_button.visible = drive_on
	_takeover_button.visible = Drive.can_take_over()
	if drive_on and _drive_label.text == "":
		_drive_label.text = "Drive: " + Drive.status
	_show_pair(_drive_label, drive_on, func(row): row.add_child(Toast.icon_rect("ui_wolke", 26)))
	var me := state.current()
	var who: String = me["name"]
	var group := state.group(state.turn_player)
	if group.size() > 1:
		var names := []
		for i in group:
			names.append(state.players[i]["name"] + (" ✓" if state.players[i].get("done", false) else ""))
		who = "Team %s (%s)" % [state.team_of(state.turn_player), ", ".join(names)]
	var next := -1
	if Net.is_active():
		if group.size() > 1:
			pass
		elif Net.has_remote_players() and Net.controls(state.current_player):
			who += " (du)"
		elif Net.is_ai(state.current_player):
			who += " (KI)"
		next = state.turn_player
		for step in range(1, state.players.size() + 1):
			var c := (state.turn_player + step) % state.players.size()
			if state.group(c).min() == c:
				next = c
				break
		_info.text = "Runde %d · %s ist dran\nNoch %d Schritte · %d Aktionen · danach: %s" % [
			state.round_number, who, me["steps_left"], me["actions_left"], state.players[next]["name"]]
	else:
		_info.text = "Runde %d · %s ist dran\nNoch %d Schritte · %d Aktionen" % [
			state.round_number, who, me["steps_left"], me["actions_left"]]
	_show_pair(_info, true, func(row): _build_info_pic(row, state, group, next))
	_end_button.disabled = not Net.controls(state.current_player) or not state.is_active(state.current_player) or Net.is_paused(state)
	var invites := TeamDialog.invites_for(state, Net.viewer(state)).size()
	Anzeige.retext(_team_button, "Team (%d neu)" % invites if invites > 0 else "Team")
	_set_badge(_team_badge, invites)
	_team_button.visible = state.players.size() > 1 and not Anzeige.kinder
	var offers := Trade.open_to(state, state.current_player).size()
	Anzeige.retext(_trade_button, "Handel (%d neu)" % offers if offers > 0 else "Handel")
	_set_badge(_trade_badge, offers)
	_trade_button.visible = state.players.size() > 1 and not Anzeige.kinder
	_refresh_goal(state)
	_refresh_mode(state)
	_refresh_season(state)
	_refresh_extras(state)
	_refresh_pause(state)


## Bildmodus: Runde, wer ist dran (Team: alle mit Haken), Schritte, Aktionen, danach.
func _build_info_pic(row: HBoxContainer, state: GameState, group: Array, next: int) -> void:
	var me := state.current()
	var v := VBoxContainer.new()
	row.add_child(v)
	var l1 := HBoxContainer.new()
	l1.add_theme_constant_override("separation", 6)
	v.add_child(l1)
	l1.add_child(Toast.icon_rect("st_runde", 26))
	l1.add_child(_num(str(state.round_number)))
	if group.size() > 1:
		l1.add_child(Toast.icon_rect("ui_team", 26))
		for i in group:
			l1.add_child(badge(i, state.players[i]["name"], 24, 18))
			if state.players[i].get("done", false):
				l1.add_child(Toast.icon_rect("st_ok", 18))
	else:
		l1.add_child(badge(state.current_player, me["name"], 26, 20))
		if Net.is_active() and Net.is_ai(state.current_player):
			l1.add_child(Toast.icon_rect("ui_ki", 24))
	var l2 := HBoxContainer.new()
	l2.add_theme_constant_override("separation", 8)
	v.add_child(l2)
	if int(me["steps_left"]) > 0:
		l2.add_child(Anzeige.count("feet", int(me["steps_left"]), "Schritte", 22, 18, MenuStyle.PARCHMENT_TEXT))
	else:
		l2.add_child(Toast.icon_rect("feet", 22, Color(1, 1, 1, 0.3)))
	var total := maxi(state.action_points(state.current_player), int(me["actions_left"]))
	var pips := Anzeige.pips("st_aktionspunkt", "st_aktionspunkt_leer", int(me["actions_left"]), total, 24)
	pips.tooltip_text = "Aktionen: %d" % int(me["actions_left"])
	l2.add_child(pips)
	if next >= 0 and next != state.current_player:
		var l3 := HBoxContainer.new()
		l3.add_theme_constant_override("separation", 6)
		v.add_child(l3)
		l3.add_child(Toast.icon_rect("ui_weiter", 22))
		l3.add_child(badge(next, state.players[next]["name"], 22, 16))


## Modus und Fortschritt zum Ziel (Ruf, Punkte, Runden).
func _refresh_mode(state: GameState) -> void:
	var mode := GameModes.get_mode(str(state.settings.get("mode", GameModes.FREI)))
	var win: Dictionary = state.settings.get("win", {})
	var parts := [mode["name"]]
	var me := state.players[ResourcePips.viewer(state)]
	match str(win.get("type", "none")):
		"ruf":
			parts.append("Ruf %d/%d" % [GameModes.ruf(me), int(win.get("target", 5))])
		"points":
			parts.append("%d Punkte" % GameModes.points(me))
		"coop":
			var total := 0
			for p in state.players:
				total += GameModes.ruf(p)
			parts.append("Aufträge %d/%d" % [total, int(win.get("target", 6))])
	if int(win.get("rounds", 0)) > 0:
		parts.append("Runde %d/%d" % [state.round_number, int(win["rounds"])])
	_mode_label.text = " · ".join(parts)
	var on := str(state.settings.get("mode", GameModes.FREI)) != GameModes.FREI or int(win.get("rounds", 0)) > 0
	_show_pair(_mode_label, on, func(row):
		var wtype := str(win.get("type", "none"))
		var target := int(win.get("target", 5))
		if wtype == "ruf":
			row.add_child(Anzeige.pips("st_stern", "st_stern_leer", mini(GameModes.ruf(me), target), target, 22))
		elif wtype == "points":
			row.add_child(Toast.icon_rect("st_punkte", 26))
			row.add_child(_num(str(GameModes.points(me))))
		elif wtype == "coop":
			var done := 0
			for p in state.players:
				done += GameModes.ruf(p)
			row.add_child(Toast.icon_rect("akt_auftrag", 26))
			row.add_child(_num("%d/%d" % [done, int(win.get("target", 6))]))
		if int(win.get("rounds", 0)) > 0:
			row.add_child(Toast.icon_rect("st_runde", 26))
			row.add_child(_num("%d/%d" % [state.round_number, int(win["rounds"])])))


func _on_game_over(result: Dictionary) -> void:
	var title := "Spiel vorbei"
	if result["team"]:
		title = "Geschafft!"
	elif result["lost"]:
		title = "Leider verloren"
	elif result["winner"] >= 0:
		title = "%s gewinnt!" % GameRules.winner_label(_session.state, result["winner"])
	_end_label.text = "%s
%s" % [title, result["reason"]]
	_last_result = result
	_render_end(_session.state, result)
	_overlay.visible = false
	_end_overlay.visible = true


## Endbildschirm nach Modus: Text wie bisher, oder Bild (Pokal/Sieger) + Rangliste in Bildern.
func _render_end(state: GameState, result: Dictionary) -> void:
	var rank := end_ranking(state, result)
	var rows := _ranking(state, result)
	var pic := Anzeige.shows_icon()
	_end_label.visible = Anzeige.shows_text() or not pic
	_end_rank.text = rank
	_end_rank.visible = Anzeige.shows_text() or not pic
	_end_rank_scroll.visible = rank != ""
	var need_y := 30.0 * rank.count("\n") + 30.0
	if pic and not rows.is_empty() and not Anzeige.shows_text():
		need_y = 50.0 * rows.size() + 10.0
	_end_rank_scroll.custom_minimum_size.y = minf(150.0 if not pic else 200.0, need_y) if rank != "" else 0.0
	for c in _end_pic.get_children():
		c.queue_free()
		_end_pic.remove_child(c)
	for c in _end_rank_rows.get_children():
		c.queue_free()
		_end_rank_rows.remove_child(c)
	_end_pic.visible = pic
	_end_rank_rows.visible = pic and not rows.is_empty()
	if not pic:
		return
	_end_pic.tooltip_text = _end_label.text
	if result.get("team", false):
		_end_pic.add_child(Toast.icon_rect("st_pokal", 72))
		_end_pic.add_child(Toast.icon_rect("ui_team", 56))
	elif result.get("lost", false):
		_end_pic.add_child(Toast.icon_rect("st_nein", 72))
	elif int(result.get("winner", -1)) >= 0:
		_end_pic.add_child(Toast.icon_rect("st_pokal", 72))
		for i in state.group(int(result["winner"])):
			_end_pic.add_child(badge(i, state.players[i]["name"], 56, 40))
	else:
		_end_pic.add_child(Toast.icon_rect("ui_beenden", 64))
	for r in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(_num("%d." % int(r["platz"]), 24, Color("f3e6c8")))
		row.add_child(badge(int(r["index"]), state.players[int(r["index"])]["name"], 34, 24))
		var icon: String = {"siege": "st_pokal", "ruf": "st_stern", "punkte": "st_punkte"}[r["kind"]]
		var unit_name: String = {"siege": "Siege", "ruf": "Ruf", "punkte": "Punkte"}[r["kind"]]
		row.add_child(Anzeige.count(icon, int(r["n"]), unit_name, 28, 22, Color("f3e6c8")))
		_end_rank_rows.add_child(row)


## Rangliste fuers Spielende, eine Zeile je Spieler ("1. Name – 3 Siege"), nach
## Platz sortiert, gleicher Wert = gleiche Platznummer. Abenteuer: result["platz"]
## (Siege); Ruf-Ziel: Ruf; sonst Punkte. Ohne Rangliste (Koop, Gleichstand ohne
## Wertung) "".
static func end_ranking(state: GameState, result: Dictionary) -> String:
	var lines := []
	for r in _ranking(state, result):
		var n := int(r["n"])
		var unit := ""
		match str(r["kind"]):
			"siege":
				unit = "%d %s" % [n, "Sieg" if n == 1 else "Siege"]
			"ruf":
				unit = "%d Ruf" % n
			_:
				unit = "%d Punkte" % n
		lines.append("%d. %s – %s" % [int(r["platz"]), state.players[int(r["index"])]["name"], unit])
	return "\n".join(lines)


## Rangliste als Daten: [{platz, index, kind ("siege"|"ruf"|"punkte"), n}], nach Platz sortiert.
static func _ranking(state: GameState, result: Dictionary) -> Array:
	if state == null or state.players.is_empty():
		return []
	var platz: Dictionary
	var kind := "punkte"
	if result.has("platz"):
		platz = result["platz"]
		kind = "siege"
	else:
		var type := str(state.settings.get("win", {}).get("type", "none"))
		if type == "coop" or result.get("team", false) or result.get("lost", false):
			return []
		if type == "ruf":
			platz = GameRules.placement(state, func(p): return GameModes.ruf(p))
			kind = "ruf"
		else:
			platz = GameRules.placement(state, func(p): return GameModes.points(p))
	var order := range(state.players.size())
	order.sort_custom(func(a, b): return int(platz[a]) < int(platz[b]) or (int(platz[a]) == int(platz[b]) and a < b))
	var out := []
	for i in order:
		var p: Dictionary = state.players[i]
		var n := GameModes.siege(p) if kind == "siege" else GameModes.ruf(p) if kind == "ruf" else GameModes.points(p)
		out.append({"platz": int(platz[i]), "index": i, "kind": kind, "n": n})
	return out


func _refresh_goal(state: GameState) -> void:
	var goal = state.current().get("goal")
	_goal_box.visible = goal != null and Net.controls(state.current_player) and _session.map != null
	if not _goal_box.visible:
		return
	var plan := GameRules.plan_route(state, _session.map, state.current_player, goal)
	for c in _goal_turns.get_children():
		c.queue_free()
		_goal_turns.remove_child(c)
	if plan.is_empty():
		Anzeige.retext(_goal_go, "Ziel nicht erreichbar", "st_nein")
		_goal_go.disabled = true
		_goal_turns.visible = false
		return
	var turns: int = plan["turns"]
	_goal_go.disabled = plan["segments"][0].is_empty()
	Anzeige.retext(_goal_go, "Loslaufen (noch %d %s)" % [turns, "Runde" if turns == 1 else "Runden"], "feet")
	_goal_turns.visible = Anzeige.mode == Anzeige.BILD
	if _goal_turns.visible:
		_goal_turns.add_child(Toast.icon_rect("st_runde", 22))
		_goal_turns.add_child(_num(str(turns), 20))
		_goal_turns.tooltip_text = _goal_go.tooltip_text


## Sternwarte: Wetter der naechsten Runde. Koop: Stand des Winterbedarfs der Doerfer.
func _refresh_extras(state: GameState) -> void:
	var forecast := Buildings.forecast_weather(state, ResourcePips.viewer(state))
	if forecast != "":
		_forecast_label.text = "Morgen: %s" % Weather.NAMES.get(forecast, "?")
	_show_pair(_forecast_label, forecast != "", func(row):
		row.add_child(Toast.icon_rect("bau_sternwarte", 26))
		row.add_child(Toast.icon_rect("ui_weiter", 18))
		row.add_child(Toast.icon_rect(Icons.weather(forecast), 28)))
	var need := DorfVorrat.required(state)
	var on := DorfVorrat.is_on(state) and need > 0
	var covered := DorfVorrat.covered_count(state) if on else 0
	if on:
		_vorrat_label.text = "Winterbedarf: %d von %d Dörfern gedeckt" % [covered, need]
	_show_pair(_vorrat_label, on, func(row):
		row.add_child(Toast.icon_rect("jahr_winter", 26))
		for i in need:
			row.add_child(Toast.icon_rect("ui_dorf", 24, Color.WHITE if i < covered else Color(1, 1, 1, 0.3))))


func _refresh_season(state: GameState) -> void:
	var season := state.season()
	if season < 0:
		_show_pair(_season_label, false)
		return
	var length := int(state.settings.get("season_length", 0))
	var left := length - ((state.round_number - 1) % length)
	var name: String = Terrain.SEASON_NAMES[season]
	if season == Terrain.WINTER:
		name = Terrain.WINTER_NAMES[state.winter_level()].capitalize()
	_season_label.text = "%s · Jahr %d · noch %d %s" % [name, state.year() + 1, left, "Runde" if left == 1 else "Runden"]
	_show_pair(_season_label, true, func(row):
		row.add_child(Toast.icon_rect(Icons.season(_season_id(season)), 30))
		row.add_child(Anzeige.count("st_runde", left, "Runden", 18, 16, MenuStyle.PARCHMENT_TEXT)))
	if _last_season != -2 and season != _last_season:
		_show_hint(_season_message(season, state.winter_level()), 6.0, [Icons.season(_season_id(season))])
	_last_season = season
	# Wetter (und Vorhersage mit Eulen-Begleiter)
	var w := state.weather()
	var text := "Wetter: %s" % Weather.NAMES.get(w, "?")
	var with_forecast: bool = Specs.ability(state.current())["forecast"] or Specs.level(state, state.current_player, Specs.SAGE) >= 1
	if with_forecast:
		text += " · bald: %s" % Weather.NAMES.get(state.forecast(), "?")
	_weather_label.text = text
	_show_pair(_weather_label, true, func(row):
		row.add_child(Toast.icon_rect(Icons.weather(w), 30))
		if with_forecast:
			row.add_child(Toast.icon_rect("ui_weiter", 18))
			row.add_child(Toast.icon_rect(Icons.weather(state.forecast()), 28)))
	if _last_weather != "-" and w != _last_weather and _last_season == season:
		_show_hint(_weather_message(w), 4.0, [Icons.weather(w)])
	_last_weather = w


static func _weather_message(w: String) -> String:
	match w:
		Weather.RAIN:
			return "Es regnet – Sumpf und Flüsse sind mühsamer."
		Weather.STORM:
			return "Sturm! Hügel und Gebirge kosten mehr Schritte, die Sicht ist schlechter."
		Weather.SNOW:
			return "Es schneit – Wald, Hügel und Gebirge sind mühsamer."
		Weather.BLIZZARD:
			return "Schneesturm! Jedes Feld kostet mehr, das Gebirge kaum passierbar."
		Weather.FOG:
			return "Dichter Nebel – du siehst kaum etwas."
		Weather.DROUGHT:
			return "Dürre – Flüsse sind leicht zu durchqueren, Teiche trocknen aus."
	return "Die Sonne scheint."


static func _season_message(season: int, winter: int) -> String:
	match season:
		Terrain.SPRING:
			return "Der Frühling beginnt – die Bäume blühen, das Eis taut."
		Terrain.SUMMER:
			return "Der Sommer beginnt – jetzt kann man schwimmen, die Bäume tragen Obst."
		Terrain.AUTUMN:
			return "Der Herbst beginnt – zu kalt zum Schwimmen, Laub fällt."
	return ["Ein milder Winter beginnt – nur Teiche frieren zu.",
		"Der Winter beginnt – Teiche, Seen und Flüsse frieren zu.",
		"Ein harter Winter beginnt – sogar das seichte Meer friert zu."][winter]


func _refresh_pause(state: GameState) -> void:
	var pic := Anzeige.shows_icon()
	for c in _pause_pic.get_children():
		c.queue_free()
		_pause_pic.remove_child(c)
	if Net.is_reconnecting():
		_pause_panel.visible = true
		_pause_label.text = "Verbindung zum Host weg – verbinde neu …"
		_wait_button.visible = false
		_ai_button.visible = false
		_pause_label.visible = Anzeige.shows_text()
		_pause_pic.visible = pic
		_pause_pic.tooltip_text = _pause_label.text
		if pic:
			_pause_pic.add_child(Toast.icon_rect("st_warnung", 44))
			_pause_pic.add_child(Toast.icon_rect("ui_lan", 44))
		return
	var paused := Net.is_paused(state)
	_pause_panel.visible = paused
	if not paused:
		return
	var who: String = state.current()["name"]
	var result := Net.vote_result(state)
	var mine := Net.my_vote(state)
	var count := Net.vote_count(state)
	if result == "wait":
		_pause_label.text = "Warte auf %s … (Mehrheit: warten)" % who
	else:
		_pause_label.text = "%s hat die Verbindung verloren.\nWarten oder KI spielen lassen, bis %s zurück ist?\n%d von %d Stimmen%s" % [
			who, who, count[0], count[1], "" if mine == "" else (" · du: " + ("warten" if mine == "wait" else "KI"))]
	_pause_label.visible = Anzeige.shows_text()
	_pause_pic.visible = pic
	_pause_pic.tooltip_text = _pause_label.text
	if pic:
		if result == "wait":
			_pause_pic.add_child(Toast.icon_rect("st_uhr", 44))
			_pause_pic.add_child(badge(state.current_player, who, 40, 28))
		else:
			_pause_pic.add_child(Toast.icon_rect("st_warnung", 44))
			_pause_pic.add_child(Toast.icon_rect("ui_lan", 44))
			_pause_pic.add_child(badge(state.current_player, who, 40, 28))
			_pause_pic.add_child(_num("%d/%d" % [count[0], count[1]], 28, Color.WHITE))
			if mine != "":
				_pause_pic.add_child(Toast.icon_rect("st_uhr" if mine == "wait" else "ui_ki", 32))
	_wait_button.visible = mine != "wait"
	_ai_button.visible = mine != "ai"


func _on_turn_started(player_index: int, state: GameState) -> void:
	_refresh(state)
	_set_hint("", [])
	var offers := Trade.open_to(state, player_index).size()
	if Anzeige.kinder:
		pass  # Kindermodus: keine Hinweise auf Handel/Charakterblatt (ausgeblendet)
	elif offers > 0 and Net.controls(player_index):
		_show_hint("%s hat %d Handelsangebot%s – siehe „Handel“." % [state.players[player_index]["name"], offers,
			"" if offers == 1 else "e"], 5.0, [{"badge": player_index, "name": state.players[player_index]["name"]}, ["akt_handeln", offers]])
	elif Net.controls(player_index):
		# Fortschritt: Attributpunkt oder neuer Pfad bereit
		var me := state.players[player_index]
		var paths := Specs.available(state, player_index)
		if not paths.is_empty():
			_show_hint("Neue Spezialisierung wählbar: %s – siehe „Charakter“." % Specs.path(paths[0])["name"], 5.0,
				["ui_charakter", "st_stern"])
		elif not Specs.ready_pairs(me).is_empty():
			_show_hint("Erfahrung voll: ein Attributpunkt wartet – siehe „Charakter“.", 5.0, ["ui_charakter", "ui_plus"])
	var show := false
	if Net.is_active():
		# Nur wenn auf DIESEM Geraet mehrere Spieler sitzen und jetzt ein anderer dran ist.
		if Net.controls(player_index):
			show = Net.local_player_count() > 1 and player_index != _last_local
			_last_local = player_index
	else:
		show = state.players.size() > 1
	if show:
		_overlay_label.text = "%s ist dran\nGib das Gerät weiter." % state.current()["name"]
		_overlay_player = player_index
		_build_overlay_pic()
		_overlay.visible = true
	if _my_turn_now(state, player_index):
		notify_my_turn(state.players[player_index]["name"], player_index)


## Uebergabe-Bildschirm: Text oder Bild (Hand + wer jetzt dran ist).
func _build_overlay_pic() -> void:
	for c in _overlay_pic.get_children():
		c.queue_free()
		_overlay_pic.remove_child(c)
	var pic := Anzeige.shows_icon() and _overlay_player >= 0 and _state != null \
		and _overlay_player < _state.players.size()
	_overlay_label.visible = Anzeige.shows_text() or not pic
	_overlay_pic.visible = pic
	if pic:
		var nm: String = _state.players[_overlay_player]["name"]
		_overlay_pic.tooltip_text = _overlay_label.text
		_overlay_pic.add_child(Toast.icon_rect("ui_hand", 72))
		_overlay_pic.add_child(Toast.icon_rect("ui_weiter", 40))
		_overlay_pic.add_child(badge(_overlay_player, nm, 72, 48))


## Ist jetzt jemand dran, den DIESES Geraet steuert (auch ein Teammitglied),
## und kein KI-Spieler?
func _my_turn_now(state: GameState, player_index: int) -> bool:
	if state.players.size() <= 1 or _end_overlay.visible:
		return false
	for i in state.group(player_index):
		if Net.controls(i) and not Net.is_ai(i):
			return true
	return false


## Hinweis "Du bist dran" in der Bildschirmmitte + Pling (wenn eingeschaltet).
## player_index (optional): im Bildmodus die Spieler-Marke dazu.
func notify_my_turn(player_name: String, player_index := -1) -> void:
	var several := not Net.is_active() or Net.local_player_count() > 1
	_notice_text = ("Du bist dran: %s" % player_name) if several else "Du bist dran!"
	_notice_player = player_index if several else -1
	_notice_on = true
	_render_notice()
	_notice_box.modulate.a = 1.0
	if _notice_tween:
		_notice_tween.kill()
	_notice_tween = create_tween()
	_notice_tween.tween_interval(1.6)
	_notice_tween.tween_property(_notice_box, "modulate:a", 0.0, 0.6)
	_notice_tween.tween_callback(func():
		_notice_on = false
		_render_notice())
	if ping_on and _ping.stream != null:
		_ping.play()


func _render_notice() -> void:
	_turn_notice.text = _notice_text
	for c in _notice_pic.get_children():
		c.queue_free()
		_notice_pic.remove_child(c)
	var pic := _notice_on and Anzeige.shows_icon()
	_notice_box.visible = _notice_on
	_turn_notice.visible = _notice_on and Anzeige.shows_text()
	_notice_pic.visible = pic
	if pic:
		_notice_pic.tooltip_text = _notice_text
		if _notice_player >= 0:
			var nm: String = _state.players[_notice_player]["name"] if _state != null and _notice_player < _state.players.size() else ""
			_notice_pic.add_child(badge(_notice_player, nm, 72, 56))
		else:
			_notice_pic.add_child(Toast.icon_rect("ui_spieler", 72))
		_notice_pic.add_child(Toast.icon_rect("ui_weiter", 48))


## Fuer Tests: Text des Hinweises ("" = nicht sichtbar).
func turn_notice_text() -> String:
	return _notice_text if _notice_on else ""


## Fund an einem besonderen Ort melden (nur dem, der ihn gemacht hat).
func _on_find(move: Dictionary, state: GameState) -> void:
	if move.get("type") != GameRules.TYPE_INVESTIGATE or not Net.controls(int(move["player"])):
		return
	var f := Sites.find(state, move["target"], move["kind"])
	var icons: Array = []
	var site := Icons.place(str(move["kind"]))
	icons.append(site if Icons.has(site) else "ui_info")
	icons.append("st_ok")
	for item in f["items"]:
		icons.append([Icons.item(str(item)), int(f["items"][item])])
	if not f["reveal"].is_empty():
		icons.append("ui_karte")
	_show_hint("%s: %s\nGefunden: %s" % [Sites.site_name(move["kind"]), f["text"], Sites.find_summary(f)], 6.0, icons)


## Hinweis zeigen. icons (optional): Symbolkette fuer den Bildmodus. Fehlt sie, wird
## sie aus dem Satz abgeleitet; findet sich nichts, bleibt der Satz als Text stehen.
func show_hint(text: String, seconds := 2.5, icons: Array = []) -> void:
	if icons.is_empty() and text.begins_with("Das Dorf ist "):
		# "Das Dorf ist N Runden entfernt – Weg gemerkt."
		var n := int(text.get_slice(" ", 3))
		icons = ["ui_dorf", ["st_runde", n], "ui_ziel"] if n > 0 else ["ui_dorf", "ui_ziel"]
	_show_hint(text, seconds, icons)


func _show_hint(reason: String, seconds := 2.5, icons: Array = []) -> void:
	_set_hint(reason, icons)
	_hint_timer = get_tree().create_timer(seconds)
	var t := _hint_timer
	t.timeout.connect(func(): if _hint_timer == t: _set_hint("", []))


func _set_hint(text: String, icons: Array) -> void:
	_hint.text = text
	_hint_icons = icons
	_update_hint()


func _update_hint() -> void:
	var row: HBoxContainer = _pics[_hint]
	for c in row.get_children():
		c.queue_free()
		row.remove_child(c)
	var icons := _hint_icons
	if icons.is_empty() and _hint.text != "" and Anzeige.shows_icon():
		icons = Toast.symbols(_hint.text)
	var pic := _hint.text != "" and Anzeige.shows_icon() and not icons.is_empty()
	_hint.visible = Anzeige.shows_text() or (_hint.text != "" and not pic)
	row.visible = pic
	if pic:
		row.add_child(Toast.chain(icons, 32, _hint.text))
		row.tooltip_text = _hint.text
