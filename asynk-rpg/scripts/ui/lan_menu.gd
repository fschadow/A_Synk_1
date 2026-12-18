extends Control
## Spiel-Menue mit mehreren Seiten (Einstieg ueber Glob.menu_entry):
## - Lobby: Spieler (Menschen/KI) und Einstellungen fuer ein neues Spiel –
##   lokal (Einzelspieler/Hotseat) oder im LAN. Bei einem geladenen Spielstand
##   stehen die Spieler fest; freie Plaetze koennen uebernommen werden, und
##   neue Spieler koennen dazukommen.
## - Laden: Liste der Spielstaende, je "Spielen" (lokal), "Hosten" (LAN), "Löschen".
## - LAN: Spiel eroeffnen, gefundene Spiele im WLAN oder IP von Hand.
## - Plaetze: Beitritt in ein laufendes LAN-Spiel (freier Platz oder neu).

var _pages: Array[Control] = []
var _find_page: VBoxContainer
var _lobby_page: VBoxContainer
var _slot_page: VBoxContainer
var _load_page: VBoxContainer
var _name_edit: LineEdit
var _ip_edit: LineEdit
var _status: Label
var _found_box: VBoxContainer
var _found_empty: Control
var _lobby_title: Label
var _lobby_info: Label
var _players_box: VBoxContainer
var _add_row: HBoxContainer
var _add_edit: LineEdit
var _ai_button: Button
var _settings_box: GridContainer
var _time_option: OptionButton
var _season_option: OptionButton
var _mode_option: OptionButton
var _mode_info: Label
var _combat_check: CheckButton
var _seasons_check: CheckButton
var _limit_option: OptionButton
var _preset_option: OptionButton
var _size_option: OptionButton
var _seed_edit: LineEdit
var _start_button: Button
var _wait_label: Control
var _lobby_back: Button
var _slot_box: VBoxContainer
var _saves_box: VBoxContainer
var _load_status: Label
var _char_page: VBoxContainer
var _creator: CharacterCreator
var _char_index := -1
var _drive: DriveMenu
var _mode_spacer: Label
var _seed_label: Control
var _seed_row: HBoxContainer
## Kindermodus: Standardwerte werden gerade gesetzt (keine Rekursion ueber lobby_changed).
var _applying_kids := false
## Kindermodus: nur diese Spielmodi (friedlich bzw. gemeinsam gegen Gegner, kein Wettrennen).
const KID_MODES := [GameModes.AUFBAU, GameModes.KOOP_WINTER, GameModes.ABENTEUER]
## Pro Spieler eine Farbe (wie auf der Karte), damit Kinder ihre Figur erkennen.
const DEFAULT_COLOR := Color(0.875, 0.875, 0.875)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_tree().set_quit_on_go_back(false)
	_build()
	Anzeige.changed.connect(_on_anzeige_changed)
	Net.lobby_changed.connect(_refresh_lobby)
	Net.status_changed.connect(_on_status)
	Net.joined.connect(_show_lobby)
	Net.choose_slot.connect(_show_slots)
	Net.discovery.hosts_changed.connect(_refresh_found)
	match Glob.menu_entry:
		Glob.MENU_NEW:
			Net.start_local(_player_name())
			_show_lobby()
		Glob.MENU_LOAD:
			_show_load()
		Glob.MENU_SLOTS:
			_show_slots()
		Glob.MENU_DRIVE:
			_drive.open_page()
		_:
			if Net.is_networked() and not Net.lobby.get("running", false):
				_show_lobby()
			else:
				_show_find()


func _exit_tree() -> void:
	Net.discovery.stop_search()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


func _build() -> void:
	var pages := MenuStyle.screen(self)

	# --- LAN: Suchen ---
	_find_page = _new_page(pages)
	DriveMenu.title_row(_find_page, "ui_lan", "LAN-Spiel")
	DriveMenu.hint(_find_page, "ui_spieler", "Dein Name")
	_name_edit = MenuStyle.line_edit(_find_page, "Name", str(Net.load_setting("name", "Spieler")))
	_name_edit.max_length = 20
	var web := Net.is_web()
	if web:
		# Browser: dem Spiel des Rechners beitreten, von dem die Seite kommt
		# (Adresse ist vorausgefuellt, Knopf "Verbinden" unten).
		DriveMenu.hint(_find_page, "ui_info", "Im Browser kann man beitreten, aber kein Spiel eröffnen.", 16)
		DriveMenu.hint(_find_page, "ui_lan", "Adresse des Hosts")
	else:
		_ib(MenuStyle.button(_find_page, "Spiel eröffnen", _on_host), "ui_neu", "Spiel eröffnen")
	var found_title := DriveMenu.hint(_find_page, "ui_lan", "Offene Spiele im WLAN")
	_found_box = VBoxContainer.new()
	_found_box.add_theme_constant_override("separation", 8)
	_find_page.add_child(_found_box)
	_found_empty = DriveMenu.hint(_find_page, "ui_aktualisieren", "Suche läuft …")
	var ip_title := DriveMenu.hint(_find_page, "ui_info", "Oder IP-Adresse des Hosts")
	found_title.visible = not web
	_found_box.visible = not web
	ip_title.visible = not web
	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 8)
	_find_page.add_child(ip_row)
	var default_ip := Net.web_origin_host() if web else str(Net.load_setting("last_ip", ""))
	_ip_edit = MenuStyle.line_edit(ip_row, "z. B. 192.168.1.20", default_ip)
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip_edit.text_submitted.connect(func(_t): _join(_ip_edit.text))
	_ib(MenuStyle.button(ip_row, "Verbinden", func(): _join(_ip_edit.text), 140, 20), "ui_weiter", "Verbinden")
	_status = _status_label(_find_page)
	_ib(MenuStyle.button(_find_page, "Zurück", _back), "ui_zurueck", "Zurück")
	_version_label(_find_page)

	# --- Lobby ---
	_lobby_page = _new_page(pages)
	_lobby_title = DriveMenu.title_row(_lobby_page, "ui_neu", "Lobby")
	_lobby_info = MenuStyle.label(_lobby_page, "", 18, true)
	_lobby_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby_info.custom_minimum_size.x = 420
	_players_box = VBoxContainer.new()
	_players_box.add_theme_constant_override("separation", 6)
	_lobby_page.add_child(_players_box)
	_add_row = HBoxContainer.new()
	_add_row.add_theme_constant_override("separation", 8)
	_lobby_page.add_child(_add_row)
	_add_edit = MenuStyle.line_edit(_add_row, "Name weiterer Spieler")
	_add_edit.max_length = 20
	_add_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_edit.text_submitted.connect(func(_t): _add_player())
	_ib(MenuStyle.button(_add_row, "Hinzufügen", _add_player, 130, 18), "ui_plus", "Hinzufügen")
	_ai_button = _ib(MenuStyle.button(_add_row, "+ KI", func(): Net.add_ai_player(), 70, 18), "ui_ki", "+ KI")
	_settings_box = GridContainer.new()
	_settings_box.columns = 2
	_settings_box.add_theme_constant_override("h_separation", 12)
	_settings_box.add_theme_constant_override("v_separation", 8)
	_lobby_page.add_child(_settings_box)
	_mode_option = _option_row("Spielmodus", "ui_ziel", GameModes.ORDER.map(func(id): return GameModes.MODES[id]["name"]),
		func(i): Net.set_mode(GameModes.ORDER[i]), GameModes.ORDER.map(func(id): return {
			"icon": MODE_ICONS.get(id, "ui_ziel"), "text": GameModes.MODES[id]["name"], "num": "", "px": 40}))
	_mode_spacer = MenuStyle.label(_settings_box, "", 16)
	_mode_info = MenuStyle.label(_settings_box, "", 16, true)
	_mode_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_info.custom_minimum_size.x = 260
	_combat_check = _check_row("Kampf", "akt_angreifen", func(on): Net.set_mode_option("combat", on))
	_seasons_check = _check_row("Jahreszeiten", "jahr_herbst", func(on): Net.set_mode_option("seasons", on))
	_limit_option = _option_row("Rundenlimit", "akt_zugende", GameModes.ROUND_LIMITS.map(func(r): return "Ohne" if r == 0 else "%d Runden" % r),
		func(i): Net.set_mode_option("round_limit", GameModes.ROUND_LIMITS[i]),
		GameModes.ROUND_LIMITS.map(func(r): return {"icon": "st_nein" if r == 0 else "akt_zugende",
			"text": "Ohne" if r == 0 else "%d Runden" % r, "num": "" if r == 0 else str(r), "px": 32}))
	_time_option = _option_row("Zeit pro Zug", "ui_uhr", Net.TURN_TIMES.map(_time_text),
		func(i): Net.set_turn_time(Net.TURN_TIMES[i]),
		Net.TURN_TIMES.map(func(t): return {"icon": "st_nein" if t <= 0 else "ui_uhr", "text": _time_text(t),
			"num": "" if t <= 0 else _time_short(t), "px": 32}))
	_season_option = _option_row("Jahreszeit wechselt alle", "jahr_fruehling", Net.SEASON_LENGTHS.map(func(r): return "%d Runden" % r),
		func(i): Net.set_season_length(Net.SEASON_LENGTHS[i]),
		Net.SEASON_LENGTHS.map(func(r): return {"icon": "jahr_fruehling", "text": "%d Runden" % r, "num": str(r), "px": 32}))
	_preset_option = _option_row("Karte", "ui_karte", MapGen.PRESETS.map(func(p): return MapGen.PRESET_NAMES[p]),
		func(i): _set_map("preset", MapGen.PRESETS[i]),
		MapGen.PRESETS.map(func(p): return {"icon": PRESET_ICONS.get(p, "ui_karte"), "text": MapGen.PRESET_NAMES[p], "num": "", "px": 40}))
	_size_option = _option_row("Größe", "ui_karte", MapGen.SIZE_ORDER.map(func(k): return MapGen.SIZE_NAMES[k]),
		func(i): _set_map("size", MapGen.SIZE_ORDER[i]),
		MapGen.SIZE_ORDER.map(func(k): return {"icon": "ui_karte", "text": MapGen.SIZE_NAMES[k], "num": "",
			"px": SIZE_PX.get(k, 32)}))
	_seed_label = Anzeige.label("ui_wuerfel", "Seed", 32, 20, DEFAULT_COLOR)
	_settings_box.add_child(_seed_label)
	var seed_row := HBoxContainer.new()
	_seed_row = seed_row
	seed_row.add_theme_constant_override("separation", 6)
	_settings_box.add_child(seed_row)
	_seed_edit = LineEdit.new()
	_seed_edit.placeholder_text = "Zufall"
	_seed_edit.custom_minimum_size.x = 120
	_seed_edit.add_theme_font_size_override("font_size", 20)
	_seed_edit.text_submitted.connect(func(t): _set_map("seed", int(t)))
	_seed_edit.focus_exited.connect(func(): _set_map("seed", int(_seed_edit.text)))
	seed_row.add_child(_seed_edit)
	_ib(MenuStyle.button(seed_row, "Würfeln", func(): _set_map("seed", randi_range(1, 999999)), 90, 16), "ui_wuerfel", "Würfeln")
	_start_button = _ib(MenuStyle.button(_lobby_page, "Spiel starten", func(): Net.start_game()), "ui_start", "Spiel starten", 40)
	_wait_label = DriveMenu.hint(_lobby_page, "ui_uhr", "Warte, bis der Host das Spiel startet …")
	_lobby_back = _ib(MenuStyle.button(_lobby_page, "Zurück", _back), "ui_zurueck", "Zurück")
	_version_label(_lobby_page)

	# --- Plaetze (laufendes LAN-Spiel) ---
	_slot_page = _new_page(pages)
	DriveMenu.title_row(_slot_page, "ui_start", "Spiel läuft schon")
	DriveMenu.hint(_slot_page, "ui_hand", "Freien Platz übernehmen oder neu einsteigen:", 20)
	_slot_box = VBoxContainer.new()
	_slot_box.add_theme_constant_override("separation", 8)
	_slot_page.add_child(_slot_box)
	_ib(MenuStyle.button(_slot_page, "Abbrechen", _back), "st_nein", "Abbrechen")

	# --- Charaktergenerator ---
	_char_page = _new_page(pages)
	_creator = CharacterCreator.new()
	_char_page.add_child(_creator)
	_creator.finished.connect(_on_char_done)
	_creator.cancelled.connect(_show_lobby)

	# --- Spiel laden ---
	_load_page = _new_page(pages)
	DriveMenu.title_row(_load_page, "ui_laden", "Spiel laden")
	_saves_box = VBoxContainer.new()
	_saves_box.add_theme_constant_override("separation", 14)
	_load_page.add_child(_saves_box)
	_load_status = _status_label(_load_page)
	_ib(MenuStyle.button(_load_page, "Zurück", _back), "ui_zurueck", "Zurück")

	# --- Google Drive (asynchron) ---
	_drive = DriveMenu.new()
	add_child(_drive)
	_drive.build(pages, _new_page, _show_page, _show_lobby, _lobby_page, _start_button, _back)


## Seite (bis zu 20 Spieler / viele Spielstaende): scrollt mit dem ganzen
## Panel (MenuStyle.screen), wenn sie nicht auf den Bildschirm passt.
func _new_page(parent: Container) -> VBoxContainer:
	var page := MenuStyle.page(parent)
	page.custom_minimum_size.x = 500
	_pages.append(page)
	return page


func _version_label(parent: Container) -> void:
	MenuStyle.label(parent, Net.version_text(), 14, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _status_label(parent: Container) -> Label:
	var l := MenuStyle.label(parent, "", 18)
	l.add_theme_color_override("font_color", Color(1, 0.75, 0.4))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 360
	return l


## Zeile "Beschriftung | Auswahl" in den Einstellungen. Neben dem OptionButton
## stehen im Bild-/Beides-Modus Bildkacheln (tiles, siehe DriveMenu.choice).
func _option_row(text: String, icon: String, items: Array, on_select: Callable, tiles := []) -> OptionButton:
	var lbl := Anzeige.label(icon, text, 32, 20, DEFAULT_COLOR)
	_settings_box.add_child(lbl)
	var o := OptionButton.new()
	o.set_meta("row_label", lbl)
	o.add_theme_font_size_override("font_size", 20)
	for item in items:
		o.add_item(item)
	o.item_selected.connect(on_select)
	if tiles.is_empty():
		_settings_box.add_child(o)
		o.set_meta("row_widget", o)
	else:
		var holder := DriveMenu.choice(o, tiles)
		_settings_box.add_child(holder)
		o.set_meta("row_widget", holder)
	return o


func _check_row(text: String, icon: String, on_toggle: Callable) -> CheckButton:
	var lbl := Anzeige.label(icon, text, 32, 20, DEFAULT_COLOR)
	_settings_box.add_child(lbl)
	var c := CheckButton.new()
	c.set_meta("row_label", lbl)
	c.set_meta("row_widget", c)
	c.add_theme_font_size_override("font_size", 20)
	c.toggled.connect(on_toggle)
	c.tooltip_text = text
	_settings_box.add_child(c)
	return c


## Knopf mit Piktogramm (Bild/Text/Beides je nach Anzeige-Modus).
func _ib(b: Button, icon: String, text: String, px := 36) -> Button:
	return DriveMenu.ibtn(b, icon, text, px)


## Kurzform fuer die Kachel im Bildmodus (Zahl mit Einheit).
static func _time_short(secs: int) -> String:
	return "%ds" % secs if secs < 60 else "%d'" % (secs / 60)


## Bilder der Spielmodi, Kartenarten und Kartengroessen (Piktogramme aus assets/icons).
const MODE_ICONS := {
	GameModes.FREI: "akt_sammeln", GameModes.AUFBAU: "bau_werkstatt", GameModes.RENNEN: "st_stern",
	GameModes.KOOP_WINTER: "ui_team", GameModes.ABENTEUER: "akt_angreifen",
}
const PRESET_ICONS := {
	MapGen.PRESET_CONTINENTS: "gel_grass", MapGen.PRESET_ISLANDS: "gel_beach", MapGen.PRESET_PANGAEA: "gel_forest",
	MapGen.PRESET_INLAND: "gel_lake", MapGen.PRESET_COAST: "gel_shallow",
}
const SIZE_PX := {"small": 22, "medium": 28, "large": 34, "huge": 40}


static func _time_text(secs: int) -> String:
	if secs <= 0:
		return "Ohne Limit"
	if secs < 60:
		return "%d Sekunden" % secs
	return "1 Minute" if secs == 60 else "%d Minuten" % (secs / 60)


# ------------------------------------------------------------------ Seiten

func _show_page(page: Control) -> void:
	for p in _pages:
		p.visible = p == page
	if page == _find_page:
		Net.discovery.start_search()
		_refresh_found()
	else:
		Net.discovery.stop_search()


func _show_find() -> void:
	_show_page(_find_page)


func _show_lobby() -> void:
	_show_page(_lobby_page)
	_refresh_lobby()


func _show_slots() -> void:
	_show_page(_slot_page)
	for c in _slot_box.get_children():
		c.queue_free()
	for i in Net.free_slots():
		var idx: int = i
		var p := Net.player_entry(i)
		var sb := _ib(MenuStyle.button(_slot_box, "Als %s weiterspielen%s" % [p["name"], " (KI spielt gerade)" if p["ai"] else ""],
			func(): Net.claim(idx)), "ui_ki" if p["ai"] else "ui_hand", "Als %s weiterspielen%s" % [p["name"], " (KI spielt gerade)" if p["ai"] else ""])
		_color_button(sb, AgentSpawner.color_for(idx))
	if Net.players().size() < Net.MAX_PLAYERS:
		_ib(MenuStyle.button(_slot_box, "Als neuer Spieler einsteigen", func(): Net.join_as_new()), "ui_neu", "Als neuer Spieler einsteigen")


func _show_load() -> void:
	_show_page(_load_page)
	for c in _saves_box.get_children():
		c.queue_free()
	var saves := SaveStore.list()
	if saves.is_empty():
		DriveMenu.hint(_saves_box, "st_nein", "Noch keine Spielstände.", 20)
	for entry in saves:
		_saves_box.add_child(_save_row(entry))


func _save_row(entry: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var title := MenuStyle.label(box, entry["title"], 22)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	MenuStyle.label(box, entry["detail"], 16, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var id: String = entry["id"]
	if not entry["playable"]:
		DriveMenu.hint(row, "st_schloss", "Alte Karte – nicht ladbar", 16)
	else:
		_ib(MenuStyle.button(row, "Spielen", func(): _load_status.text = Net.load_local(id), 120, 18), "ui_start", "Spielen")
	if not Net.is_web() and entry["playable"]:
		_ib(MenuStyle.button(row, "Im LAN hosten", func(): _host_saved(id), 170, 18), "ui_lan", "Im LAN hosten")
	_ib(MenuStyle.button(row, "Löschen", func(): _confirm_delete(id, entry["title"]), 110, 18), "ui_loeschen", "Löschen")
	return box


func _refresh_found() -> void:
	if not is_instance_valid(_found_box):
		return
	for c in _found_box.get_children():
		c.queue_free()
	var list := Net.discovery.host_list()
	for h in list:
		var info: Dictionary = h["info"]
		var ip: String = h["ip"]
		var text := "%s  ·  %d Spieler%s" % [info.get("host", "?"), int(info.get("players", 0)),
			"  ·  läuft" if info.get("running", false) else ""]
		if int(info.get("proto", 0)) != Net.PROTOCOL:
			text += "  ·  andere Version (%s)" % str(info.get("version", "alt"))
		var fb := MenuStyle.button(_found_box, text, func(): _join(ip), 360, 22)
		fb.tooltip_text = text
		if Anzeige.shows_icon() and Icons.has("ui_lan"):
			fb.icon = Icons.tex("ui_lan")
			fb.expand_icon = true
			fb.add_theme_constant_override("icon_max_width", 36)
			if not Anzeige.shows_text():
				# Bildmodus: Netzwerk-Bild, Hostname und Spielerzahl als Zahl.
				fb.text = "%s  ·  %d" % [info.get("host", "?"), int(info.get("players", 0))]
				if int(info.get("proto", 0)) != Net.PROTOCOL:
					fb.icon = Icons.tex("st_warnung")
	_found_empty.visible = list.is_empty() and not Net.is_web()


func _refresh_lobby() -> void:
	if not _lobby_page.visible:
		return
	_apply_kid_defaults()
	var authority := Net.is_authority()
	var resume := Net.is_resume()
	_drive.refresh_lobby()
	if Drive.is_host():
		DriveMenu.set_title(_lobby_title, "ui_wolke", "Drive-Spiel")
		_lobby_info.text = "Mitspieler treten mit dem Einladungscode bei und schicken dir ihren Antwortcode. Weitere Spieler an diesem Gerät und KI sind möglich."
	elif Net.is_local():
		DriveMenu.set_title(_lobby_title, "ui_neu", "Neues Spiel")
		_lobby_info.text = "Ein Spieler = Einzelspieler, mehrere = Hotseat an diesem Gerät. KI-Mitspieler sind möglich."
	elif resume:
		DriveMenu.set_title(_lobby_title, "ui_laden", "Spielstand im LAN")
		_lobby_info.text = (_ip_hint() + "\n") if authority else ""
		if Anzeige.shows_text():
			_lobby_info.text += "Freie Plätze können übernommen werden, neue Spieler steigen am Ende der Reihenfolge ein."
	else:
		DriveMenu.set_title(_lobby_title, "ui_lan", "LAN-Lobby")
		_lobby_info.text = _ip_hint() if authority else "%d von %d Plätzen belegt." % [Net.players().size(), Net.MAX_PLAYERS]
	# Erklaerende Saetze nur mit Text; die Adresse (LAN) bleibt immer sichtbar.
	_lobby_info.visible = Anzeige.shows_text() or (authority and Net.is_networked() and not Drive.is_host())
	for c in _players_box.get_children():
		c.queue_free()
	var players := Net.players()
	for i in players.size():
		_players_box.add_child(_player_row(i, players[i]))
	_add_row.visible = players.size() < Net.MAX_PLAYERS
	_add_edit.placeholder_text = "Neuer Spieler (steigt neu ein)" if resume else "Name weiterer Spieler"
	_ai_button.visible = authority
	# Zugzeit darf auch beim Fortsetzen geaendert werden, die Jahreszeit-Laenge nicht.
	_time_option.disabled = not authority or Drive.is_active()
	_time_option.select(maxi(0, Net.TURN_TIMES.find(Net.turn_time())))
	_season_option.select(maxi(0, Net.SEASON_LENGTHS.find(Net.season_length())))
	# Spielmodus und Schalter nur bei neuen Spielen.
	var mode := Net.game_mode()
	var opts := Net.mode_options()
	var fixed := not authority or resume
	_mode_option.disabled = fixed
	_mode_option.select(maxi(0, GameModes.ORDER.find(mode)))
	_mode_info.text = GameModes.get_mode(mode)["beschreibung"] if Anzeige.shows_text() else ""
	_combat_check.disabled = fixed
	_combat_check.set_pressed_no_signal(bool(opts["combat"]))
	_seasons_check.disabled = fixed or GameModes.NEEDS_SEASONS.has(mode)
	_seasons_check.set_pressed_no_signal(bool(opts["seasons"]) or GameModes.NEEDS_SEASONS.has(mode))
	_limit_option.disabled = fixed
	_limit_option.select(maxi(0, GameModes.ROUND_LIMITS.find(int(opts["round_limit"]))))
	_season_option.disabled = fixed or not _seasons_check.button_pressed
	# Karte nur bei neuen Spielen.
	var map_settings := _map_settings()
	_preset_option.disabled = not authority or resume
	_preset_option.select(maxi(0, MapGen.PRESETS.find(map_settings["preset"])))
	_size_option.disabled = not authority or resume
	_size_option.select(maxi(0, MapGen.SIZE_ORDER.find(map_settings["size"])))
	_seed_edit.editable = authority and not resume
	var seed_value := int(map_settings.get("seed", 0))
	if not _seed_edit.has_focus():
		_seed_edit.text = str(seed_value) if seed_value != 0 else ""
	_start_button.visible = authority
	_start_button.disabled = not Net.can_start()
	var start_icon := "ui_start"
	var start_text := "Spiel starten" if Net.can_start() or Net.is_local() or resume else "Spiel starten (mind. 2 Spieler)"
	if start_text != "Spiel starten":
		start_icon = "ui_team"
	var waiting := Net.not_ready_names() if Net.is_host() else []
	if not waiting.is_empty():
		start_text = "Warte auf: %s" % ", ".join(waiting)
		start_icon = "ui_uhr"
	Anzeige.retext(_start_button, start_text, start_icon)
	_wait_label.visible = not authority
	Anzeige.retext(_lobby_back, "Zurück" if Net.is_local() else "Lobby verlassen", "ui_zurueck" if Net.is_local() else "ui_beenden")
	for o in [_mode_option, _limit_option, _time_option, _season_option, _preset_option, _size_option]:
		DriveMenu.sync_tiles(o)
	_apply_kid_rows()


## Kindermodus: nur Spielmodus (kindgerechte Kacheln), Spieler und Start sichtbar;
## Rundenlimit, Zugzeit, Jahreszeiten, Karte und Seed sind aus. Ohne Kindermodus alles wie bisher.
func _apply_kid_rows() -> void:
	var kids := Anzeige.kinder
	for w in [_limit_option, _time_option, _season_option, _preset_option, _size_option, _combat_check, _seasons_check]:
		(w.get_meta("row_label") as Control).visible = not kids
		(w.get_meta("row_widget") as Control).visible = not kids
	_seed_label.visible = not kids
	_seed_row.visible = not kids
	_mode_spacer.visible = not kids
	_mode_info.visible = not kids
	var mode_row: Control = _mode_option.get_meta("tile_row")
	for i in GameModes.ORDER.size():
		var allowed: bool = not kids or KID_MODES.has(GameModes.ORDER[i])
		_mode_option.set_item_disabled(i, not allowed)
		var t := mode_row.get_child(i) as Button
		t.visible = allowed
		if kids:
			t.custom_minimum_size = Vector2(80, 80)
			t.add_theme_constant_override("icon_max_width", 56)
		else:
			t.custom_minimum_size = Vector2(56, 56)
			t.remove_theme_constant_override("icon_max_width")


## Kindermodus (Host/lokal, neues Spiel): versteckte Felder auf Standardwerte setzen,
## damit nichts Unsichtbares von frueher wirkt. Karte: Kontinente, mittel, Zufalls-Seed.
func _apply_kid_defaults() -> void:
	if not Anzeige.kinder or _applying_kids or not Net.is_authority() or Net.is_resume() \
			or Net.lobby.get("running", false) or Drive.is_active():
		return
	_applying_kids = true
	if not KID_MODES.has(Net.game_mode()):
		Net.set_mode(GameModes.AUFBAU)
	var defaults := GameModes.default_options(Net.game_mode())
	var opts := Net.mode_options()
	for key in defaults:
		if opts.get(key) != defaults[key]:
			Net.set_mode_option(key, defaults[key])
	if Net.turn_time() != 0:
		Net.set_turn_time(0)
	if Net.season_length() != Net.DEFAULT_SEASON_LENGTH:
		Net.set_season_length(Net.DEFAULT_SEASON_LENGTH)
	if _map_settings() != MapGen.default_settings():
		Net.set_map(MapGen.default_settings())
	_applying_kids = false


func _map_settings() -> Dictionary:
	var m := MapGen.default_settings()
	m.merge(Net.lobby.get("map", {}), true)
	return m


func _set_map(key: String, value: Variant) -> void:
	var m := _map_settings()
	if m.get(key) == value:
		return
	m[key] = value
	Net.set_map(m)


func _edit_char(index: int) -> void:
	var p := Net.player_entry(index)
	if p.is_empty():
		return
	_char_index = index
	_show_page(_char_page)
	_creator.edit(p["name"], p.get("char", {}))


func _on_char_done(character: Dictionary) -> void:
	var err := Net.set_char(_char_index, character)
	if err != "":
		_creator._status.text = err
		return
	_show_lobby()


func _ip_hint() -> String:
	var ips := LanDiscovery.local_ipv4()
	if not Anzeige.shows_text():
		# Bildmodus: nur die Adressen (Hosts tippen sie bei Bedarf ein).
		var addr := ", ".join(ips) if not ips.is_empty() else "?"
		var web_urls := Net.web_urls()
		return addr if web_urls.is_empty() or Anzeige.kinder else "%s\n%s" % [addr, web_urls[0]]
	var text := "Andere Geräte im selben WLAN finden das Spiel automatisch oder verbinden sich mit: %s" % (
		", ".join(ips) if not ips.is_empty() else "(keine LAN-Adresse gefunden)")
	var urls := Net.web_urls()
	if not urls.is_empty() and not Anzeige.kinder:
		text += "\nIm Browser spielen: %s" % urls[0]
	return text


func _player_row(i: int, p: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var swatch := ColorRect.new()
	swatch.color = AgentSpawner.color_for(i)
	swatch.custom_minimum_size = Vector2(22, 22)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)
	var mine: bool = int(p["peer"]) == Net.my_peer() and p["connected"] and not p["ai"]
	var tags := []
	# Bilder fuer die Markierungen (Bild-/Beides-Modus): [Bildname, Tooltip]
	var tag_icons := []
	if p["ai"]:
		tags.append("KI")
		tag_icons.append(["ui_ki", "KI"])
	elif not p["connected"]:
		tags.append("frei")
		tag_icons.append(["ui_spieler", "frei"])
	elif Net.is_networked() and mine:
		tags.append("dieses Gerät")
		tag_icons.append(["ui_hand", "dieses Gerät"])
	elif Net.is_networked() and int(p["peer"]) == 1:
		tags.append("Host")
		tag_icons.append(["st_stern", "Host"])
	if p.get("new", false):
		tags.append("neu")
		tag_icons.append(["ui_neu", "neu"])
	if Net.is_networked() and not p["ai"] and p["connected"] and int(p["peer"]) != 1 and not mine:
		var is_ready: bool = p.get("ready", false)
		tags.append("bereit ✓" if is_ready else "nicht bereit")
		tag_icons.append(["st_ok" if is_ready else "st_nein", "bereit" if is_ready else "nicht bereit"])
	var species := str(GameData.species(str(p.get("char", {}).get("species", ""))).get("name", ""))
	if species != "":
		tags.push_front(species)
	var label_text := "%d. %s" % [i + 1, p["name"]]
	if Anzeige.shows_text() and not tags.is_empty():
		label_text += "  (%s)" % ", ".join(tags)
	var l := MenuStyle.label(row, label_text, 20)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if Anzeige.shows_icon():
		var tag_box := HBoxContainer.new()
		tag_box.add_theme_constant_override("separation", 4)
		row.add_child(tag_box)
		for t in tag_icons:
			var tr := TextureRect.new()
			tr.texture = Icons.tex(t[0])
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.custom_minimum_size = Vector2(30, 30)
			tr.tooltip_text = t[1]
			if t[1] == "frei":
				tr.modulate = Color(1, 1, 1, 0.45)
			tag_box.add_child(tr)
	var idx := i
	# Team (nur bei neuen Spielen; mehrere Spieler)
	if not Net.is_resume() and Net.players().size() > 1:
		var can_team := mine or Net.is_authority()
		var cur_team := str(p.get("team", ""))
		if Anzeige.kinder:
			pass  # Kindermodus: keine Teams
		elif Anzeige.mode == Anzeige.TEXT:
			var team := OptionButton.new()
			for t in Net.LOBBY_TEAMS:
				team.add_item("Kein Team" if t == "" else "Team %s" % t)
			team.select(maxi(0, Net.LOBBY_TEAMS.find(cur_team)))
			team.disabled = not can_team
			team.add_theme_font_size_override("font_size", 16)
			team.item_selected.connect(func(k): Net.set_team(idx, Net.LOBBY_TEAMS[k]))
			row.add_child(team)
		else:
			# Bild: Team-Knopf (Buchstabe A-D), Druck schaltet zum naechsten Team.
			var tb := Button.new()
			var full := "Kein Team" if cur_team == "" else "Team %s" % cur_team
			tb.custom_minimum_size = Vector2(72, 48)
			tb.add_theme_font_size_override("font_size", 20)
			tb.disabled = not can_team
			tb.pressed.connect(func():
				var k := (Net.LOBBY_TEAMS.find(cur_team) + 1) % Net.LOBBY_TEAMS.size()
				Net.set_team(idx, Net.LOBBY_TEAMS[k]))
			row.add_child(tb)
			DriveMenu.ibtn(tb, "ui_team", full, 32)
			if not Anzeige.shows_text():
				tb.text = cur_team  # nur der Buchstabe A-D
				if cur_team == "":
					tb.modulate = Color(1, 1, 1, 0.55)
	# Bereit-Haken: eigene Spieler an einem Geraet, das nicht der Host ist.
	if Net.is_client() and mine and not Net.lobby.get("running", false):
		var ready := CheckBox.new()
		ready.add_theme_font_size_override("font_size", 18)
		ready.button_pressed = p.get("ready", false)
		DriveMenu.ibtn(ready, "st_ok", "Bereit", 32)
		ready.toggled.connect(func(on): Net.set_ready(idx, on))
		row.add_child(MenuStyle.touch(ready))
	# Charakter: fuer eigene Spieler (bei geladenen Spielen nur neue)
	if mine and (not Net.is_resume() or p.get("new", false)):
		_ib(MenuStyle.button(row, "Charakter", func(): _edit_char(idx), 120, 16), "ui_charakter", "Charakter")
	if Net.is_resume() and not p.get("new", false):
		if not p["connected"] or (p["ai"] and Net.is_authority()):
			_ib(MenuStyle.button(row, "Übernehmen", func(): Net.take_slot(idx), 130, 16), "ui_hand", "Übernehmen")
		elif Net.is_host() and mine:
			_ib(MenuStyle.button(row, "Freigeben", func(): Net.free_slot(idx), 120, 16), "st_schloss", "Freigeben")
	elif Net.is_authority() or mine:
		_ib(MenuStyle.button(row, "Entfernen", func(): Net.remove_player(idx), 110, 16), "ui_loeschen", "Entfernen")
	return row


## Knopf in der Farbe eines Spielers (Bildmodus: Farbe erkennt das Kind wieder).
func _color_button(b: Button, color: Color) -> void:
	for state in ["normal", "hover", "pressed"]:
		var st := MenuStyle.button_style(color.darkened(0.45).lerp(MenuStyle.BUTTON_COLOR, 0.3))
		if state == "hover":
			st.bg_color = st.bg_color.lightened(0.15)
		b.add_theme_stylebox_override(state, st)


## Anzeige-Modus gewechselt: dynamisch gebaute Listen neu aufbauen.
func _on_anzeige_changed() -> void:
	_refresh_lobby()
	if _load_page.visible:
		_show_load()
	elif _slot_page.visible:
		_show_slots()
	elif _find_page.visible:
		_refresh_found()


# --------------------------------------------------------------- Aktionen

func _player_name() -> String:
	var n := _name_edit.text.strip_edges() if _name_edit else ""
	if n == "":
		n = str(Net.load_setting("name", "Spieler"))
	Net.save_setting("name", n)
	return n


func _on_host() -> void:
	var err := Net.host_game(_player_name())
	if err != "":
		_on_status(err)
		return
	_show_lobby()


func _host_saved(id: String) -> void:
	var err := Net.host_saved(id)
	if err != "":
		_load_status.text = err
		return
	_show_lobby()


func _confirm_delete(id: String, title: String) -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "Spielstand löschen"
	dlg.dialog_text = "„%s“ wirklich löschen?\nDas lässt sich nicht rückgängig machen." % title
	dlg.ok_button_text = "Löschen"
	dlg.cancel_button_text = "Abbrechen"
	DriveMenu.ibtn(dlg.get_ok_button(), "ui_loeschen", "Löschen", 32)
	DriveMenu.ibtn(dlg.get_cancel_button(), "st_nein", "Abbrechen", 32)
	dlg.confirmed.connect(func():
		SaveStore.delete(id)
		_show_load())
	add_child(dlg)
	dlg.popup_centered()


func _join(ip: String) -> void:
	Net.save_setting("last_ip", ip.strip_edges())
	var err := Net.join(ip, _player_name())
	if err != "":
		_on_status(err)


func _add_player() -> void:
	Net.add_local_player(_add_edit.text)
	_add_edit.text = ""


func _on_status(text: String) -> void:
	_status.text = text
	if _load_page.visible:
		_load_status.text = text
	elif text != "" and not Net.is_active() and not _find_page.visible:
		_show_find()


func _back() -> void:
	if _lobby_page.visible and Drive.is_active():
		Net.leave()
		_drive.open_page()
		return
	if (_lobby_page.visible or _slot_page.visible) and Net.is_networked():
		Net.leave()
		_show_find()
		return
	Net.leave()
	Glob.go_to_menu()
