extends Node
## Zusatz-Tests der Oberflaeche: Toast-Warteschlange, Gegner/Reichweite/Schwebetext
## im Nebel, Endbildschirm-Platzierung, Brueckensymbol und Brueckenzeile. Laedt die
## echte Spielszene (Hotseat, 2 Spieler). Ausfuehren mit:
##   godot --headless --path asynk-rpg res://tests/test_ui_extra.tscn

var _failures := 0


func check(cond: bool, what: String) -> void:
	if not cond:
		_failures += 1
		printerr("FEHLER: ", what)


func _ready() -> void:
	Anzeige.mode = Anzeige.TEXT  # Tests pruefen die Texte; Bildmodus hat test_anzeige
	_run.call_deferred()


func _frames(n := 2) -> void:
	for i in n:
		await get_tree().process_frame


func _fog(s: GameState, who: int, cell: Vector2i) -> void:
	s.explored[s.players[who]["id"]].erase("%d,%d" % [cell.x, cell.y])
	for j in s.group(who):
		s.explored[s.players[j]["id"]].erase("%d,%d" % [cell.x, cell.y])


func _entry(entries: Array, id: String) -> Dictionary:
	for e in entries:
		if e["id"] == id:
			return e
	return {}


func _run() -> void:
	# --- Toast: Warteschlange ---
	var toast := Toast.new()
	add_child(toast)
	await _frames()
	for t in ["A", "B", "C", "D", "E"]:
		toast.push(t)
	check(toast.visible_texts().size() == Toast.MAX_VISIBLE, "Toast: hoechstens %d sichtbar (%d)" % [Toast.MAX_VISIBLE, toast.visible_texts().size()])
	check(toast.visible_texts() == ["A", "B", "C"], "Toast: Reihenfolge A, B, C (%s)" % [toast.visible_texts()])
	var queued := toast._queue.size()
	toast.push("A")  # sichtbar
	toast.push("D")  # wartet schon
	check(toast.visible_texts().size() == 3 and toast._queue.size() == queued, "Toast: Duplikate ignoriert")
	toast.push("")
	check(toast._queue.size() == queued, "Toast: leere Meldung ignoriert")
	toast.queue_free()

	# --- Spielszene ---
	var world: Node = load("res://scenes/node_2d.tscn").instantiate()
	var session: GameSession = world.get_node("GameSession")
	session.autosave = false
	add_child(world)
	await _frames()
	var s := session.state
	check(s != null and s.players.size() == 2, "Spiel gestartet")
	if s == null:
		return _finish()
	var hud = world.get_node("CanvasLayer/TurnHud")
	hud._overlay.visible = false
	var me := s.current_player
	var pos: Vector2i = s.players[me]["pos"]
	var pid: String = s.players[me]["id"]

	# --- EnemyView: Gegner im Nebel unsichtbar, auf erkundetem Feld sichtbar ---
	var ev: EnemyView = world.enemy_view
	var far := Vector2i.ZERO
	var far_d := -1
	for c in session.map.cells():
		if session.map.is_walkable(c) and not s.is_explored(me, c) and HexCoord.distance(pos, c) > far_d:
			far = c
			far_d = HexCoord.distance(pos, c)
	check(far_d > 6, "Test-Feld im Nebel gefunden (Abstand %d)" % far_d)
	var near := pos
	for n in session.map.neighbors(pos):
		if session.map.is_walkable(n):
			near = n
			break
	s.gegner = {
		"t_fern": {"kind": Combat.WOLF, "cell": far, "hp": 5, "max_hp": 5},
		"t_nah": {"kind": Combat.GEIST, "cell": near, "hp": 5, "max_hp": 5},
	}
	check(s.is_explored(me, near), "Nachbarfeld ist erkundet")
	var shown := ev.shown_ids()
	check(not shown.has("t_fern"), "EnemyView: Gegner im Nebel nicht gezeigt")
	check(shown.has("t_nah"), "EnemyView: Gegner auf erkundetem Feld gezeigt")
	s.explored[pid]["%d,%d" % [far.x, far.y]] = 1
	check(ev.shown_ids().has("t_fern"), "EnemyView: Gegner zeigt sich, sobald das Feld erkundet ist")
	_fog(s, me, far)

	# --- ReachView: keine Nebelfelder ---
	var rv: ReachView = world.reach_view
	rv._update()
	check(not rv.cells.is_empty(), "ReachView: erreichbare Felder gefaerbt (%d)" % rv.cells.size())
	var foggy := 0
	for c in rv.cells:
		if not s.is_explored(me, c):
			foggy += 1
	check(foggy == 0, "ReachView: %d Nebelfelder gefaerbt" % foggy)
	if not rv.cells.is_empty():
		var victim: Vector2i = rv.cells[0]
		_fog(s, me, victim)
		rv._update()
		check(not rv.cells.has(victim), "ReachView: Feld im Nebel wird nicht gefaerbt")
		s.explored[pid]["%d,%d" % [victim.x, victim.y]] = 1

	# --- HoverTip: nicht im Nebel ---
	var tree_cell := Vector2i(2147483647, 0)
	for id in session.objects._kinds:
		if ResourceConfig.TREE_KINDS.has(session.objects.kind(id)):
			var c := WorldObjects.id_cell(id)
			if session.map.is_walkable(c):
				tree_cell = c
				break
	check(tree_cell.x != 2147483647, "Baum fuer Schwebetext gefunden")
	if tree_cell.x != 2147483647:
		s.explored[pid]["%d,%d" % [tree_cell.x, tree_cell.y]] = 1
		check(world.tip_text(tree_cell) != "", "HoverTip: Text auf erkundetem Baumfeld")
		_fog(s, me, tree_cell)
		check(world.tip_text(tree_cell) == "", "HoverTip: im Nebel kein Text")
		world.hover_tip.show_for(tree_cell, world.tip_text(tree_cell), Vector2(100, 100))
		check(not world.hover_tip.visible, "HoverTip: im Nebel nicht sichtbar")
	check(world.tip_text(near) == "" or not world.fog.is_fogged(s, near), "HoverTip: Nachbarfeld nicht im Nebel")

	# --- Brueckensymbol und Brueckenzeile ---
	var bv: BridgeView = world.bridge_view
	var river := Vector2i(2147483647, 0)
	for c in session.map.cells():
		if session.map.kind_at(c) == Terrain.RIVER:
			river = c
			break
	check(river.x != 2147483647, "Flussfeld gefunden")
	if river.x != 2147483647:
		var br := river
		for n in session.map.neighbors(river):
			br = n
			break
		s.bruecken.clear()
		s.bruecken.append(br)
		bv._update()
		check(not bv.cells.has(br) or s.is_explored(me, br), "BridgeView: Symbol nicht im Nebel")
		s.explored[pid]["%d,%d" % [br.x, br.y]] = 1
		s.explored[pid]["%d,%d" % [river.x, river.y]] = 1
		bv._update()
		check(bv.cells.has(br), "BridgeView: Symbol auf erkundetem Brueckenfeld")
		var note: String = world.tile_info.bridge_note(river, me)
		check(note.begins_with("Fluss: nur 1 Schritt dank Brücke bei "), "Feldinfo: Flusszeile (%s)" % note)
		world.tile_info.show_at(river, Vector2(300, 300))
		check(world.tile_info.text().contains("dank Brücke"), "Feldinfo-Panel zeigt die Flusszeile")
		world.tile_info.hide_info()
		_fog(s, me, river)
		check(world.tile_info.bridge_note(river, me) == "", "Feldinfo: im Nebel keine Flusszeile")
		s.bruecken.clear()
		check(world.tile_info.bridge_note(river, me) == "", "Feldinfo: ohne Brücke keine Flusszeile")

	# --- Lager-Menue: Ausruestung ---
	var p0: Dictionary = s.players[me]
	var keep_pos = p0["pos"]
	var keep_inv: Dictionary = p0["inv"].duplicate()
	var keep_bau = p0.get("bau", []).duplicate()
	var keep_feat = s.settings.get("features", {}).duplicate()
	var keep_win = s.settings.get("win", {}).duplicate()
	s.settings["features"] = {"combat": true, "building": true}
	p0["pos"] = p0["camp"]
	p0["actions_left"] = 3
	p0["bau"] = []
	for item in ["holz", "stein", "fasern"]:
		p0["inv"][item] = 6
	var camp_menu := GameRules.actions_at(s, session.map, session.objects, me, p0["camp"])
	var speer := _entry(camp_menu, "craft_speer")
	var fell := _entry(camp_menu, "craft_fellruestung")
	check(not fell.is_empty() and fell["action"] == "craft" and fell["item"] == "gear" and fell["target"] == "fellruestung",
		"Lager-Menue: Eintrag Fellruestung (action craft, item gear)")
	check(not fell.is_empty() and fell["enabled"] and fell["text"].begins_with("Ausrüstung: Fellrüstung ("),
		"Lager-Menue: Fellruestung herstellbar, Text mit Kosten (%s)" % fell.get("text", ""))
	check(not speer.is_empty() and not speer["enabled"] and speer["reason"].contains("Werkstatt"),
		"Lager-Menue: Speer ohne Werkstatt gesperrt mit Grund (%s)" % speer.get("reason", ""))
	p0["bau"] = [Buildings.WERKSTATT]
	camp_menu = GameRules.actions_at(s, session.map, session.objects, me, p0["camp"])
	speer = _entry(camp_menu, "craft_speer")
	check(not speer.is_empty() and speer["enabled"] and speer["item"] == "gear",
		"Lager-Menue: Speer mit Werkstatt herstellbar")
	world._on_menu_chosen(speer, p0["camp"])
	check(Equipment.has(p0, Equipment.SPEER), "Menue: Speer ueber _on_menu_chosen hergestellt")
	check(CharacterSheet.gear_text(p0).contains("Speer (10 Nutzungen)"), "Charakterblatt: Speer mit Nutzungen (%s)" % CharacterSheet.gear_text(p0))
	camp_menu = GameRules.actions_at(s, session.map, session.objects, me, p0["camp"])
	check(not _entry(camp_menu, "craft_speer")["enabled"], "Lager-Menue: Speer nach Herstellen gesperrt")

	# --- Dorf-Menue: Wintervorrat (Koop) ---
	var vid := ""
	for v in s.villages:
		vid = str(v)
		break
	check(vid != "", "Dorf fuer Vorrat-Test gefunden")
	if vid != "":
		var vcell := WorldObjects.id_cell(vid)
		var wc := GameRules.work_cells(s, session.map, vid)
		if not wc.is_empty():
			p0["pos"] = wc[0]
		s.settings["win"] = {"type": "coop", "target": 6, "vorrat": 1}
		s.dorf_vorrat = {}
		var rest := DorfVorrat.missing(s, vid)
		var vitem: String = str(rest.keys()[0])
		p0["inv"][vitem] = 2
		var vmenu := GameRules.actions_at(s, session.map, session.objects, me, vcell)
		var ve := _entry(vmenu, "vorrat")
		check(not ve.is_empty() and ve["action"] == "vorrat" and ve["target"] == vid and ve["item"] == vitem,
			"Dorf-Menue (Koop): Eintrag Vorrat (%s)" % ve)
		check(not ve.is_empty() and ve["enabled"] and int(ve["amount"]) >= 1, "Dorf-Menue (Koop): Vorrat abgebbar")
		if not ve.is_empty() and ve["enabled"]:
			var before := int(DorfVorrat.stored(s, vid).get(vitem, 0))
			world._on_menu_chosen(ve, vcell)
			check(int(DorfVorrat.stored(s, vid).get(vitem, 0)) == before + int(ve["amount"]), "Menue: Vorrat ueber _on_menu_chosen eingelagert")
		s.settings["win"] = {"type": "ruf", "target": 5, "rounds": 0}
		check(_entry(GameRules.actions_at(s, session.map, session.objects, me, vcell), "vorrat").is_empty(),
			"Dorf-Menue: ohne Koop kein Vorrat-Eintrag")

	# --- HUD: Wetter-Vorhersage nur mit Sternwarte, Winterbedarf nur im Koop ---
	p0["bau"] = []
	hud._refresh_extras(s)
	check(not hud._forecast_label.visible, "HUD: ohne Sternwarte keine Vorhersage")
	var keep_len = s.settings.get("season_length", 0)
	s.settings["season_length"] = 10
	p0["bau"] = [Buildings.STERNWARTE]
	hud._refresh_extras(s)
	var fc := Buildings.forecast_weather(s, ResourcePips.viewer(s))
	check(hud._forecast_label.visible and hud._forecast_label.text == "Morgen: %s" % Weather.NAMES.get(fc, "?"),
		"HUD: mit Sternwarte 'Morgen: ...' (%s)" % hud._forecast_label.text)
	p0["bau"] = []
	hud._refresh_extras(s)
	check(not hud._forecast_label.visible, "HUD: Vorhersage weg ohne Sternwarte")
	s.settings["season_length"] = keep_len
	check(not hud._vorrat_label.visible, "HUD: ohne Koop keine Winterbedarf-Zeile")
	s.settings["win"] = {"type": "coop", "target": 6, "vorrat": 1}
	hud._refresh_extras(s)
	var need := DorfVorrat.required(s)
	check(hud._vorrat_label.visible and hud._vorrat_label.text == "Winterbedarf: %d von %d Dörfern gedeckt" % [DorfVorrat.covered_count(s), need],
		"HUD: Koop zeigt Winterbedarf (%s)" % hud._vorrat_label.text)
	s.settings["win"] = {"type": "coop", "target": 6}
	hud._refresh_extras(s)
	check(not hud._vorrat_label.visible, "HUD: Koop ohne Vorrats-Ziel keine Zeile")

	# Zustand zurueck
	p0["pos"] = keep_pos
	p0["inv"] = keep_inv
	p0["bau"] = keep_bau
	p0.erase("ausruestung")
	s.dorf_vorrat = {}
	s.settings["features"] = keep_feat
	s.settings["win"] = keep_win

	# --- Endbildschirm: Platzierung ---
	s.gegner = {}
	s.settings["win"] = {"type": "gegner", "rounds": 0}
	s.players[0]["siege"] = 2
	s.players[1]["siege"] = 1
	var res := GameRules.check_winner(s)
	check(res["over"] and res.has("platz"), "Abenteuer: Spiel vorbei mit Platzierung")
	hud._on_game_over(res)
	var txt: String = hud._end_rank.text
	check(hud._end_overlay.visible and txt.contains("1."), "Endbildschirm: Liste enthaelt '1.' (%s)" % txt.replace("\n", " | "))
	check(txt.contains("2 Siege") and txt.contains("1 Sieg") and txt.contains("2. "), "Endbildschirm: Siege und Platz 2 (%s)" % txt.replace("\n", " | "))
	check(txt.find(s.players[0]["name"]) < txt.find(s.players[1]["name"]), "Endbildschirm: nach Platz sortiert")
	s.players[1]["siege"] = 2
	res = GameRules.check_winner(s)
	var tie: String = TurnHud.end_ranking(s, res)
	check(tie.count("1.") == 2 and not tie.contains("2. "), "Endbildschirm: gleiche Siege = gleicher Platz (%s)" % tie.replace("\n", " | "))
	s.settings["win"] = {"type": "ruf", "target": 5, "rounds": 1}
	s.players[0]["ruf_bonus"] = 3
	var ruf: String = TurnHud.end_ranking(s, {"over": true, "team": false, "lost": false})
	check(ruf.begins_with("1. ") and ruf.contains("3 Ruf"), "Endbildschirm: Ruf-Rangliste (%s)" % ruf.replace("\n", " | "))
	s.settings["win"] = {"type": "coop", "target": 6}
	check(TurnHud.end_ranking(s, {"over": true, "team": true, "lost": false}) == "", "Endbildschirm: Koop ohne Rangliste")
	hud._end_overlay.visible = false

	world.queue_free()
	await _frames()
	_finish()


## Alle Abspieler stoppen und Klang-Cache leeren, sonst meldet Godot beim Beenden
## "resources still in use" (laufende AudioStreamPlayback halten die WAVs fest).
## Der Audio-Thread braucht einen Moment, bis er das Stoppen verarbeitet hat.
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
	Sfx._streams.clear()


func _finish() -> void:
	await _release_sounds()
	if _failures == 0:
		print("UI-Extra-Test: OK")
	else:
		print("UI-Extra-Test: FAIL (%d Fehler)" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)
