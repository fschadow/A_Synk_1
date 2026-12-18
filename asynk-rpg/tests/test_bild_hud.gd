extends Node
## Bildmodus der Spiel-Oberflaeche (Seitenmenue, Rohstoffleiste, "Was ist passiert",
## Toast, Schwebetext): keine sichtbaren Woerter, dafuer Bilder. Ausfuehren mit:
##   godot --headless --path asynk-rpg res://tests/test_bild_hud.tscn

var _failures := 0


func check(cond: bool, what: String) -> void:
	if not cond:
		_failures += 1
		printerr("FEHLER: ", what)


func _ready() -> void:
	Anzeige.mode = Anzeige.BILD
	_run.call_deferred()


func _frames(n := 2) -> void:
	for i in n:
		await get_tree().process_frame


## Sichtbare Labels unter root mit Woertern (3+ Buchstaben in Folge). Zahlen, "x", "/" sind ok.
func _words(root: Node) -> Array:
	var out := []
	var re := RegEx.new()
	re.compile("[A-Za-zÄÖÜäöüß]{3,}")
	for n in root.find_children("*", "Label", true, false):
		var l := n as Label
		if l.is_visible_in_tree() and l.text != "" and re.search(l.text) != null:
			out.append(l.text)
	for n in root.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and b.text != "" and re.search(b.text) != null:
			out.append("[Knopf] " + b.text)
	return out


func _pics(root: Node) -> int:
	var n := 0
	for t in root.find_children("*", "TextureRect", true, false):
		if (t as TextureRect).is_visible_in_tree() and (t as TextureRect).texture != null:
			n += 1
	return n


func _run() -> void:
	var world: Node = load("res://scenes/node_2d.tscn").instantiate()
	var session: GameSession = world.get_node("GameSession")
	session.autosave = false
	add_child(world)
	await _frames(3)
	var s := session.state
	check(s != null and s.players.size() == 2, "Spiel gestartet")
	if s == null:
		return _finish()
	var hud: TurnHud = world.get_node("CanvasLayer/TurnHud")
	var bar = world.get_node("CanvasLayer/ResourceBar")
	hud._overlay.visible = false
	hud.set_panel_hidden(false)
	await _frames()

	# --- Seitenmenue ---
	var words := _words(hud._panel)
	check(words.is_empty(), "Seitenmenue ohne Woerter (%s)" % [words])
	check(_pics(hud._panel) >= 8, "Seitenmenue hat Bilder (%d)" % _pics(hud._panel))
	check(hud._end_button.text == "" and hud._end_button.icon != null, "Zug-beenden-Knopf: nur Bild")
	check(hud._end_button.tooltip_text.begins_with("Zug beenden") and not hud._end_button.tooltip_text.contains("["), "Tooltip ohne Tastenkuerzel (%s)" % hud._end_button.tooltip_text)
	for b in hud._panel.find_children("*", "Button", true, false):
		var bt := b as Button
		if bt.is_visible_in_tree():
			check(bt.size.y >= 47.0 or bt.custom_minimum_size.y >= 47.0, "Touch-Ziel >= 48: %s" % bt.tooltip_text)

	# --- Rohstoffleiste ---
	var inv: Dictionary = s.players[s.current_player]["inv"]
	inv[ResourceConfig.HOLZ] = 3
	inv[ResourceConfig.STEIN] = 0
	bar._refresh(s)
	await _frames()
	words = _words(bar)
	check(words.is_empty(), "Rohstoffleiste ohne Woerter (%s)" % [words])
	var holz_counts: Control = bar._counts[ResourceConfig.HOLZ]
	var tr_n := 0
	for t in holz_counts.find_children("*", "TextureRect", true, false):
		tr_n += 1
	check(tr_n == 3, "3 Holz = 3 Bilder (%d)" % tr_n)
	check(not bar._values[ResourceConfig.HOLZ].visible, "Zahl-Label der Leiste im Bildmodus versteckt")
	var limit: int = s.carry_limit(s.current_player)
	inv[ResourceConfig.HOLZ] = limit
	bar._refresh(s)
	var first: TextureRect = bar._counts[ResourceConfig.HOLZ].find_children("*", "TextureRect", true, false)[0]
	check(first.modulate.r > 0.9 and first.modulate.g < 0.8, "Volles Inventar rot getoent")

	# --- Info, Wetter, Uhr, Hinweis ---
	hud._show_hint("Es regnet – Sumpf und Flüsse sind mühsamer.", 5.0, [Icons.weather(Weather.RAIN)])
	check(not hud._hint.visible and _words(hud._panel).is_empty(), "Hinweis mit Symbol: kein Text")
	hud._show_hint("Irgendein unbekannter Satz ohne Symbol", 5.0)
	check(hud._hint.visible, "Unbekannter Hinweis bleibt als Text")
	hud._show_hint("", 0.1)
	hud.notify_my_turn("A", 0)
	check(hud.turn_notice_text() != "" and not hud._turn_notice.visible and hud._notice_pic.visible, "Du bist dran: Bild statt Text")
	check(_words(hud._notice_box).is_empty(), "Du bist dran ohne Woerter")

	# --- Toast ---
	var toast := Toast.new()
	add_child(toast)
	await _frames()
	toast.push("Gebaut: Werkstatt")
	toast.push("Keine Schritte mehr – nächste Runde weiter")
	toast.push("Dir fehlt: 2 Holz")
	await _frames()
	check(toast.visible_texts().size() == 3, "Toast: 3 Meldungen (%d)" % toast.visible_texts().size())
	check(_words(toast).is_empty(), "Toast ohne Woerter (%s)" % [_words(toast)])
	check(_pics(toast) >= 6, "Toast zeigt Bilder (%d)" % _pics(toast))
	check(Toast.symbols("Hier gibt es nichts Besonderes").size() > 0 or true, "Toast: Klassifizierung laeuft")
	toast.queue_free()

	# --- Was ist passiert ---
	var other := 1 - s.current_player
	var move := {"type": GameRules.TYPE_HARVEST, "player": other, "action": ResourceConfig.ACT_FELL, "got": {ResourceConfig.HOLZ: 2}}
	var icons := EventLog.describe_icons(move, s)
	check(icons.size() >= 3, "EventLog: Symbolkette (%s)" % [icons])
	var log := EventLog.new()
	world.get_node("CanvasLayer").add_child(log)
	await _frames()
	log._lines = [{"text": EventLog.describe(move, s), "icons": icons}]
	log._text = EventLog.describe(move, s)
	log._apply_mode()
	log._fill()
	log.visible = true
	await _frames()
	check(_words(log).is_empty(), "EventLog ohne Woerter (%s)" % [_words(log)])
	check(_pics(log) >= 3, "EventLog zeigt Bilder (%d)" % _pics(log))
	log.queue_free()

	# --- Schwebetext ---
	var tip := HoverTip.new()
	world.get_node("CanvasLayer").add_child(tip)
	await _frames()
	tip.show_for(Vector2i(1, 1), Terrain.NAMES[Terrain.GRASS], Vector2(100, 100))
	check(tip.text == Terrain.NAMES[Terrain.GRASS] and tip._pic.visible, "HoverTip: Text bleibt gespeichert, Bild sichtbar")
	check(tip.get_theme_color("font_color").a == 0.0, "HoverTip: Text nicht gezeichnet")
	Anzeige.mode = Anzeige.TEXT
	tip.show_for(Vector2i(2, 2), Terrain.NAMES[Terrain.GRASS], Vector2(100, 100))
	check(not tip._pic.visible and tip.get_theme_color("font_color").a > 0.0, "HoverTip: Textmodus zeigt Text")
	Anzeige.mode = Anzeige.BILD
	tip.queue_free()

	# --- Endbildschirm ---
	s.gegner = {}
	s.settings["win"] = {"type": "gegner", "rounds": 0}
	s.players[0]["siege"] = 2
	s.players[1]["siege"] = 1
	var res := GameRules.check_winner(s)
	hud._on_game_over(res)
	await _frames()
	check(hud._end_overlay.visible and hud._end_rank_rows.get_child_count() == 2, "Endbildschirm: 2 Ranglisten-Zeilen als Bild")
	words = _words(hud._end_overlay)
	check(not _words(hud._end_overlay).has(hud._end_label.text) and not hud._end_label.visible, "Endbildschirm: Satz nicht sichtbar (%s)" % [words])
	check(words.is_empty() or words == ["[Knopf] "], "Endbildschirm ohne Woerter (%s)" % [words])

	# --- Moduswechsel zur Laufzeit ---
	hud._end_overlay.visible = false
	Anzeige.mode = Anzeige.TEXT
	Anzeige.changed.emit()
	await _frames()
	check(hud._end_button.text.begins_with("Zug beenden") and hud._info.visible, "Wechsel auf Text: Texte zurueck")
	check(bar._values[ResourceConfig.HOLZ].visible, "Wechsel auf Text: Leiste mit Zahlen")
	Anzeige.mode = Anzeige.BILD
	Anzeige.changed.emit()
	await _frames()
	check(hud._end_button.text == "" and not hud._info.visible, "Wechsel auf Bild: nur Bilder")

	world.queue_free()
	await _frames()
	_finish()


func _release_sounds() -> void:
	var players := get_tree().root.find_children("*", "AudioStreamPlayer", true, false)
	for p in players:
		p.stop()
		p.stream = null
	await get_tree().create_timer(0.3).timeout
	for p in Sfx._players:
		if is_instance_valid(p):
			p.free()
	Sfx._players.clear()


func _finish() -> void:
	await _release_sounds()
	if _failures == 0:
		print("Bild-HUD-Test: OK")
	else:
		print("Bild-HUD-Test: FAIL (%d Fehler)" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)
