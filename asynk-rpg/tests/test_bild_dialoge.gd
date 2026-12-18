extends Node
## Bildmodus der Dialoge (Dorf, Lager, Handel, Team, Charakterbogen): keine sichtbaren
## Wort-Labels, dafuer Bilder; Textmodus bleibt wie bisher. Ausfuehren mit:
##   godot --headless --path asynk-rpg res://tests/test_bild_dialoge.tscn

var _failures := 0
var _checks := 0
var _word := RegEx.new()


func check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FEHLER: ", what)


func _frames(n := 2) -> void:
	for i in n:
		await get_tree().process_frame


## Sichtbare Woerter (mindestens zwei Buchstaben in Labels, Knopf- oder Richtext) unter n.
func _words(n: Node, out := []) -> Array:
	if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
		return out
	var t := ""
	if n is Label:
		t = n.text
	elif n is Button:
		t = n.text
	elif n is RichTextLabel:
		t = n.text
	if t != "" and _word.search(t) != null:
		out.append("%s:\"%s\"" % [n.get_class(), t.substr(0, 30)])
	for c in n.get_children():
		_words(c, out)
	return out


func _textures(n: Node) -> int:
	if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
		return 0
	var k := 1 if (n is TextureRect and n.texture != null) else 0
	if n is Button and n.icon != null:
		k += 1
	for c in n.get_children():
		k += _textures(c)
	return k


const SIZES := [Vector2i(533, 360), Vector2i(360, 533), Vector2i(1280, 720)]


## Sichtbaren Bereich auf genau w x h Basis-Pixel setzen (wie test_ui_fit).
func _set_screen(sz: Vector2i) -> void:
	var root := get_tree().root
	root.size = sz
	var base := Vector2(root.content_scale_size)
	root.content_scale_factor = 1.0 / minf(sz.x / base.x, sz.y / base.y)
	for i in 4:
		await get_tree().process_frame


func _in_scroll(c: Node) -> bool:
	var p := c.get_parent()
	while p:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


## Alles Sichtbare unter dem Dialog (ausser Scroll-Inhalt) liegt im Bild.
func _fits(d: Control, what: String) -> void:
	var vp := get_tree().root.get_visible_rect().grow(1.0)
	var bad := []
	for c in d.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or _in_scroll(c):
			continue
		if not vp.encloses(c.get_global_rect()):
			bad.append("%s %s" % [c.name if c.name != "" else c.get_class(), c.get_global_rect()])
	check(bad.is_empty(), "%s passt nicht (%s): %s" % [what, vp.size, ", ".join(bad.slice(0, 3))])


func _mode(m: int) -> void:
	Anzeige.mode = m
	Anzeige.changed.emit()


func _ready() -> void:
	_word.compile("[A-Za-zÄÖÜäöüß]{2,}")
	Anzeige.mode = Anzeige.BILD
	var world: Node = load("res://scenes/node_2d.tscn").instantiate()
	var session: GameSession = world.get_node("GameSession")
	session.autosave = false
	add_child(world)
	await _frames()
	var s := session.state
	check(s != null and s.players.size() == 2, "Spiel gestartet")
	if s == null:
		return _finish()
	world.get_node("CanvasLayer/TurnHud")._overlay.visible = false
	var me := s.current_player
	var p := s.players[me]
	for item in ResourceConfig.ITEMS:
		p["inv"][item] = 3
		p["store"][item] = 2
	p["inv"][ResourceConfig.HOLZ] = 12
	p["pos"] = p["camp"]

	# --- Lager ---
	var store: StoreDialog = world._store_dialog
	store.open()
	await _frames()
	check(_words(store).is_empty(), "Lager: keine Woerter im Bildmodus %s" % [_words(store)])
	check(_textures(store) > 20, "Lager: Bilder statt Text (%d)" % _textures(store))
	session.move_rejected.emit("Kein Platz im Lager")
	await _frames()
	check(_words(store).is_empty(), "Lager: Fehlermeldung nur als Symbol %s" % [_words(store)])
	check(store._status.text == "Kein Platz im Lager", "Lager: Text der Meldung bleibt gesetzt")
	_mode(Anzeige.TEXT)
	await _frames()
	check(_words(store).size() > 10, "Lager: Textmodus zeigt Woerter")
	_mode(Anzeige.BEIDES)
	await _frames()
	check(_words(store).size() > 10 and _textures(store) > 20, "Lager: Beides zeigt Bild und Text")
	_mode(Anzeige.BILD)
	store.close()

	# --- Charakterbogen ---
	p["xp"]["end+dex"] = Specs.xp_cost("end+dex")
	var sheet: CharacterSheet = world._sheet
	sheet.open()
	await _frames()
	check(not sheet._text.visible and sheet._vis.visible, "Bogen: Bildbogen statt Text")
	check(_words(sheet).is_empty(), "Bogen: keine Woerter im Bildmodus %s" % [_words(sheet)])
	check(_textures(sheet) > 30, "Bogen: Bilder (%d)" % _textures(sheet))
	var train := sheet._actions.get_children().size()
	check(train >= 1, "Bogen: Knopfreihe fuer den Attributpunkt (%d)" % train)
	_mode(Anzeige.TEXT)
	await _frames()
	check(sheet._text.visible and not sheet._vis.visible, "Bogen: Textmodus zeigt Text")
	check(sheet._actions.get_children().filter(func(b): return b.text.contains("END+DEX")).size() == 2,
		"Bogen: Textmodus 2 Knoepfe fuer den Attributpunkt")
	_mode(Anzeige.BEIDES)
	await _frames()
	check(sheet._vis.visible and _words(sheet).size() > 5, "Bogen: Beides zeigt Bild und Wort")
	_mode(Anzeige.BILD)
	sheet.visible = false

	# --- Team ---
	var team: TeamDialog = world._team
	team.open()
	await _frames()
	check(_words(team).is_empty(), "Team: keine Woerter im Bildmodus %s" % [_words(team)])
	check(_textures(team) >= 3, "Team: Bilder (%d)" % _textures(team))
	team.visible = false

	# --- Handel: eigenes Angebot, dann beim Mitspieler als eingehendes ---
	var trade: TradeDialog = world._trade
	check(session.request_offer(1, {ResourceConfig.HOLZ: 2}, {ResourceConfig.STEIN: 3}, Trade.MAP_NONE, Trade.MAP_NEAR),
		"Angebot gesendet")
	trade.open()
	await _frames()
	check(_words(trade).is_empty(), "Handel: keine Woerter im Bildmodus %s" % [_words(trade)])
	check(trade._outgoing.get_child_count() == 1 and _textures(trade._outgoing) >= 4, "Handel: offenes Angebot als Bilder")
	_mode(Anzeige.TEXT)
	await _frames()
	check(_words(trade).size() > 10, "Handel: Textmodus zeigt Woerter")
	_mode(Anzeige.BILD)
	trade.visible = false
	check(session.request_end_turn(), "Zug beendet")
	await _frames(4)
	trade.open()
	await _frames()
	check(trade._incoming.get_child_count() == 1 and _textures(trade._incoming) >= 4, "Handel: eingehendes Angebot als Bilder")
	check(_words(trade).is_empty(), "Handel: eingehend keine Woerter %s" % [_words(trade)])
	trade.visible = false

	# --- Dorf ---
	var vid := ""
	for id in session.objects.ids():
		if Villages.is_village(session.objects.kind(id)):
			vid = id
			break
	check(vid != "", "Dorf vorhanden")
	if vid != "":
		var cur := s.current()
		for item in ResourceConfig.ITEMS:
			cur["inv"][item] = 4
		var kind := session.objects.kind(vid)
		var vd: VillageDialog = world._village_dialog
		Diplomacy.set_relation(s, s.current_player, vid, Diplomacy.ALLIED)
		vd.open(vid)
		await _frames()
		check(_words(vd).is_empty(), "Dorf: keine Woerter im Bildmodus %s" % [_words(vd)])
		check(_textures(vd) > 15, "Dorf: Bilder (%d)" % _textures(vd))
		check(not vd._title.visible and not vd._relation.visible, "Dorf: Titel und Beziehungstext versteckt")
		check(vd._gifts.get_child_count() > 0 and _textures(vd._gifts) > 0, "Dorf: Geschenke als Bildknoepfe")
		check(vd._give.visible == (not Villages.current_quest(s, kind, s.current_player).is_empty()), "Dorf: Abgeben-Knopf passend")
		session.move_rejected.emit("Zu weit weg")
		await _frames()
		check(_words(vd).is_empty() and vd._status.text == "Zu weit weg", "Dorf: Meldung nur als Symbol")
		_mode(Anzeige.TEXT)
		await _frames()
		check(vd._title.visible and vd._relation.visible and _words(vd).size() > 10, "Dorf: Textmodus wie bisher")
		_mode(Anzeige.BEIDES)
		await _frames()
		check(_words(vd).size() > 10 and _textures(vd) > 15, "Dorf: Beides zeigt Bild und Text")
		_mode(Anzeige.BILD)
		vd.close()

	# --- Passt bei kleinen Bildschirmen (Bild und Beides) ---
	var dlgs := {"Lager": store, "Bogen": sheet, "Team": team, "Handel": trade}
	if vid != "":
		dlgs["Dorf"] = world._village_dialog
	for m in [Anzeige.BILD, Anzeige.BEIDES]:
		_mode(m)
		for name in dlgs:
			var d: Control = dlgs[name]
			for sz in SIZES:
				await _set_screen(sz)
				if d is VillageDialog:
					d.open(vid)
				else:
					d.open()
				await _frames(3)
				_fits(d, "%s (Modus %d) bei %dx%d" % [name, m, sz.x, sz.y])
			d.visible = false
	_mode(Anzeige.BILD)
	_finish()


func _finish() -> void:
	print("%d Checks, %d Fehler" % [_checks, _failures])
	print("Bild-Dialoge-Test: ", "OK" if _failures == 0 else "FEHLER")
	get_tree().quit(1 if _failures > 0 else 0)
