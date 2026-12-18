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
var _hint: Label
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
## "Du bist dran": Hinweis in der Bildschirmmitte + Pling (abschaltbar, gespeichert).
var _turn_notice: Label
var _notice_tween: Tween
var _ping: AudioStreamPlayer
var ping_on := true
const PING_SOUND := "res://assets/sounds/turn_ping.wav"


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
## am Handy nur den Text.
static func key_hint(text: String, key: String) -> String:
	return "%s  [%s]" % [text, key] if has_keyboard() else text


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
	_hide_button.text = "▶ Ausblenden"
	MenuStyle.parchment_flat(_hide_button)
	_hide_button.tooltip_text = "Seitenmenü ausblenden"
	_hide_button.pressed.connect(func(): set_panel_hidden(true))
	_hide_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	top.add_child(MenuStyle.touch(_hide_button))
	_info = Label.new()
	box.add_child(_info)
	_mode_label = Label.new()
	_mode_label.add_theme_color_override("font_color", Color("8a4b12"))
	_mode_label.visible = false
	box.add_child(_mode_label)
	_season_label = Label.new()
	_season_label.visible = false
	_season_label.add_theme_color_override("font_color", Color("2f5566"))
	box.add_child(_season_label)
	_weather_label = Label.new()
	_weather_label.visible = false
	_weather_label.add_theme_color_override("font_color", Color("2f5566"))
	box.add_child(_weather_label)
	_forecast_label = Label.new()
	_forecast_label.visible = false
	_forecast_label.add_theme_color_override("font_color", Color("2f5566"))
	box.add_child(_forecast_label)
	_vorrat_label = Label.new()
	_vorrat_label.visible = false
	box.add_child(_vorrat_label)
	_clock_label = Label.new()
	_clock_label.visible = false
	box.add_child(_clock_label)
	_end_button = Button.new()
	_end_button.text = key_hint("Zug beenden", "E")
	_end_button.pressed.connect(func(): _session.request_end_turn())
	box.add_child(MenuStyle.touch(_end_button))
	# Gemerktes Ziel (ueber mehrere Runden): weiterlaufen oder loeschen
	_goal_box = HBoxContainer.new()
	_goal_box.add_theme_constant_override("separation", 6)
	_goal_box.visible = false
	box.add_child(_goal_box)
	_goal_go = Button.new()
	_goal_go.text = "Loslaufen"
	_goal_go.pressed.connect(func(): _session.request_continue_goal())
	_goal_box.add_child(MenuStyle.touch(_goal_go))
	var goal_clear := Button.new()
	goal_clear.text = "Ziel löschen"
	goal_clear.pressed.connect(func(): _session.request_clear_goal())
	_goal_box.add_child(MenuStyle.touch(goal_clear))
	var focus := Button.new()
	focus.text = key_hint("Zur Figur", "Leertaste")
	focus.pressed.connect(func(): focus_requested.emit())
	focus.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(focus))
	_trade_button = Button.new()
	_trade_button.text = "Handel"
	_trade_button.pressed.connect(func(): trade_requested.emit())
	_trade_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(_trade_button))
	_team_button = Button.new()
	_team_button.text = "Team"
	_team_button.pressed.connect(func(): team_requested.emit())
	_team_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(_team_button))
	var sheet := Button.new()
	sheet.text = key_hint("Charakter", "I")
	sheet.pressed.connect(func(): sheet_requested.emit())
	sheet.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(sheet))
	# Vorraete stehen jetzt als Pips an den Feldern (ResourcePips), der Ring
	# zeigt die Erkundungsweite.
	var ring := CheckButton.new()
	ring.text = "Erkundungsweite"
	ring.button_pressed = true
	ring.toggled.connect(func(on): ring_toggled.emit(on))
	ring.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(ring))
	var auto := CheckButton.new()
	auto.text = "Zug automatisch beenden"
	auto.tooltip_text = "Beendet den Zug von selbst, sobald alle Schritte verbraucht sind und keine Aktion mehr geht."
	auto_end = bool(Net.load_setting("auto_end_turn", false))
	auto.button_pressed = auto_end
	auto.toggled.connect(func(on):
		auto_end = on
		Net.save_setting("auto_end_turn", on))
	auto.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(auto))
	var ping := CheckButton.new()
	ping.text = "Pling, wenn ich dran bin"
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
	box.add_child(_drive_label)
	_drive_button = Button.new()
	_drive_button.text = "Drive aktualisieren"
	_drive_button.visible = false
	_drive_button.pressed.connect(func(): Drive.sync_now())
	_drive_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(_drive_button))
	_takeover_button = Button.new()
	_takeover_button.text = "KI übernimmt diesen Zug"
	_takeover_button.tooltip_text = "Der Spieler, der dran ist, meldet sich nicht: die KI spielt seinen Zug."
	_takeover_button.visible = false
	_takeover_button.pressed.connect(func(): Drive.take_over())
	_takeover_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(_takeover_button))
	Drive.status_changed.connect(func(t: String):
		_drive_label.text = "Drive: " + t
		_takeover_button.visible = Drive.can_take_over())
	var opts := Button.new()
	opts.text = "Einstellungen"
	opts.pressed.connect(open_settings)
	opts.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(opts))
	var menu := Button.new()
	menu.text = key_hint("Hauptmenü", "Esc")
	MenuStyle.parchment_flat(menu)
	menu.pressed.connect(func(): menu_requested.emit())
	menu.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	box.add_child(MenuStyle.touch(menu))
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.x = 260
	_hint.add_theme_color_override("font_color", Color("a0401a"))
	box.add_child(_hint)
	_panel.mouse_entered.connect(func(): Glob.MouseOnUI = true)
	_panel.mouse_exited.connect(func(): Glob.MouseOnUI = false)
	_end_button.mouse_entered.connect(func(): Glob.MouseOnUI = true)

	# Oben rechts in der Ecke: Menue wieder einblenden (nur sichtbar, wenn ausgeblendet)
	_show_button = Button.new()
	_show_button.text = "☰ Menü"
	_show_button.tooltip_text = "Seitenmenü einblenden"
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

	# --- "Du bist dran" (Mitte, blendet sich aus) ---
	var ncenter := CenterContainer.new()
	ncenter.set_anchors_preset(Control.PRESET_FULL_RECT)
	ncenter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ncenter)
	_turn_notice = Label.new()
	_turn_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn_notice.add_theme_font_size_override("font_size", 44)
	_turn_notice.add_theme_color_override("font_color", MenuStyle.ACCENT)
	_turn_notice.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_turn_notice.add_theme_constant_override("outline_size", 10)
	_turn_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_notice.visible = false
	ncenter.add_child(_turn_notice)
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
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	pbox.add_child(buttons)
	_wait_button = Button.new()
	_wait_button.text = "Weiter warten"
	_wait_button.pressed.connect(func(): Net.cast_vote("wait"))
	buttons.add_child(MenuStyle.touch(_wait_button))
	_ai_button = Button.new()
	_ai_button.text = "KI übernimmt"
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
	_overlay_label = Label.new()
	_overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_label.add_theme_font_size_override("font_size", 32)
	obox.add_child(_overlay_label)
	var go := Button.new()
	go.text = "Los geht's"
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
	ebox.add_child(_end_label)
	_end_rank_scroll = ScrollContainer.new()
	_end_rank_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_end_rank_scroll.visible = false
	ebox.add_child(_end_rank_scroll)
	_end_rank = Label.new()
	_end_rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_rank.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_end_rank.custom_minimum_size.x = 320
	_end_rank.add_theme_font_size_override("font_size", 22)
	_end_rank.add_theme_color_override("font_color", Color("f3e6c8"))
	_end_rank_scroll.add_child(_end_rank)
	var look := Button.new()
	look.text = "Karte ansehen"
	look.pressed.connect(func(): _end_overlay.visible = false)
	ebox.add_child(MenuStyle.touch(look))
	var to_menu := Button.new()
	to_menu.text = "Hauptmenü"
	to_menu.add_theme_font_size_override("font_size", 24)
	to_menu.pressed.connect(func(): Glob.go_to_menu())
	ebox.add_child(MenuStyle.touch(to_menu))


func _process(_delta: float) -> void:
	var left := Net.time_left()
	_clock_label.visible = left >= 0.0
	if left >= 0.0:
		var secs := int(ceil(left))
		_clock_label.text = "Zeit: %d:%02d%s" % [secs / 60, secs % 60, "" if Net.clock_running() else " (angehalten)"]
		_clock_label.add_theme_color_override("font_color",
			Color("b02818") if left <= 10.0 and Net.clock_running() else MenuStyle.PARCHMENT_TEXT)


func _refresh(state: GameState) -> void:
	_drive_label.visible = Drive.is_active()
	_drive_button.visible = Drive.is_active()
	_takeover_button.visible = Drive.can_take_over()
	if Drive.is_active() and _drive_label.text == "":
		_drive_label.text = "Drive: " + Drive.status
	var me := state.current()
	var who: String = me["name"]
	var group := state.group(state.turn_player)
	if group.size() > 1:
		var names := []
		for i in group:
			names.append(state.players[i]["name"] + (" ✓" if state.players[i].get("done", false) else ""))
		who = "Team %s (%s)" % [state.team_of(state.turn_player), ", ".join(names)]
	if Net.is_active():
		if group.size() > 1:
			pass
		elif Net.has_remote_players() and Net.controls(state.current_player):
			who += " (du)"
		elif Net.is_ai(state.current_player):
			who += " (KI)"
		var next := state.turn_player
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
	_end_button.disabled = not Net.controls(state.current_player) or not state.is_active(state.current_player) or Net.is_paused(state)
	var invites := TeamDialog.invites_for(state, Net.viewer(state)).size()
	_team_button.text = "Team (%d neu)" % invites if invites > 0 else "Team"
	_team_button.visible = state.players.size() > 1
	var offers := Trade.open_to(state, state.current_player).size()
	_trade_button.text = "Handel (%d neu)" % offers if offers > 0 else "Handel"
	_trade_button.visible = state.players.size() > 1
	_refresh_goal(state)
	_refresh_mode(state)
	_refresh_season(state)
	_refresh_extras(state)
	_refresh_pause(state)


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
	_mode_label.visible = str(state.settings.get("mode", GameModes.FREI)) != GameModes.FREI or int(win.get("rounds", 0)) > 0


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
	var rank := end_ranking(_session.state, result)
	_end_rank.text = rank
	_end_rank_scroll.visible = rank != ""
	_end_rank_scroll.custom_minimum_size.y = minf(150.0, 30.0 * rank.count("\n") + 30.0) if rank != "" else 0.0
	_overlay.visible = false
	_end_overlay.visible = true


## Rangliste fuers Spielende, eine Zeile je Spieler ("1. Name – 3 Siege"), nach
## Platz sortiert, gleicher Wert = gleiche Platznummer. Abenteuer: result["platz"]
## (Siege); Ruf-Ziel: Ruf; sonst Punkte. Ohne Rangliste (Koop, Gleichstand ohne
## Wertung) "".
static func end_ranking(state: GameState, result: Dictionary) -> String:
	if state == null or state.players.is_empty():
		return ""
	var platz: Dictionary
	var unit: Callable
	if result.has("platz"):
		platz = result["platz"]
		unit = func(p: Dictionary) -> String:
			var n := GameModes.siege(p)
			return "%d %s" % [n, "Sieg" if n == 1 else "Siege"]
	else:
		var type := str(state.settings.get("win", {}).get("type", "none"))
		if type == "coop" or result.get("team", false) or result.get("lost", false):
			return ""
		if type == "ruf":
			platz = GameRules.placement(state, func(p): return GameModes.ruf(p))
			unit = func(p: Dictionary) -> String: return "%d Ruf" % GameModes.ruf(p)
		else:
			platz = GameRules.placement(state, func(p): return GameModes.points(p))
			unit = func(p: Dictionary) -> String: return "%d Punkte" % GameModes.points(p)
	var order := range(state.players.size())
	order.sort_custom(func(a, b): return int(platz[a]) < int(platz[b]) or (int(platz[a]) == int(platz[b]) and a < b))
	var lines := []
	for i in order:
		lines.append("%d. %s – %s" % [int(platz[i]), state.players[i]["name"], unit.call(state.players[i])])
	return "\n".join(lines)


func _refresh_goal(state: GameState) -> void:
	var goal = state.current().get("goal")
	_goal_box.visible = goal != null and Net.controls(state.current_player) and _session.map != null
	if not _goal_box.visible:
		return
	var plan := GameRules.plan_route(state, _session.map, state.current_player, goal)
	if plan.is_empty():
		_goal_go.text = "Ziel nicht erreichbar"
		_goal_go.disabled = true
		return
	var turns: int = plan["turns"]
	_goal_go.disabled = plan["segments"][0].is_empty()
	_goal_go.text = "Loslaufen (noch %d %s)" % [turns, "Runde" if turns == 1 else "Runden"]


## Sternwarte: Wetter der naechsten Runde. Koop: Stand des Winterbedarfs der Doerfer.
func _refresh_extras(state: GameState) -> void:
	var forecast := Buildings.forecast_weather(state, ResourcePips.viewer(state))
	_forecast_label.visible = forecast != ""
	if forecast != "":
		_forecast_label.text = "Morgen: %s" % Weather.NAMES.get(forecast, "?")
	var need := DorfVorrat.required(state)
	_vorrat_label.visible = DorfVorrat.is_on(state) and need > 0
	if _vorrat_label.visible:
		_vorrat_label.text = "Winterbedarf: %d von %d Dörfern gedeckt" % [DorfVorrat.covered_count(state), need]


func _refresh_season(state: GameState) -> void:
	var season := state.season()
	_season_label.visible = season >= 0
	if season < 0:
		return
	var length := int(state.settings.get("season_length", 0))
	var left := length - ((state.round_number - 1) % length)
	var name: String = Terrain.SEASON_NAMES[season]
	if season == Terrain.WINTER:
		name = Terrain.WINTER_NAMES[state.winter_level()].capitalize()
	_season_label.text = "%s · Jahr %d · noch %d %s" % [name, state.year() + 1, left, "Runde" if left == 1 else "Runden"]
	if _last_season != -2 and season != _last_season:
		_show_hint(_season_message(season, state.winter_level()), 6.0)
	_last_season = season
	# Wetter (und Vorhersage mit Eulen-Begleiter)
	var w := state.weather()
	var text := "Wetter: %s" % Weather.NAMES.get(w, "?")
	if Specs.ability(state.current())["forecast"] or Specs.level(state, state.current_player, Specs.SAGE) >= 1:
		text += " · bald: %s" % Weather.NAMES.get(state.forecast(), "?")
	_weather_label.text = text
	_weather_label.visible = true
	if _last_weather != "-" and w != _last_weather and _last_season == season:
		_show_hint(_weather_message(w), 4.0)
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
	if Net.is_reconnecting():
		_pause_panel.visible = true
		_pause_label.text = "Verbindung zum Host weg – verbinde neu …"
		_wait_button.visible = false
		_ai_button.visible = false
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
	_wait_button.visible = mine != "wait"
	_ai_button.visible = mine != "ai"


func _on_turn_started(player_index: int, state: GameState) -> void:
	_refresh(state)
	_hint.text = ""
	var offers := Trade.open_to(state, player_index).size()
	if offers > 0 and Net.controls(player_index):
		_show_hint("%s hat %d Handelsangebot%s – siehe „Handel“." % [state.players[player_index]["name"], offers,
			"" if offers == 1 else "e"], 5.0)
	elif Net.controls(player_index):
		# Fortschritt: Attributpunkt oder neuer Pfad bereit
		var me := state.players[player_index]
		var paths := Specs.available(state, player_index)
		if not paths.is_empty():
			_show_hint("Neue Spezialisierung wählbar: %s – siehe „Charakter“." % Specs.path(paths[0])["name"], 5.0)
		elif not Specs.ready_pairs(me).is_empty():
			_show_hint("Erfahrung voll: ein Attributpunkt wartet – siehe „Charakter“.", 5.0)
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
		_overlay.visible = true
	if _my_turn_now(state, player_index):
		notify_my_turn(state.players[player_index]["name"])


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
func notify_my_turn(player_name: String) -> void:
	var several := not Net.is_active() or Net.local_player_count() > 1
	_turn_notice.text = ("Du bist dran: %s" % player_name) if several else "Du bist dran!"
	_turn_notice.visible = true
	_turn_notice.modulate.a = 1.0
	if _notice_tween:
		_notice_tween.kill()
	_notice_tween = create_tween()
	_notice_tween.tween_interval(1.6)
	_notice_tween.tween_property(_turn_notice, "modulate:a", 0.0, 0.6)
	_notice_tween.tween_callback(func(): _turn_notice.visible = false)
	if ping_on and _ping.stream != null:
		_ping.play()


## Fuer Tests: Text des Hinweises ("" = nicht sichtbar).
func turn_notice_text() -> String:
	return _turn_notice.text if _turn_notice.visible else ""


## Fund an einem besonderen Ort melden (nur dem, der ihn gemacht hat).
func _on_find(move: Dictionary, state: GameState) -> void:
	if move.get("type") != GameRules.TYPE_INVESTIGATE or not Net.controls(int(move["player"])):
		return
	var f := Sites.find(state, move["target"], move["kind"])
	_show_hint("%s: %s\nGefunden: %s" % [Sites.site_name(move["kind"]), f["text"], Sites.find_summary(f)], 6.0)


func show_hint(text: String, seconds := 2.5) -> void:
	_show_hint(text, seconds)


func _show_hint(reason: String, seconds := 2.5) -> void:
	_hint.text = reason
	_hint_timer = get_tree().create_timer(seconds)
	var t := _hint_timer
	t.timeout.connect(func(): if _hint_timer == t: _hint.text = "")
