extends Node
## Bildmodus der Menues (Hauptmenue, Lobby, Charaktergenerator, Drive, Laden):
## nur Piktogramme statt Woerter, Kacheln fuer Auswahlen, Umschalten Text/Beides.
## Ausfuehren mit:
##   godot --headless --path asynk-rpg res://tests/test_bild_menue.tscn

var _failures := 0


func check(cond: bool, what: String) -> void:
	if not cond:
		_failures += 1
		printerr("FEHLER: ", what)


func _ready() -> void:
	Anzeige.mode = Anzeige.BILD
	_run.call_deferred()


func _wait_for_scene(path: String) -> Node:
	for i in 60:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		if cur and cur.scene_file_path == path:
			for j in 3:
				await get_tree().process_frame
			return cur
	return null


func _set_mode(m: int) -> void:
	Anzeige.mode = m
	Anzeige.changed.emit()
	await get_tree().process_frame


## Sichtbare Knoepfe unter root.
func _visible_buttons(root: Node) -> Array:
	return root.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree())


## Sichtbare Knoepfe mit Wort-Text (ausser Ziffern/Buchstaben-Kuerzel A-D).
func _word_buttons(root: Node) -> Array:
	var num := RegEx.create_from_string("^\\d+\\s?(s|h|')?$")
	return _visible_buttons(root).filter(func(b): return b.text.length() > 1 and num.search(b.text) == null)


func _icon_less(root: Node) -> Array:
	return _visible_buttons(root).filter(func(b): return b.icon == null and not (b is CheckButton))


## Sichtbare Labels mit Buchstaben (Woerter), ohne erlaubte Ausnahmen.
func _word_labels(root: Node, allowed: Array) -> Array:
	var out := []
	for l in root.find_children("*", "Label", true, false):
		if not l.is_visible_in_tree() or l.text == "" or l.text in allowed:
			continue
		# "3. Anna" = Spielername, "1 Runden" usw. sind Daten
		out.append(l.text)
	return out


func _run() -> void:
	get_tree().current_scene = null
	SaveStore.dir = "user://test_saves_bild"
	SaveStore.clear_all()

	# --- Hauptmenue ---
	get_tree().change_scene_to_file(Glob.MENU_SCENE)
	var menu := await _wait_for_scene(Glob.MENU_SCENE)
	check(menu != null, "Hauptmenue geladen")
	var btns := _visible_buttons(menu)
	check(btns.size() >= 5, "Hauptmenue: Knoepfe sichtbar (%d)" % btns.size())
	check(_word_buttons(menu).is_empty(), "Hauptmenue: keine Knopftexte (%s)" % [_word_buttons(menu).map(func(b): return b.text)])
	check(_icon_less(menu).is_empty(), "Hauptmenue: jeder Knopf hat ein Bild")
	check(_word_labels(menu, ["AsynkRPG", Net.version_text()]).is_empty(),
		"Hauptmenue: keine Wort-Labels (%s)" % [_word_labels(menu, ["AsynkRPG", Net.version_text()])])
	for b in btns:
		check(b.tooltip_text != "", "Hauptmenue: Knopf mit Tooltip")
	# Textmodus: wie bisher
	await _set_mode(Anzeige.TEXT)
	var texts := _visible_buttons(menu).map(func(b): return b.text)
	check("Neues Spiel" in texts and "Einstellungen" in texts, "Hauptmenue Text: Beschriftungen da")
	check(_visible_buttons(menu).all(func(b): return b.icon == null), "Hauptmenue Text: keine Bilder")
	await _set_mode(Anzeige.BEIDES)
	check(_visible_buttons(menu).all(func(b): return b.icon != null and b.text != ""), "Hauptmenue Beides: Bild und Text")
	await _set_mode(Anzeige.BILD)

	# --- Lobby (lokal) ---
	Glob.open_game_menu(Glob.MENU_NEW)
	var lobby := await _wait_for_scene(Glob.LAN_SCENE)
	check(lobby != null, "Lobby geladen")
	Net.add_local_player("Ben")
	Net.add_ai_player()
	await get_tree().process_frame
	var page: Control = lobby._lobby_page
	check(page.visible, "Lobby sichtbar")
	check(_word_buttons(page).is_empty(), "Lobby: keine Knopftexte (%s)" % [_word_buttons(page).map(func(b): return b.text)])
	check(_icon_less(page).is_empty(), "Lobby: jeder Knopf hat ein Bild (%s)" % [_icon_less(page).map(func(b): return b.get_path())])
	var opt_visible := page.find_children("*", "OptionButton", true, false).filter(func(o): return o.is_visible_in_tree())
	check(opt_visible.is_empty(), "Lobby: keine Auswahllisten sichtbar")
	for o in [lobby._mode_option, lobby._limit_option, lobby._time_option, lobby._preset_option, lobby._size_option]:
		var row: Control = o.get_meta("tile_row")
		check(row.is_visible_in_tree() and row.get_child_count() == o.item_count, "Lobby: Kachelreihe mit %d Kacheln" % o.item_count)
	check(lobby._mode_option.get_meta("tile_row").get_child_count() == GameModes.ORDER.size(), "Eine Kachel je Spielmodus")
	# Kachel druecken: Spielmodus Punkte-Rennen
	var mode_row: Control = lobby._mode_option.get_meta("tile_row")
	mode_row.get_child(GameModes.ORDER.find(GameModes.RENNEN)).pressed.emit()
	check(Net.game_mode() == GameModes.RENNEN, "Kachel waehlt Spielmodus")
	check(mode_row.get_child(GameModes.ORDER.find(GameModes.RENNEN)).button_pressed, "gewaehlte Kachel hervorgehoben")
	check(not mode_row.get_child(0).button_pressed, "andere Kachel nicht gewaehlt")
	var size_row: Control = lobby._size_option.get_meta("tile_row")
	size_row.get_child(2).pressed.emit()
	check(MapGen.SIZE_ORDER[2] == str(lobby._map_settings()["size"]), "Kachel waehlt Kartengroesse")
	# Wort-Labels: nur Spielernamen (nummeriert), Version, Seed-Eingabe
	var words := _word_labels(page, [Net.version_text()]).filter(func(t): return not t.contains(". "))
	check(words.is_empty(), "Lobby: keine Wort-Labels (%s)" % [words])
	# Bildmodus: Team-Knopf statt Auswahlliste, Schalter vorhanden
	check(lobby._combat_check.is_visible_in_tree(), "Kampf-Schalter da")
	# Umschalten auf Text: Listen statt Kacheln
	await _set_mode(Anzeige.TEXT)
	check(lobby._mode_option.is_visible_in_tree() and not mode_row.is_visible_in_tree(), "Text: Liste statt Kacheln")
	check(_visible_buttons(page).any(func(b): return b.text == "Spiel starten"), "Text: Spiel starten")
	await _set_mode(Anzeige.BEIDES)
	check(not lobby._mode_option.is_visible_in_tree() and mode_row.is_visible_in_tree(), "Beides: Kacheln")
	check(mode_row.get_child(0).text != "" and mode_row.get_child(0).icon != null, "Beides: Kachel mit Bild und Text")
	await _set_mode(Anzeige.BILD)

	# --- Charaktergenerator ---
	lobby._edit_char(0)
	await get_tree().process_frame
	var creator: CharacterCreator = lobby._creator
	check(creator.is_visible_in_tree(), "Charaktergenerator sichtbar")
	for i in 30:
		await get_tree().process_frame
		if CharacterCreator._species_tex.size() >= GameData.species_order().size():
			break
	check(CharacterCreator._species_tex.size() == GameData.species_order().size(), "Tierart-Portraets gezeichnet")
	for b in creator._species_box.get_children():
		check(b.icon != null and b.text == "", "Tierart-Knopf nur als Portraet")
	check(_word_buttons(creator).is_empty(), "Charakter: keine Knopftexte (%s)" % [_word_buttons(creator).map(func(b): return b.text)])
	var noicon := _icon_less(creator).filter(func(b): return not b.has_meta("species") and b.get_parent() != creator._fur_box and b.get_parent() != creator._cloth_box)
	check(noicon.is_empty(), "Charakter: Knoepfe mit Bild (%s)" % [noicon.map(func(b): return b.get_path())])
	check(creator._attr_rows.size() == 7 and creator._attr_rows["str"]["plus"].icon != null, "Charakter: + / - als Bild")
	check(creator._derived_icons.get_child_count() == 5, "Charakter: abgeleitete Werte als Bilder")
	check(creator._points_icons.get_child_count() > 0, "Charakter: Punkte als Sterne")
	creator._on_anzeige_changed()
	var cwords := _word_labels(creator, []).filter(func(t): return not t.is_valid_int() and not t.begins_with("×") and not t.contains("+"))
	check(cwords.size() <= 1, "Charakter: kaum Wort-Labels (%s)" % [cwords])
	await _set_mode(Anzeige.TEXT)
	check(creator._species_box.get_child(0).text != "" and creator._species_box.get_child(0).icon == null, "Charakter Text: Tierart als Text")
	check(creator._derived.is_visible_in_tree(), "Charakter Text: Werte als Text")
	await _set_mode(Anzeige.BILD)
	creator.cancelled.emit()
	await get_tree().process_frame

	# --- Spiel laden ohne Staende / Zurueck ---
	Net.leave()
	Glob.open_game_menu(Glob.MENU_LOAD)
	var load_menu := await _wait_for_scene(Glob.LAN_SCENE)
	check(_word_buttons(load_menu._load_page).is_empty(), "Laden: keine Knopftexte")

	# --- LAN-Suche ---
	Glob.open_game_menu(Glob.MENU_LAN)
	var lan := await _wait_for_scene(Glob.LAN_SCENE)
	check(lan._find_page.visible, "LAN-Seite sichtbar")
	check(_word_buttons(lan._find_page).is_empty(), "LAN: keine Knopftexte (%s)" % [_word_buttons(lan._find_page).map(func(b): return b.text)])
	check(_icon_less(lan._find_page).is_empty(), "LAN: Knoepfe mit Bild")

	# --- Drive ---
	Drive.use_backend(DriveLocalBackend.new("user://test_drive_bild"))
	Glob.open_game_menu(Glob.MENU_DRIVE)
	var dmenu := await _wait_for_scene(Glob.LAN_SCENE)
	var drive: DriveMenu = dmenu._drive
	check(drive.page.visible, "Drive-Seite sichtbar")
	check(_word_buttons(drive.page).is_empty(), "Drive: keine Knopftexte (%s)" % [_word_buttons(drive.page).map(func(b): return b.text)])
	check(_icon_less(drive.page).is_empty(), "Drive: Knoepfe mit Bild")
	var backend_row: Control = drive._backend_option.get_meta("tile_row")
	check(backend_row.is_visible_in_tree() and not drive._backend_option.is_visible_in_tree(), "Drive: Speicher als Kacheln")
	Drive.use_backend(null)

	Net.leave()
	SaveStore.clear_all()
	Anzeige.mode = Anzeige.BILD
	print("Bild-Menue-Test: ", "OK" if _failures == 0 else "%d Fehler" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)
