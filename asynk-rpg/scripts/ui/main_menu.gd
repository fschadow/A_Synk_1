extends Control
## Startmenue: Weiterspielen, Neues Spiel, Spiel laden, LAN-Spiel,
## Google Drive, Einstellungen, Beenden. Die Oberflaeche wird im Code gebaut (Stil aus
## MenuStyle), damit sie ohne Editor-Klickerei angepasst werden kann.

var _main_page: VBoxContainer
var _info_page: VBoxContainer
var _info_title: Label
var _info_text: Label
var _continue_button: Button
var _new_button: Button
var _load_button: Button
var _settings_page: SettingsPanel
var _info_icon: TextureRect
var _icon_buttons: Array[Button] = []
var _drive_button: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Im Menue schliesst die Android-Zurueck-Taste die App (bzw. schliesst eine Unterseite).
	get_tree().set_quit_on_go_back(false)
	_build()
	Anzeige.changed.connect(_apply_mode)
	_apply_mode()
	_continue_button.visible = SaveStore.has_any()
	_load_button.visible = _continue_button.visible
	_show_main()
	(_continue_button if _continue_button.visible else _new_button).grab_focus()
	# Meldung aus dem Netzwerk (z. B. "Verbindung zum Host verloren") anzeigen.
	if Net.last_error != "":
		_show_info("LAN-Spiel", Net.last_error)
		Net.last_error = ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if (_info_page and _info_page.visible) or (_settings_page and _settings_page.visible):
			_show_main()
		else:
			get_tree().quit()


func _build() -> void:
	var pages := MenuStyle.screen(self)

	# --- Hauptseite ---
	_main_page = MenuStyle.page(pages)
	MenuStyle.title(_main_page, "AsynkRPG", 48)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	_main_page.add_child(spacer)

	_continue_button = _ib(MenuStyle.button(_main_page, "Weiterspielen", _on_continue), "ui_weiter", "Weiterspielen")
	_new_button = _ib(MenuStyle.button(_main_page, "Neues Spiel", func(): Glob.open_game_menu(Glob.MENU_NEW)), "ui_neu", "Neues Spiel")
	_load_button = _ib(MenuStyle.button(_main_page, "Spiel laden", func(): Glob.open_game_menu(Glob.MENU_LOAD)), "ui_laden", "Spiel laden")
	_ib(MenuStyle.button(_main_page, "LAN-Spiel", func(): Glob.open_game_menu(Glob.MENU_LAN)), "ui_lan", "LAN-Spiel")
	_drive_button = _ib(MenuStyle.button(_main_page, "Google Drive", func(): Glob.open_game_menu(Glob.MENU_DRIVE)), "ui_wolke", "Google Drive")
	_ib(MenuStyle.button(_main_page, "Einstellungen", _show_settings), "ui_einstellungen", "Einstellungen")
	if OS.get_name() != "Web":
		_ib(MenuStyle.button(_main_page, "Beenden", func(): get_tree().quit()), "ui_beenden", "Beenden")
	MenuStyle.label(_main_page, Net.version_text(), 14, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Sieben Knoepfe: etwas flacher, damit alles auf kleine Bildschirme passt.
	_main_page.add_theme_constant_override("separation", 8)
	_main_page_height()

	# --- Unterseite (Drive / Einstellungen / Meldungen) ---
	_info_page = MenuStyle.page(pages, 20)
	_info_icon = TextureRect.new()
	_info_icon.texture = Icons.tex("st_warnung")
	_info_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_info_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_info_icon.custom_minimum_size = Vector2(56, 56)
	_info_page.add_child(_info_icon)
	_info_title = MenuStyle.title(_info_page, "")
	_info_text = MenuStyle.label(_info_page)
	_info_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ib(MenuStyle.button(_info_page, "Zurück", _show_main), "ui_zurueck", "Zurück")

	# --- Einstellungen ---
	_settings_page = SettingsPanel.new()
	pages.add_child(_settings_page)
	_settings_page.closed.connect(_show_main)


## Knopf mit Piktogramm (Bild/Text/Beides je nach Anzeige-Modus).
func _ib(b: Button, icon: String, text: String, px := 40) -> Button:
	# Nicht Anzeige.apply (haengt gebundene Callables an, die bei mehreren Knoepfen als
	# "already connected" gelten); stattdessen retext + eigener Aufruf je Knopf.
	b.set_meta("an_px", px)
	Anzeige.retext(b, text, icon)
	var cb := func():
		if is_instance_valid(b):
			Anzeige.retext(b, text)
	Anzeige.changed.connect(cb)
	b.tree_exiting.connect(func():
		if Anzeige.changed.is_connected(cb):
			Anzeige.changed.disconnect(cb))
	_icon_buttons.append(b)
	_center_icon(b)
	return b


func _center_icon(b: Button) -> void:
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if Anzeige.shows_text() else HORIZONTAL_ALIGNMENT_CENTER


## Hoehe der Hauptknoepfe: im Bildmodus etwas groesser (Piktogramme).
func _main_page_height() -> void:
	for b in _main_page.get_children():
		if b is Button:
			b.custom_minimum_size.y = 52 if Anzeige.shows_text() else 64


func _apply_mode() -> void:
	for b in _icon_buttons:
		if is_instance_valid(b):
			_center_icon(b)
	_main_page_height()
	# Kindermodus: kein Google Drive (LAN bleibt).
	_drive_button.visible = not Anzeige.kinder
	# Meldungsseite: im Bildmodus Warnzeichen statt Ueberschrift (Meldungstext bleibt).
	_info_icon.visible = Anzeige.shows_icon()
	_info_title.visible = Anzeige.shows_text()


## Zuletzt gespielten Spielstand lokal fortsetzen.
func _on_continue() -> void:
	var err := Net.load_local(SaveStore.latest_id())
	if err != "":
		_show_info("Weiterspielen", err)


func _show_settings() -> void:
	_settings_page.refresh()
	_main_page.visible = false
	_settings_page.visible = true
	_settings_page.get_child(-1).grab_focus()


func _show_main() -> void:
	_info_page.visible = false
	_settings_page.visible = false
	_main_page.visible = true


func _show_info(title: String, text: String) -> void:
	_info_title.text = title
	_info_text.text = text
	_main_page.visible = false
	_info_page.visible = true
	_info_page.get_child(-1).grab_focus()
