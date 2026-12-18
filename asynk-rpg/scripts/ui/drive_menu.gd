class_name DriveMenu
extends Node
## Drive-Teil des Spielmenues (Kind von lan_menu): Anmeldung, neues Drive-Spiel,
## Beitreten per Einladungscode, Warten auf den Host, und in der Lobby des
## Hosts Einladungscode + Antwortcodes. Ablauf siehe Drive (drive_sync.gd).

const WAIT_POLL := 10.0

var page: VBoxContainer
var wait_page: VBoxContainer
var lobby_box: VBoxContainer

var _show_page: Callable
var _show_lobby: Callable
var _account: Label
var _account_icon: TextureRect
var _backend_option: OptionButton
var _login_button: Button
var _code_box: VBoxContainer
var _code_label: Label
var _code_url := ""
var _name_edit: LineEdit
var _invite_edit: LineEdit
var _status: Label
var _wait_info: Label
var _answer_edit: LineEdit
var _wait_players: Label
var _wait_left := -1.0
var _polling := false
var _invite_show: LineEdit
var _answer_in: LineEdit
var _lobby_status: Label
var _deadline: OptionButton


const LABEL_COLOR := Color(0.875, 0.875, 0.875)


# --- Bild-/Text-Bausteine (auch von lan_menu und character_creator genutzt) ---

## Knopf mit Piktogramm: Bild/Text/Beides je nach Anzeige-Modus; im Bildmodus
## schmal und zentriert (nur Bild). Aktualisiert sich bei Moduswechsel selbst.
static func ibtn(b: Button, icon: String, text: String, px := 36) -> Button:
	# Nicht Anzeige.apply: das haengt gebundene Callables an, die bei mehreren Knoepfen
	# als "already connected" gelten (nur der erste wuerde den Moduswechsel mitmachen).
	b.set_meta("an_px", px)
	Anzeige.retext(b, text, icon)
	if not b.has_meta("ib_w"):
		b.set_meta("ib_w", b.custom_minimum_size.x)
		var cb := func():
			if is_instance_valid(b):
				Anzeige.retext(b, str(b.get_meta("an_text", "")))
				_ibtn_refresh(b)
		Anzeige.changed.connect(cb)
		b.tree_exiting.connect(func():
			if Anzeige.changed.is_connected(cb):
				Anzeige.changed.disconnect(cb))
	_ibtn_refresh(b)
	return b


static func _ibtn_refresh(b: Button) -> void:
	if not is_instance_valid(b):
		return
	var w: float = b.get_meta("ib_w", 0.0)
	var only_icon := not Anzeige.shows_text() and Icons.has(str(b.get_meta("an_icon", "")))
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if only_icon else HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.x = 72.0 if (only_icon and w <= 200.0) else w


## Beschriftung (dim) mit Piktogramm davor; im Bildmodus nur das Bild.
static func hint(parent: Container, icon: String, text: String, size := 18, dim := true) -> HBoxContainer:
	var row := Anzeige.label(icon, text, 28, size, MenuStyle.TEXT_DIM if dim else LABEL_COLOR)
	parent.add_child(row)
	return row


## Erklaerender Satz: nur im Text-/Beides-Modus sichtbar.
static func prose(l: Label) -> Label:
	l.visible = Anzeige.shows_text()
	var cb := func(): l.visible = Anzeige.shows_text()
	Anzeige.changed.connect(cb)
	l.tree_exiting.connect(func():
		if Anzeige.changed.is_connected(cb):
			Anzeige.changed.disconnect(cb))
	return l


## Ueberschrift mit Piktogramm davor (Bildmodus: nur Bild, optional mit Kurztext
## "short", z. B. Spielername). Liefert das Label, Text spaeter mit set_title().
static func title_row(parent: Container, icon: String, text: String, size := 36, short := "") -> Label:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(row)
	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(size + 12, size + 12)
	row.add_child(tr)
	var l := MenuStyle.title(row, text, size)
	l.set_meta("tr", tr)
	set_title(l, icon, text, short)
	var cb := func(): _title_refresh(l)
	Anzeige.changed.connect(cb)
	l.tree_exiting.connect(func():
		if Anzeige.changed.is_connected(cb):
			Anzeige.changed.disconnect(cb))
	return l


static func set_title(l: Label, icon: String, text: String, short := "") -> void:
	l.set_meta("an_text", text)
	l.set_meta("an_short", short)
	(l.get_meta("tr") as TextureRect).texture = Icons.tex(icon)
	l.get_parent().tooltip_text = text
	_title_refresh(l)


static func _title_refresh(l: Label) -> void:
	if not is_instance_valid(l):
		return
	var tr: TextureRect = l.get_meta("tr")
	var has_icon := tr.texture != null
	var text: String = l.get_meta("an_text", "")
	var short: String = l.get_meta("an_short", "")
	tr.visible = has_icon and Anzeige.shows_icon()
	if Anzeige.shows_text() or not has_icon:
		l.text = text
		l.visible = true
	else:
		l.text = short
		l.visible = short != ""


## Auswahl als Bildkacheln neben einem OptionButton: der Knopf bleibt (Text-Modus,
## Tests), im Bild-/Beides-Modus stehen stattdessen Kacheln. tiles = Liste von
## {icon, text, num (Kurztext im Bildmodus, z. B. "10"), px}. Liefert den Behaelter,
## den der Aufrufer in sein Layout einhaengt (enthaelt den OptionButton).
static func choice(o: OptionButton, tiles: Array) -> VBoxContainer:
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 6)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_child(o)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.custom_minimum_size.x = 240
	holder.add_child(row)
	o.set_meta("tile_row", row)
	for i in tiles.size():
		var t: Dictionary = tiles[i]
		var idx := i
		tile(row, str(t.get("icon", "")), str(t.get("text", "")), str(t.get("num", "")),
			int(t.get("px", 36)), func():
				o.select(idx)
				o.item_selected.emit(idx)
				sync_tiles(o))
	var vis := func():
		var tiles_on := Anzeige.mode != Anzeige.TEXT
		o.visible = not tiles_on
		row.visible = tiles_on
	vis.call()
	Anzeige.changed.connect(vis)
	holder.tree_exiting.connect(func():
		if Anzeige.changed.is_connected(vis):
			Anzeige.changed.disconnect(vis))
	return holder


## Kacheln an die Auswahl (und deren "disabled") angleichen.
static func sync_tiles(o: OptionButton) -> void:
	var row = o.get_meta("tile_row", null)
	if row == null:
		return
	var i := 0
	for t in row.get_children():
		(t as Button).set_pressed_no_signal(o.selected == i)
		(t as Button).disabled = o.disabled
		i += 1


static func tile(parent: Container, icon: String, text: String, num: String, px: int, on_press: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(56, 56)
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_stylebox_override("normal", MenuStyle.button_style(MenuStyle.BUTTON_COLOR))
	b.add_theme_stylebox_override("hover", MenuStyle.button_style(MenuStyle.BUTTON_HOVER))
	b.add_theme_stylebox_override("disabled", MenuStyle.button_style(MenuStyle.BUTTON_DISABLED))
	var sel := MenuStyle.button_style(MenuStyle.BUTTON_PRESSED)
	sel.border_color = MenuStyle.ACCENT
	sel.set_border_width_all(3)
	b.add_theme_stylebox_override("pressed", sel)
	b.add_theme_stylebox_override("hover_pressed", sel)
	b.add_theme_stylebox_override("focus", sel)
	b.set_meta("t_icon", icon)
	b.set_meta("t_text", text)
	b.set_meta("t_num", num)
	b.set_meta("t_px", px)
	b.pressed.connect(on_press)
	parent.add_child(b)
	_tile_refresh(b)
	var cb := func(): _tile_refresh(b)
	Anzeige.changed.connect(cb)
	b.tree_exiting.connect(func():
		if Anzeige.changed.is_connected(cb):
			Anzeige.changed.disconnect(cb))
	return b


static func _tile_refresh(b: Button) -> void:
	if not is_instance_valid(b):
		return
	var tex := Icons.tex(str(b.get_meta("t_icon")))
	var text: String = b.get_meta("t_text")
	b.tooltip_text = text
	if tex != null and Anzeige.shows_icon():
		b.icon = tex
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", int(b.get_meta("t_px")))
		b.text = text if Anzeige.shows_text() else str(b.get_meta("t_num"))
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if b.text == "" else HORIZONTAL_ALIGNMENT_LEFT
	else:
		b.icon = null
		b.text = text


func build(pages: Container, new_page: Callable, show_page: Callable, show_lobby: Callable,
		lobby_page: VBoxContainer, before: Control, back: Callable) -> void:
	_show_page = show_page
	_show_lobby = show_lobby

	# --- Drive-Startseite ---
	page = new_page.call(pages)
	title_row(page, "ui_wolke", "Google Drive")
	var info := MenuStyle.label(page, "Spielt abwechselnd, wann jeder Zeit hat: jeder Zug landet in einer Datei in deinem Google Drive.", 17, true)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prose(info)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	page.add_child(row)
	row.add_child(Anzeige.label("ui_lager", "Speicher", 28, 18, LABEL_COLOR))
	_backend_option = OptionButton.new()
	_backend_option.add_item("Google Drive")
	_backend_option.add_item("Lokaler Testordner (dieser PC)")
	_backend_option.add_theme_font_size_override("font_size", 18)
	_backend_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_backend_option.item_selected.connect(func(i):
		Drive.set_backend_kind(Drive.BACKEND_GOOGLE if i == 0 else Drive.BACKEND_LOCAL)
		refresh())
	row.add_child(choice(_backend_option, [
		{"icon": "ui_wolke", "text": "Google Drive", "px": 36},
		{"icon": "ui_laden", "text": "Lokaler Testordner (dieser PC)", "px": 36}]))
	var account_row := HBoxContainer.new()
	account_row.add_theme_constant_override("separation", 8)
	page.add_child(account_row)
	_account_icon = TextureRect.new()
	_account_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_account_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_account_icon.custom_minimum_size = Vector2(36, 36)
	account_row.add_child(_account_icon)
	_account = MenuStyle.label(account_row, "", 18, true)
	_account.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_account.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Anzeige.changed.connect(_refresh_account)
	_login_button = ibtn(MenuStyle.button(page, "Mit Google anmelden", _on_login, 360, 22), "ui_wolke", "Mit Google anmelden")
	_code_box = VBoxContainer.new()
	_code_box.visible = false
	page.add_child(_code_box)
	hint(_code_box, "ui_info", "Öffne die Adresse und gib diesen Code ein:", 17)
	_code_label = MenuStyle.title(_code_box, "", 34)
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	_code_box.add_child(code_row)
	ibtn(MenuStyle.button(code_row, "Adresse öffnen", func(): OS.shell_open(_code_url), 170, 18), "ui_lan", "Adresse öffnen")
	ibtn(MenuStyle.button(code_row, "Code kopieren", func(): DisplayServer.clipboard_set(_code_label.text), 170, 18), "ui_kopieren", "Code kopieren")
	hint(page, "ui_spieler", "Dein Name")
	_name_edit = MenuStyle.line_edit(page, "Name", str(Net.load_setting("name", "Spieler")))
	_name_edit.max_length = 20
	ibtn(MenuStyle.button(page, "Neues Drive-Spiel eröffnen", _on_host), "ui_neu", "Neues Drive-Spiel eröffnen")
	hint(page, "ui_team", "Oder mit Einladungscode beitreten")
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	page.add_child(join_row)
	_invite_edit = MenuStyle.line_edit(join_row, "Einladungscode")
	_invite_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ibtn(MenuStyle.button(join_row, "Einfügen", func(): _invite_edit.text = DisplayServer.clipboard_get().strip_edges(), 110, 18), "ui_einfuegen", "Einfügen")
	ibtn(MenuStyle.button(page, "Beitreten", _on_join, 360, 22), "ui_weiter", "Beitreten")
	_status = MenuStyle.label(page, "", 18)
	_status.add_theme_color_override("font_color", Color(1, 0.75, 0.4))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ibtn(MenuStyle.button(page, "Zurück", back), "ui_zurueck", "Zurück")

	# --- Warten auf den Host ---
	wait_page = new_page.call(pages)
	title_row(wait_page, "ui_wolke", "Drive-Spiel beitreten")
	_wait_info = MenuStyle.label(wait_page, "", 18, true)
	_wait_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint(wait_page, "ui_kopieren", "Dein Antwortcode – schick ihn dem Host:", 18, false)
	var ans_row := HBoxContainer.new()
	ans_row.add_theme_constant_override("separation", 8)
	wait_page.add_child(ans_row)
	_answer_edit = MenuStyle.line_edit(ans_row, "")
	_answer_edit.editable = false
	_answer_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ibtn(MenuStyle.button(ans_row, "Kopieren", func(): DisplayServer.clipboard_set(_answer_edit.text), 120, 18), "ui_kopieren", "Kopieren")
	_wait_players = MenuStyle.label(wait_page, "", 17, true)
	_wait_players.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ibtn(MenuStyle.button(wait_page, "Jetzt prüfen", _poll_join), "ui_aktualisieren", "Jetzt prüfen")
	ibtn(MenuStyle.button(wait_page, "Beitritt abbrechen", func():
		Drive.cancel_join()
		open_page()), "st_nein", "Beitritt abbrechen")

	# --- In der Lobby des Hosts ---
	lobby_box = VBoxContainer.new()
	lobby_box.add_theme_constant_override("separation", 6)
	lobby_page.add_child(lobby_box)
	lobby_page.move_child(lobby_box, before.get_index())
	hint(lobby_box, "ui_team", "Einladungscode – schick ihn deinen Mitspielern:", 18, false)
	var inv_row := HBoxContainer.new()
	inv_row.add_theme_constant_override("separation", 8)
	lobby_box.add_child(inv_row)
	_invite_show = MenuStyle.line_edit(inv_row, "")
	_invite_show.editable = false
	_invite_show.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ibtn(MenuStyle.button(inv_row, "Kopieren", func(): DisplayServer.clipboard_set(_invite_show.text), 120, 18), "ui_kopieren", "Kopieren")
	hint(lobby_box, "ui_spieler", "Antwortcode eines Mitspielers:", 18, false)
	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 8)
	lobby_box.add_child(add_row)
	_answer_in = MenuStyle.line_edit(add_row, "Antwortcode")
	_answer_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ibtn(MenuStyle.button(add_row, "Einfügen", func(): _answer_in.text = DisplayServer.clipboard_get().strip_edges(), 110, 18), "ui_einfuegen", "Einfügen")
	ibtn(MenuStyle.button(add_row, "Aufnehmen", _on_add_answer, 130, 18), "ui_plus", "Aufnehmen")
	var dl_row := HBoxContainer.new()
	dl_row.add_theme_constant_override("separation", 8)
	lobby_box.add_child(dl_row)
	dl_row.add_child(Anzeige.label("ui_uhr", "Frist pro Zug", 28, 18, LABEL_COLOR))
	_deadline = OptionButton.new()
	var dl_tiles := []
	for h in Drive.DEADLINES:
		_deadline.add_item("keine (warten)" if h == 0 else "%d Stunden, dann KI" % h)
		dl_tiles.append({"icon": "st_nein" if h == 0 else "ui_uhr", "px": 32,
			"text": "keine (warten)" if h == 0 else "%d Stunden, dann KI" % h, "num": "" if h == 0 else "%d h" % h})
	_deadline.add_theme_font_size_override("font_size", 18)
	_deadline.item_selected.connect(func(i): Drive.set_deadline(Drive.DEADLINES[i]))
	dl_row.add_child(choice(_deadline, dl_tiles))
	_lobby_status = MenuStyle.label(lobby_box, "", 17)
	_lobby_status.add_theme_color_override("font_color", Color(1, 0.75, 0.4))
	_lobby_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	Drive.auth.login_code.connect(_on_login_code)
	Drive.auth.login_finished.connect(_on_login_finished)


## Drive-Seite zeigen (bei offenem Beitritt gleich die Warteseite).
func open_page() -> void:
	if not Drive.pending_join().is_empty():
		show_wait()
		return
	_show_page.call(page)
	refresh()


func show_wait() -> void:
	_show_page.call(wait_page)
	var j := Drive.pending_join()
	_answer_edit.text = str(j.get("my_file", ""))
	_wait_info.text = "Spiel von %s. Sobald der Host deinen Antwortcode eingetragen und gestartet hat, geht es los." \
		% str(j.get("host", "?"))
	_wait_players.text = ""
	_wait_left = 0.0


func refresh() -> void:
	var google := Drive.backend_kind() == Drive.BACKEND_GOOGLE
	_backend_option.select(0 if google else 1)
	sync_tiles(_backend_option)
	if not google:
		_set_account("ui_laden", "Testmodus: Dateien liegen in einem Ordner auf diesem PC. So können mehrere Spielfenster am selben Rechner asynchron spielen.")
		_login_button.visible = false
	elif not Drive.auth.is_configured():
		_set_account("st_warnung", "Google Drive ist in dieser Version nicht eingerichtet.")
		_login_button.visible = false
	else:
		var logged := Drive.auth.is_logged_in()
		_set_account("st_ok" if logged else "st_nein", "Mit Google verbunden." if logged else "Nicht angemeldet.")
		_login_button.visible = true
		Anzeige.retext(_login_button, "Abmelden" if logged else "Mit Google anmelden", "ui_beenden" if logged else "ui_wolke")


## Kontostatus: Bild (ok/nein/Warnung) und Text je nach Anzeige-Modus.
func _set_account(icon: String, text: String) -> void:
	_account.text = text
	_account_icon.set_meta("icon", icon)
	_account_icon.tooltip_text = text
	_account_icon.mouse_filter = Control.MOUSE_FILTER_PASS
	_refresh_account()


func _refresh_account() -> void:
	if not is_instance_valid(_account_icon):
		return
	_account_icon.texture = Icons.tex(str(_account_icon.get_meta("icon", "")))
	_account_icon.visible = _account_icon.texture != null and Anzeige.shows_icon()
	_account.visible = Anzeige.shows_text() or _account_icon.texture == null


## Lobby-Teil aktualisieren (lan_menu._refresh_lobby ruft das auf).
func refresh_lobby() -> void:
	lobby_box.visible = Drive.is_host()
	_invite_show.text = Drive.invite_code()
	_deadline.select(maxi(0, Drive.DEADLINES.find(Drive.deadline_hours())))
	sync_tiles(_deadline)
	if Drive.is_host() and _lobby_status.text == "":
		_lobby_status.text = Drive.start_problem()


func _process(delta: float) -> void:
	if _wait_left < 0.0 or not wait_page.visible:
		return
	_wait_left -= delta
	if _wait_left <= 0.0:
		_wait_left = WAIT_POLL
		_poll_join()


func _player_name() -> String:
	var n := _name_edit.text.strip_edges()
	if n == "":
		n = "Spieler"
	Net.save_setting("name", n)
	return n


func _on_login() -> void:
	if Drive.auth.is_logged_in():
		Drive.auth.logout()
		refresh()
		return
	_status.text = "Anmeldung wird vorbereitet …"
	Drive.auth.start_login()


func _on_login_code(user_code: String, url: String) -> void:
	_code_url = url
	_code_label.text = user_code
	_code_box.visible = true
	# Code gleich in die Zwischenablage: auf der Google-Seite nur noch einfuegen.
	DisplayServer.clipboard_set(user_code)
	_status.text = "Code ist kopiert – auf der Google-Seite einfügen. Warte auf die Freigabe …"
	OS.shell_open(url)


func _on_login_finished(ok: bool, message: String) -> void:
	_code_box.visible = false
	_status.text = message
	if is_instance_valid(page):
		refresh()


func _on_host() -> void:
	_status.text = "Spiel wird angelegt …"
	var err: String = await Drive.host_new(_player_name())
	if err != "":
		_status.text = err
		return
	_lobby_status.text = ""
	_show_lobby.call()


func _on_join() -> void:
	if _invite_edit.text.strip_edges() == "":
		_status.text = "Bitte den Einladungscode eingeben."
		return
	_status.text = "Trete bei …"
	var res: Dictionary = await Drive.join(_invite_edit.text, _player_name())
	if res.has("error"):
		_status.text = res["error"]
		return
	_status.text = ""
	show_wait()


func _poll_join() -> void:
	if _polling:
		return
	_polling = true
	_wait_info.text = "Prüfe …"
	var r: Dictionary = await Drive.join_poll()
	_polling = false
	if not is_instance_valid(_wait_info):
		return
	_wait_info.text = r["text"]
	if r.has("players"):
		_wait_players.text = "Spieler: " + ", ".join(r["players"])


func _on_add_answer() -> void:
	_lobby_status.text = "Lese Antwortcode …"
	var err: String = await Drive.add_answer(_answer_in.text)
	if not is_instance_valid(_lobby_status):
		return
	if err == "":
		_answer_in.text = ""
		_lobby_status.text = "Aufgenommen."
	else:
		_lobby_status.text = err
