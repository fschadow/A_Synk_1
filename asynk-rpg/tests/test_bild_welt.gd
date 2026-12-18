extends Node
## Bild-Modus der Spielwelt: Feldinfo, Feldmenue, Karten-Symbole und Dialoge zeigen
## keine Wort-Beschriftungen mehr (Tooltips bleiben). Laedt die echte Spielszene.
##   godot --headless --path asynk-rpg res://tests/test_bild_welt.tscn

var _failures := 0
var _checks := 0


func check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FEHLER: ", what)


func _ready() -> void:
	Anzeige.mode = Anzeige.BILD
	_run.call_deferred()


## Modus wechseln wie die Einstellungen, aber ohne user://settings.cfg zu schreiben.
func _mode(m: int) -> void:
	Anzeige.mode = m
	Anzeige.changed.emit()


func _frames(n := 2) -> void:
	for i in n:
		await get_tree().process_frame


## Sichtbare Labels/Knoepfe mit Buchstaben im Text (Zahlen und "×" sind erlaubt).
func _words(root: Node) -> Array:
	var out := []
	var re := RegEx.new()
	re.compile("[A-Za-zÄÖÜäöüß]")
	var stack := [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Control and (n as Control).is_visible_in_tree():
			var t := ""
			if n is Label:
				t = (n as Label).text
			elif n is Button:
				t = (n as Button).text
			if t != "" and re.search(t) != null:
				out.append(t)
	return out


func _count_textures(root: Node) -> int:
	var n := 0
	var stack := [root]
	while not stack.is_empty():
		var x: Node = stack.pop_back()
		for c in x.get_children():
			stack.append(c)
		if x is TextureRect and (x as TextureRect).texture != null and (x as TextureRect).is_visible_in_tree():
			n += 1
	return n


func _run() -> void:
	var world: Node = load("res://scenes/node_2d.tscn").instantiate()
	var session: GameSession = world.get_node("GameSession")
	session.autosave = false
	add_child(world)
	await _frames()
	var s := session.state
	check(s != null, "Spiel gestartet")
	if s == null:
		return _finish()
	world.get_node("CanvasLayer/TurnHud")._overlay.visible = false
	var me := s.current_player
	var pos: Vector2i = s.players[me]["pos"]
	var pid: String = s.players[me]["id"]

	# --- Feldinfo: erkundete Felder mit Objekten, plus Start- und Nachbarfeld ---
	var cells: Array = [pos]
	for c in session.map.cells():
		if cells.size() > 24:
			break
		if session.map.is_walkable(c) and s.is_explored(me, c) and not session.objects.ids_at(c).is_empty():
			cells.append(c)
	for n in session.map.neighbors(pos):
		cells.append(n)
	var info_rows := 0
	for c in cells:
		world.tile_info.show_at(c, Vector2(300, 300))
		await _frames(1)
		var w := _words(world.tile_info)
		check(w.is_empty(), "Feldinfo %s ohne Wort-Labels: %s" % [c, w])
		check(world.tile_info.text() != "", "Feldinfo-Text bleibt als Tooltip-Quelle erhalten")
		info_rows += _count_textures(world.tile_info)
	check(info_rows > cells.size(), "Feldinfo zeigt Bilder (%d)" % info_rows)
	# Unerkundetes Feld
	var far := pos
	for c in session.map.cells():
		if session.map.is_walkable(c) and not s.is_explored(me, c):
			far = c
			break
	if far != pos:
		world.tile_info.show_at(far, Vector2(300, 300))
		check(_words(world.tile_info).is_empty() and _count_textures(world.tile_info) >= 1, "Feldinfo: Unerkundet als Bild")
	world.tile_info.hide_info()
	# Modus TEXT/BEIDES derselben Info
	world.tile_info.show_at(pos, Vector2(300, 300))
	_mode(Anzeige.TEXT)
	check(world.tile_info._label.visible and not world.tile_info._rows.visible, "Feldinfo TEXT: nur Text")
	_mode(Anzeige.BEIDES)
	check(world.tile_info._label.visible and world.tile_info._rows.visible, "Feldinfo BEIDES: Bild und Text")
	_mode(Anzeige.BILD)
	check(not world.tile_info._label.visible and world.tile_info._rows.visible, "Feldinfo BILD: nur Bilder")
	world.tile_info.hide_info()

	# --- Feldmenue an echten Feldern ---
	var menu_cells: Array = [pos]
	menu_cells.append_array(session.map.neighbors(pos))
	for c in cells:
		menu_cells.append(c)
	var buttons := 0
	for c in menu_cells:
		world.open_tile_menu(c, Vector2(300, 300))
		await _frames(1)
		if not world.tile_menu.visible:
			continue
		var w2 := _words(world.tile_menu)
		check(w2.is_empty(), "Feldmenue %s ohne Wort-Labels: %s" % [c, w2])
		for b in world.tile_menu._box.get_children():
			if b is Button:
				buttons += 1
				check(b.tooltip_text != "", "Menueknopf hat Tooltip (%s)" % b.get_meta("id", ""))
				check(b.custom_minimum_size.y >= 48.0, "Menueknopf touchgross (%s)" % b.get_meta("id", ""))
		world.tile_menu.close()
	check(buttons > 3, "Feldmenues hatten Knoepfe (%d)" % buttons)

	# --- Bau-/Herstell-Liste mit Kosten als Bildreihe, gesperrt = Schloss + rote Kosten ---
	var entries := [
		{"id": "build_lagerhaus", "action": "build", "item": "", "target": "lagerhaus",
			"text": "Bauen: Lagerhaus (4 Holz, 2 Stein)", "enabled": false, "reason": "Nicht genug Holz"},
		{"id": "craft_axt", "action": "craft", "item": "tool", "target": "axt",
			"text": "Werkzeug: Axt (3 Holz, 1 Stein)", "enabled": true, "reason": ""},
		{"id": "craft_boot", "action": "craft", "item": "vehicle", "target": "boot",
			"text": "Fahrzeug: Boot", "enabled": true, "reason": ""},
		{"id": "craft_speer", "action": "craft", "item": "gear", "target": "speer",
			"text": "Ausrüstung: Speer", "enabled": true, "reason": ""},
		{"id": "project_bruecke", "action": "project", "item": "holz", "target": "d", "project": "bruecke",
			"amount": 3, "text": "Für das Dorf bauen (Brücke)", "enabled": true, "reason": ""},
		{"id": "vorrat", "action": "vorrat", "item": "obst", "target": "d", "amount": 12,
			"text": "Für den Winter einlagern (12 Obst)", "enabled": true, "reason": ""},
		{"id": "walk", "action": "walk", "item": "", "target": "", "text": "Hinlaufen (3 Runden)", "enabled": true, "reason": ""},
		{"id": "fell", "action": "fell", "item": "", "target": "", "text": "Fällen", "enabled": true, "reason": ""},
		{"id": "mine_stein", "action": "mine", "item": "stein", "target": "", "text": "Abbauen ▸ Stein", "enabled": true, "reason": ""},
		{"id": "info", "action": "info", "item": "", "target": "", "text": "Info zum Feld", "enabled": true, "reason": ""},
		{"id": "unbekannt", "text": "Seltsame Aktion", "enabled": true, "reason": ""},
	]
	world.tile_menu.open(entries, pos, Vector2(300, 300), "Wiese", "gel_grass")
	await _frames(2)
	var words := _words(world.tile_menu)
	check(words == ["Seltsame Aktion"], "Eintrag ohne Bild bleibt Text, alles andere Bild: %s" % [words])
	var locked: Button = null
	for b in world.tile_menu._box.get_children():
		if b is Button and b.get_meta("id", "") == "build_lagerhaus":
			locked = b
	check(locked != null and locked.text == "" and not locked.get_meta("enabled"), "Bau-Knopf: nur Bild, gesperrt")
	if locked != null:
		check(locked.modulate.a < 0.9, "Gesperrter Eintrag ausgegraut")
		check(locked.get_child_count() > 0 and _count_textures(locked) >= 4, "Bau-Knopf: Bilder fuer Aktion, Gebaeude, Kosten, Schloss (%d)" % _count_textures(locked))
		locked.pressed.emit()
		check(world.tile_menu.refusal_text() == "Nicht genug Holz", "Gesperrt antippen: Grund gespeichert")
		check(not world.tile_menu._why.visible and world.tile_menu._why_row.visible, "Grund im Bild-Modus nur als Zeichen")
	check(world.tile_menu.choose("craft_axt"), "Werkzeug waehlbar")
	world.tile_menu.open([], pos, Vector2(300, 300), "")
	await _frames(1)
	check(_words(world.tile_menu).is_empty() and _count_textures(world.tile_menu) >= 1, "Leeres Menue: Verbotszeichen statt Satz")
	# TEXT-Modus: unveraendert
	_mode(Anzeige.TEXT)
	world.tile_menu.open(entries, pos, Vector2(300, 300), "Wiese", "gel_grass")
	await _frames(1)
	var bt: Button = null
	for b in world.tile_menu._box.get_children():
		if b is Button and b.get_meta("id", "") == "build_lagerhaus":
			bt = b
	check(bt != null and bt.text == "Bauen: Lagerhaus (4 Holz, 2 Stein)" and bt.icon != null, "TEXT-Modus: Knopf wie vorher")
	check(world.tile_menu._title.visible and not world.tile_menu._title_icon.visible, "TEXT-Modus: Titel als Text")
	world.tile_menu.close()
	_mode(Anzeige.BEIDES)
	world.tile_menu.open(entries, pos, Vector2(300, 300), "Wiese", "gel_grass")
	await _frames(1)
	check(_words(world.tile_menu).has("Bauen: Lagerhaus (4 Holz, 2 Stein)"), "BEIDES: Bild und Text im Knopf")
	world.tile_menu.close()
	_mode(Anzeige.BILD)

	# --- Karten-Symbole zeichnen (Bild-Modus) ohne Fehler ---
	var ev: EnemyView = world.enemy_view
	s.gegner = {"t_nah": {"kind": Combat.WOLF, "cell": pos, "hp": 5, "max_hp": 5}}
	for node in [world.resource_pips, world.site_view, ev, world.path_preview]:
		node.queue_redraw()
	var near := pos
	for n in session.map.neighbors(pos):
		if session.map.is_walkable(n):
			near = n
			break
	world.path_preview.show_route(near)
	await _frames(3)
	check(Icons.has("feind_wolf") and Icons.has(Icons.enemy(Combat.GEIST)), "Gegnerbilder vorhanden")
	for k in ResourcePips.ICON_NAMES:
		check(Icons.has(ResourcePips.ICON_NAMES[k]), "Kartenbild %s" % ResourcePips.ICON_NAMES[k])
	for k in Sites.ICONS:
		check(Icons.has(Icons.place(k)), "Ortsbild %s" % Icons.place(k))
	s.gegner = {}
	world.path_preview.clear()

	# --- Dialoge ---
	world.ask_quit()
	await _frames(2)
	check(world._quit_dialog.visible and world._quit_dialog.dialog_text == "", "Verlassen-Dialog: kein Satz im Bild-Modus")
	check(world._quit_dialog.get_ok_button().text == "" and world._quit_dialog.get_ok_button().icon != null, "Verlassen: Haken-Knopf")
	check(world._quit_dialog.get_ok_button().tooltip_text == "Verlassen", "Verlassen: Tooltip")
	check(world._quit_dialog.get_cancel_button().text == "" and world._quit_dialog.get_cancel_button().icon != null, "Weiterspielen: Kreuz-Knopf")
	world._quit_dialog.hide()
	_mode(Anzeige.TEXT)
	world.ask_quit()
	await _frames(1)
	check(world._quit_dialog.dialog_text.begins_with("Zurück ins Hauptmenü?") and world._quit_dialog.get_ok_button().text == "Verlassen", "Verlassen-Dialog im TEXT-Modus wie vorher: [%s] [%s]" % [world._quit_dialog.dialog_text, world._quit_dialog.get_ok_button().text])
	world._quit_dialog.hide()
	_mode(Anzeige.BILD)

	# --- Toast mit Symbolen (Schnittstelle von Toast.push) ---
	world.toast.push("Gebaut: Lagerhaus", ["st_ok", "tool_hammer", Icons.building("lagerhaus")])
	await _frames(2)
	_finish()


func _finish() -> void:
	print("test_bild_welt: %d Pruefungen, %d Fehler" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)
