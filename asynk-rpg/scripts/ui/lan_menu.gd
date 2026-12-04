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
var _found_empty: Label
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
var _wait_label: Label
var _lobby_back: Button
var _slot_box: VBoxContainer
var _saves_box: VBoxContainer
var _load_status: Label
var _char_page: VBoxContainer
var _creator: CharacterCreator
var _char_index := -1
var _drive: DriveMenu


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_tree().set_quit_on_go_back(false)
	_build()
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
	MenuStyle.title(_find_page, "LAN-Spiel")
	MenuStyle.label(_find_page, "Dein Name", 18, true)
	_name_edit = MenuStyle.line_edit(_find_page, "Name", str(Net.load_setting("name", "Spieler")))
	_name_edit.max_length = 20
	var web := Net.is_web()
	if web:
		# Browser: dem Spiel des Rechners beitreten, von dem die Seite kommt
		# (Adresse ist vorausgefuellt, Knopf "Verbinden" unten).
		MenuStyle.label(_find_page, "Im Browser kann man beitreten, aber kein Spiel eröffnen.", 16, true)
		MenuStyle.label(_find_page, "Adresse des Hosts", 18, true)
	else:
		MenuStyle.button(_find_page, "Spiel eröffnen", _on_host)
	var found_title := MenuStyle.label(_find_page, "Offene Spiele im WLAN", 18, true)
	_found_box = VBoxContainer.new()
	_found_box.add_theme_constant_override("separation", 8)
	_find_page.add_child(_found_box)
	_found_empty = MenuStyle.label(_find_page, "Suche läuft …", 18, true)
	var ip_title := MenuStyle.label(_find_page, "Oder IP-Adresse des Hosts", 18, true)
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
	MenuStyle.button(ip_row, "Verbinden", func(): _join(_ip_edit.text), 140, 20)
	_status = _status_label(_find_page)
	MenuStyle.button(_find_page, "Zurück", _back)
	_version_label(_find_page)

	# --- Lobby ---
	_lobby_page = _new_page(pages)
	_lobby_title = MenuStyle.title(_lobby_page, "Lobby")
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
	MenuStyle.button(_add_row, "Hinzufügen", _add_player, 130, 18)
	_ai_button = MenuStyle.button(_add_row, "+ KI", func(): Net.add_ai_player(), 70, 18)
	_settings_box = GridContainer.new()
	_settings_box.columns = 2
	_settings_box.add_theme_constant_override("h_separation", 12)
	_settings_box.add_theme_constant_override("v_separation", 8)
	_lobby_page.add_child(_settings_box)
	_mode_option = _option_row("Spielmodus", GameModes.ORDER.map(func(id): return GameModes.MODES[id]["name"]),
		func(i): Net.set_mode(GameModes.ORDER[i]))
	MenuStyle.label(_settings_box, "", 16)
	_mode_info = MenuStyle.label(_settings_box, "", 16, true)
	_mode_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_info.custom_minimum_size.x = 260
	_combat_check = _check_row("Kampf", func(on): Net.set_mode_option("combat", on))
	_seasons_check = _check_row("Jahreszeiten", func(on): Net.set_mode_option("seasons", on))
	_limit_option = _option_row("Rundenlimit", GameModes.ROUND_LIMITS.map(func(r): return "Ohne" if r == 0 else "%d Runden" % r),
		func(i): Net.set_mode_option("round_limit", GameModes.ROUND_LIMITS[i]))
	_time_option = _option_row("Zeit pro Zug", Net.TURN_TIMES.map(_time_text),
		func(i): Net.set_turn_time(Net.TURN_TIMES[i]))
	_season_option = _option_row("Jahreszeit wechselt alle", Net.SEASON_LENGTHS.map(func(r): return "%d Runden" % r),
		func(i): Net.set_season_length(Net.SEASON_LENGTHS[i]))
	_preset_option = _option_row("Karte", MapGen.PRESETS.map(func(p): return MapGen.PRESET_NAMES[p]),
		func(i): _set_map("preset", MapGen.PRESETS[i]))
	_size_option = _option_row("Größe", MapGen.SIZE_ORDER.map(func(k): return MapGen.SIZE_NAMES[k]),
		func(i): _set_map("size", MapGen.SIZE_ORDER[i]))
	MenuStyle.label(_settings_box, "Seed", 20)
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 6)
	_settings_box.add_child(seed_row)
	_seed_edit = LineEdit.new()
	_seed_edit.placeholder_text = "Zufall"
	_seed_edit.custom_minimum_size.x = 120
	_seed_edit.add_theme_font_size_override("font_size", 20)
	_seed_edit.text_submitted.connect(func(t): _set_map("seed", int(t)))
	_seed_edit.focus_exited.connect(func(): _set_map("seed", int(_seed_edit.text)))
	seed_row.add_child(_seed_edit)
	MenuStyle.button(seed_row, "Würfeln", func(): _set_map("seed", randi_range(1, 999999)), 90, 16)
	_start_button = MenuStyle.button(_lobby_page, "Spiel starten", func(): Net.start_game())
	_wait_label = MenuStyle.label(_lobby_page, "Warte, bis der Host das Spiel startet …", 18, true)
	_lobby_back = MenuStyle.button(_lobby_page, "Zurück", _back)
	_version_label(_lobby_page)

	# --- Plaetze (laufendes LAN-Spiel) ---
	_slot_page = _new_page(pages)
	MenuStyle.title(_slot_page, "Spiel läuft schon")
	MenuStyle.label(_slot_page, "Freien Platz übernehmen oder neu einsteigen:", 20, true)
	_slot_box = VBoxContainer.new()
	_slot_box.add_theme_constant_override("separation", 8)
	_slot_page.add_child(_slot_box)
	MenuStyle.button(_slot_page, "Abbrechen", _back)

	# --- Charaktergenerator ---
	_char_page = _new_page(pages)
	_creator = CharacterCreator.new()
	_char_page.add_child(_creator)
	_creator.finished.connect(_on_char_done)
	_creator.cancelled.connect(_show_lobby)

	# --- Spiel laden ---
	_load_page = _new_page(pages)
	MenuStyle.title(_load_page, "Spiel laden")
	_saves_box = VBoxContainer.new()
	_saves_box.add_theme_constant_override("separation", 14)
	_load_page.add_child(_saves_box)
	_load_status = _status_label(_load_page)
	MenuStyle.button(_load_page, "Zurück", _back)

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


func _option_row(text: String, items: Array, on_select: Callable) -> OptionButton:
	MenuStyle.label(_settings_box, text, 20)
	var o := OptionButton.new()
	o.add_theme_font_size_override("font_size", 20)
	for item in items:
		o.add_item(item)
	o.item_selected.connect(on_select)
	_settings_box.add_child(o)
	return o


func _check_row(text: String, on_toggle: Callable) -> CheckButton:
	MenuStyle.label(_settings_box, text, 20)
	var c := CheckButton.new()
	c.add_theme_font_size_override("font_size", 20)
	c.toggled.connect(on_toggle)
	_settings_box.add_child(c)
	return c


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
		MenuStyle.button(_slot_box, "Als %s weiterspielen%s" % [p["name"], " (KI spielt gerade)" if p["ai"] else ""],
			func(): Net.claim(idx))
	if Net.players().size() < Net.MAX_PLAYERS:
		MenuStyle.button(_slot_box, "Als neuer Spieler einsteigen", func(): Net.join_as_new())


func _show_load() -> void:
	_show_page(_load_page)
	for c in _saves_box.get_children():
		c.queue_free()
	var saves := SaveStore.list()
	if saves.is_empty():
		MenuStyle.label(_saves_box, "Noch keine Spielstände.", 20, true)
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
		MenuStyle.label(row, "Alte Karte – nicht ladbar", 16, true)
	else:
		MenuStyle.button(row, "Spielen", func(): _load_status.text = Net.load_local(id), 120, 18)
	if not Net.is_web() and entry["playable"]:
		MenuStyle.button(row, "Im LAN hosten", func(): _host_saved(id), 170, 18)
	MenuStyle.button(row, "Löschen", func(): _confirm_delete(id, entry["title"]), 110, 18)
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
		MenuStyle.button(_found_box, text, func(): _join(ip), 360, 22)
	_found_empty.visible = list.is_empty() and not Net.is_web()


func _refresh_lobby() -> void:
	if not _lobby_page.visible:
		return
	var authority := Net.is_authority()
	var resume := Net.is_resume()
	_drive.refresh_lobby()
	if Drive.is_host():
		_lobby_title.text = "Drive-Spiel"
		_lobby_info.text = "Mitspieler treten mit dem Einladungscode bei und schicken dir ihren Antwortcode. Weitere Spieler an diesem Gerät und KI sind möglich."
	elif Net.is_local():
		_lobby_title.text = "Neues Spiel"
		_lobby_info.text = "Ein Spieler = Einzelspieler, mehrere = Hotseat an diesem Gerät. KI-Mitspieler sind möglich."
	elif resume:
		_lobby_title.text = "Spielstand im LAN"
		_lobby_info.text = (_ip_hint() + "\n") if authority else ""
		_lobby_info.text += "Freie Plätze können übernommen werden, neue Spieler steigen am Ende der Reihenfolge ein."
	else:
		_lobby_title.text = "LAN-Lobby"
		_lobby_info.text = _ip_hint() if authority else "%d von %d Plätzen belegt." % [Net.players().size(), Net.MAX_PLAYERS]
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
	_mode_info.text = GameModes.get_mode(mode)["beschreibung"]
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
	_start_button.text = "Spiel starten" if Net.can_start() or Net.is_local() or resume else "Spiel starten (mind. 2 Spieler)"
	var waiting := Net.not_ready_names() if Net.is_host() else []
	if not waiting.is_empty():
		_start_button.text = "Warte auf: %s" % ", ".join(waiting)
	_wait_label.visible = not authority
	_lobby_back.text = "Zurück" if Net.is_local() else "Lobby verlassen"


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
	var text := "Andere Geräte im selben WLAN finden das Spiel automatisch oder verbinden sich mit: %s" % (
		", ".join(ips) if not ips.is_empty() else "(keine LAN-Adresse gefunden)")
	var urls := Net.web_urls()
	if not urls.is_empty():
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
	if p["ai"]:
		tags.append("KI")
	elif not p["connected"]:
		tags.append("frei")
	elif Net.is_networked() and mine:
		tags.append("dieses Gerät")
	elif Net.is_networked() and int(p["peer"]) == 1:
		tags.append("Host")
	if p.get("new", false):
		tags.append("neu")
	if Net.is_networked() and not p["ai"] and p["connected"] and int(p["peer"]) != 1 and not mine:
		tags.append("bereit ✓" if p.get("ready", false) else "nicht bereit")
	var species := str(GameData.species(str(p.get("char", {}).get("species", ""))).get("name", ""))
	if species != "":
		tags.push_front(species)
	var l := MenuStyle.label(row, "%d. %s%s" % [i + 1, p["name"], "  (%s)" % ", ".join(tags) if not tags.is_empty() else ""], 20)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var idx := i
	# Team (nur bei neuen Spielen; mehrere Spieler)
	if not Net.is_resume() and Net.players().size() > 1:
		var team := OptionButton.new()
		for t in Net.LOBBY_TEAMS:
			team.add_item("Kein Team" if t == "" else "Team %s" % t)
		team.select(maxi(0, Net.LOBBY_TEAMS.find(str(p.get("team", "")))))
		team.disabled = not (mine or Net.is_authority())
		team.add_theme_font_size_override("font_size", 16)
		team.item_selected.connect(func(k): Net.set_team(idx, Net.LOBBY_TEAMS[k]))
		row.add_child(team)
	# Bereit-Haken: eigene Spieler an einem Geraet, das nicht der Host ist.
	if Net.is_client() and mine and not Net.lobby.get("running", false):
		var ready := CheckBox.new()
		ready.text = "Bereit"
		ready.add_theme_font_size_override("font_size", 18)
		ready.button_pressed = p.get("ready", false)
		ready.toggled.connect(func(on): Net.set_ready(idx, on))
		row.add_child(MenuStyle.touch(ready))
	# Charakter: fuer eigene Spieler (bei geladenen Spielen nur neue)
	if mine and (not Net.is_resume() or p.get("new", false)):
		MenuStyle.button(row, "Charakter", func(): _edit_char(idx), 120, 16)
	if Net.is_resume() and not p.get("new", false):
		if not p["connected"] or (p["ai"] and Net.is_authority()):
			MenuStyle.button(row, "Übernehmen", func(): Net.take_slot(idx), 130, 16)
		elif Net.is_host() and mine:
			MenuStyle.button(row, "Freigeben", func(): Net.free_slot(idx), 120, 16)
	elif Net.is_authority() or mine:
		MenuStyle.button(row, "Entfernen", func(): Net.remove_player(idx), 110, 16)
	return row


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
