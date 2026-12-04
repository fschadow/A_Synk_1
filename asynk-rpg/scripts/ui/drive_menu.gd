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
var _backend_option: OptionButton
var _login_button: Button
var _code_box: VBoxContainer
var _code_label: Label
var _code_url := ""
var _name_edit: LineEdit
var _invite_edit: LineEdit
var _status: Label
var _setup_box: GridContainer
var _setup_edits := {}
var _wait_info: Label
var _answer_edit: LineEdit
var _wait_players: Label
var _wait_left := -1.0
var _polling := false
var _invite_show: LineEdit
var _answer_in: LineEdit
var _lobby_status: Label
var _deadline: OptionButton


func build(pages: Container, new_page: Callable, show_page: Callable, show_lobby: Callable,
		lobby_page: VBoxContainer, before: Control, back: Callable) -> void:
	_show_page = show_page
	_show_lobby = show_lobby

	# --- Drive-Startseite ---
	page = new_page.call(pages)
	MenuStyle.title(page, "Google Drive")
	var info := MenuStyle.label(page, "Spielt abwechselnd, wann jeder Zeit hat: jeder Zug landet in einer Datei in deinem Google Drive.", 17, true)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	page.add_child(row)
	MenuStyle.label(row, "Speicher", 18)
	_backend_option = OptionButton.new()
	_backend_option.add_item("Google Drive")
	_backend_option.add_item("Lokaler Testordner (dieser PC)")
	_backend_option.add_theme_font_size_override("font_size", 18)
	_backend_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_backend_option.item_selected.connect(func(i):
		Drive.set_backend_kind(Drive.BACKEND_GOOGLE if i == 0 else Drive.BACKEND_LOCAL)
		refresh())
	row.add_child(_backend_option)
	_account = MenuStyle.label(page, "", 18, true)
	_account.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_login_button = MenuStyle.button(page, "Mit Google anmelden", _on_login, 360, 22)
	_code_box = VBoxContainer.new()
	_code_box.visible = false
	page.add_child(_code_box)
	MenuStyle.label(_code_box, "Öffne die Adresse und gib diesen Code ein:", 17, true)
	_code_label = MenuStyle.title(_code_box, "", 34)
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	_code_box.add_child(code_row)
	MenuStyle.button(code_row, "Adresse öffnen", func(): OS.shell_open(_code_url), 170, 18)
	MenuStyle.button(code_row, "Code kopieren", func(): DisplayServer.clipboard_set(_code_label.text), 170, 18)
	MenuStyle.label(page, "Dein Name", 18, true)
	_name_edit = MenuStyle.line_edit(page, "Name", str(Net.load_setting("name", "Spieler")))
	_name_edit.max_length = 20
	MenuStyle.button(page, "Neues Drive-Spiel eröffnen", _on_host)
	MenuStyle.label(page, "Oder mit Einladungscode beitreten", 18, true)
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	page.add_child(join_row)
	_invite_edit = MenuStyle.line_edit(join_row, "Einladungscode")
	_invite_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuStyle.button(join_row, "Einfügen", func(): _invite_edit.text = DisplayServer.clipboard_get().strip_edges(), 110, 18)
	MenuStyle.button(page, "Beitreten", _on_join, 360, 22)
	_status = MenuStyle.label(page, "", 18)
	_status.add_theme_color_override("font_color", Color(1, 0.75, 0.4))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	MenuStyle.button(page, "Einrichtung (Google-Zugangsdaten)", func(): _setup_box.visible = not _setup_box.visible, 360, 18)
	_setup_box = GridContainer.new()
	_setup_box.columns = 2
	_setup_box.visible = false
	_setup_box.add_theme_constant_override("h_separation", 8)
	page.add_child(_setup_box)
	for key in ["api_key", "client_id", "client_secret", "web_client_id"]:
		MenuStyle.label(_setup_box, {"api_key": "API-Schlüssel", "client_id": "Client-ID (Gerät)",
			"client_secret": "Client-Secret", "web_client_id": "Client-ID (Web)"}[key], 16)
		var e := LineEdit.new()
		e.text = Drive.auth.config[key]
		e.custom_minimum_size.x = 260
		e.add_theme_font_size_override("font_size", 16)
		_setup_box.add_child(e)
		_setup_edits[key] = e
	MenuStyle.label(_setup_box, "", 16)
	MenuStyle.button(_setup_box, "Speichern", _save_setup, 160, 16)
	MenuStyle.button(page, "Zurück", back)

	# --- Warten auf den Host ---
	wait_page = new_page.call(pages)
	MenuStyle.title(wait_page, "Drive-Spiel beitreten")
	_wait_info = MenuStyle.label(wait_page, "", 18, true)
	_wait_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	MenuStyle.label(wait_page, "Dein Antwortcode – schick ihn dem Host:", 18)
	var ans_row := HBoxContainer.new()
	ans_row.add_theme_constant_override("separation", 8)
	wait_page.add_child(ans_row)
	_answer_edit = MenuStyle.line_edit(ans_row, "")
	_answer_edit.editable = false
	_answer_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuStyle.button(ans_row, "Kopieren", func(): DisplayServer.clipboard_set(_answer_edit.text), 120, 18)
	_wait_players = MenuStyle.label(wait_page, "", 17, true)
	_wait_players.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	MenuStyle.button(wait_page, "Jetzt prüfen", _poll_join)
	MenuStyle.button(wait_page, "Beitritt abbrechen", func():
		Drive.cancel_join()
		open_page())

	# --- In der Lobby des Hosts ---
	lobby_box = VBoxContainer.new()
	lobby_box.add_theme_constant_override("separation", 6)
	lobby_page.add_child(lobby_box)
	lobby_page.move_child(lobby_box, before.get_index())
	MenuStyle.label(lobby_box, "Einladungscode – schick ihn deinen Mitspielern:", 18)
	var inv_row := HBoxContainer.new()
	inv_row.add_theme_constant_override("separation", 8)
	lobby_box.add_child(inv_row)
	_invite_show = MenuStyle.line_edit(inv_row, "")
	_invite_show.editable = false
	_invite_show.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuStyle.button(inv_row, "Kopieren", func(): DisplayServer.clipboard_set(_invite_show.text), 120, 18)
	MenuStyle.label(lobby_box, "Antwortcode eines Mitspielers:", 18)
	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 8)
	lobby_box.add_child(add_row)
	_answer_in = MenuStyle.line_edit(add_row, "Antwortcode")
	_answer_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuStyle.button(add_row, "Einfügen", func(): _answer_in.text = DisplayServer.clipboard_get().strip_edges(), 110, 18)
	MenuStyle.button(add_row, "Aufnehmen", _on_add_answer, 130, 18)
	var dl_row := HBoxContainer.new()
	dl_row.add_theme_constant_override("separation", 8)
	lobby_box.add_child(dl_row)
	MenuStyle.label(dl_row, "Frist pro Zug", 18)
	_deadline = OptionButton.new()
	for h in Drive.DEADLINES:
		_deadline.add_item("keine (warten)" if h == 0 else "%d Stunden, dann KI" % h)
	_deadline.add_theme_font_size_override("font_size", 18)
	_deadline.item_selected.connect(func(i): Drive.set_deadline(Drive.DEADLINES[i]))
	dl_row.add_child(_deadline)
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
	if not google:
		_account.text = "Testmodus: Dateien liegen in einem Ordner auf diesem PC. So können mehrere Spielfenster am selben Rechner asynchron spielen."
		_login_button.visible = false
	elif not Drive.auth.is_configured():
		_account.text = "Google-Zugangsdaten fehlen. Unter „Einrichtung“ eintragen (siehe docs/drive.md)."
		_login_button.visible = false
	else:
		var logged := Drive.auth.is_logged_in()
		_account.text = "Mit Google verbunden." if logged else "Nicht angemeldet."
		_login_button.visible = true
		_login_button.text = "Abmelden" if logged else "Mit Google anmelden"


## Lobby-Teil aktualisieren (lan_menu._refresh_lobby ruft das auf).
func refresh_lobby() -> void:
	lobby_box.visible = Drive.is_host()
	_invite_show.text = Drive.invite_code()
	_deadline.select(maxi(0, Drive.DEADLINES.find(Drive.deadline_hours())))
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
	_status.text = "Warte auf die Freigabe bei Google …"
	OS.shell_open(url)


func _on_login_finished(ok: bool, message: String) -> void:
	_code_box.visible = false
	_status.text = message
	if is_instance_valid(page):
		refresh()


func _save_setup() -> void:
	var values := {}
	for k in _setup_edits:
		values[k] = _setup_edits[k].text
	Drive.auth.save_user_config(values)
	_status.text = "Zugangsdaten gespeichert."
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
