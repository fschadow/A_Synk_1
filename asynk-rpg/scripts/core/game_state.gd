class_name GameState
extends RefCounted
## Der komplette Spielstand als reine Daten. Alles hier laesst sich mit
## to_dict()/from_dict() in JSON umwandeln, damit der Stand spaeter in einer
## (Google-Drive-)Datei zwischen den Spielern hin und her gehen kann.

## 4: Spielmodus (settings.mode), Ziel ueber mehrere Runden (goal). Aeltere Staende
## bekommen beim Laden Startwerte.
const FORMAT_VERSION := 4

var map_id: String = ""
## Spiel-Einstellungen, die die Regeln beeinflussen (gleich auf allen Geraeten):
## {"season_length": Runden (0 = ohne Jahreszeiten),
##  "map": {"preset", "size", "seed"},  (siehe MapGen)
##  "mode": id, "features": {...}, "win": {...}}  (siehe GameModes)
var settings: Dictionary = {}
## Laufende Runde, beginnt bei 1. Eine Runde ist vorbei, wenn alle einmal dran waren.
var round_number: int = 1
## Index in players, wer den Zug hat (bei Teams: der Spieler, mit dem der
## Team-Zug begonnen hat; alle Teammitglieder ziehen dann gleichzeitig).
var turn_player: int = 0
## Wer gerade handelt (nicht gespeichert): -1 = turn_player. Wird von
## GameRules.validate/apply und pro Geraet von GameSession gesetzt, damit
## Teammitglieder ihren Teil des Team-Zugs machen koennen.
var actor: int = -1
## Handelnder Spieler (siehe actor). Setzen legt den Zughalter fest.
var current_player: int:
	get:
		return actor if actor >= 0 and actor < players.size() else turn_player
	set(value):
		turn_player = value
		actor = -1
## Jeder Spieler: {"id": String, "name": String, "pos": Vector2i, "steps_left": int,
##                 "inv": {item: int}, "quests": [id], "char": Charakter (Attributes),
##                 "companion": {"species", "village"} oder {},
##                 "camp": Vector2i (Lager, am Startfeld), "store": {item: int} (Lagerbestand),
##                 "goal": Vector2i oder null (Ziel ueber mehrere Runden, siehe GameRules.plan_route)}
var players: Array[Dictionary] = []
## Offene Team-Einladungen: [[von, an], ...]
var team_invites: Array = []
## Alle bisher ausgefuehrten Zuege, in Reihenfolge (siehe GameRules fuer das Format).
var history: Array[Dictionary] = []
## Nur Objekte, die schon angefasst wurden (alle anderen haben vollen Vorrat):
## id (siehe WorldObjects) -> {"amount": int, "since": int, "gone": bool}
## amount = Vorrat in Runde since; danach waechst er ggf. nach (resource_amount()).
var resources: Dictionary = {}
## Tier-Staemme auf der Karte: Dorf-ID -> Art (fuer Rundenberechnungen ohne Karte).
var villages: Dictionary = {}
## Beziehungen pro Spieler: Spieler-ID -> {Dorf-ID: -100..100} (siehe Diplomacy)
var relations: Dictionary = {}
## Buendnisse: Spieler-ID -> {Dorf-ID: Runde, seit der der Stamm produziert}
var alliances: Dictionary = {}
## Gelieferte Beduerfnisse: Spieler-ID -> {Dorf-ID: {"key": "y0_s2", "items": {}}}
var needs_done: Dictionary = {}
## Erkundete Felder (Nebel des Krieges): Spieler-ID -> {"x,y": 1}
var explored: Dictionary = {}
## Was jeder Spieler zuletzt von angefassten Rohstoffen gesehen hat
## (Spieler-ID -> {Objekt-ID: {"rec": Eintrag aus resources, "round": Runde}}).
## Fehlt ein Objekt, war es beim letzten Hinsehen noch unberuehrt (voll).
var memory: Dictionary = {}
## Untersuchte besondere Orte: Orts-ID -> Spieler-ID (wer zuerst kam, siehe Sites)
var sites: Dictionary = {}
## Dorf-Bauprojekte: Dorf-ID -> {"project": id, "contrib": {Spieler-ID: {item: n}}} (siehe Projects)
var projekte: Dictionary = {}
## Fertige Bruecken (Projekt "bruecke"): Dorffelder; Fluss in 2 Feldern Umkreis kostet 1 Schritt
var bruecken: Array[Vector2i] = []
## Fertige Projekte je Dorf (Kosten-Stufe, siehe Projects.cost_for): Dorf-ID -> Anzahl
var projekt_stufe: Dictionary = {}
## Gegner (nur mit Feature combat): id -> {"cell", "kind", "hp", "max_hp"} (siehe Combat)
var gegner: Dictionary = {}
## Koop-Winter: eingelagerte Vorraete je Dorf: Dorf-ID -> {item: n} (siehe DorfVorrat; fehlt = leer)
var dorf_vorrat: Dictionary = {}
## Karte fuer die Sicht mit Hoehen (nicht gespeichert, setzt GameSession).
## Ohne Karte ist alles flach.
var map: HexMap = null
## Offene Handelsangebote zwischen Spielern (siehe Trade)
var offers: Array = []
var offer_seq: int = 0


## steps_per_turn wird nicht mehr benutzt (Bewegung kommt aus den Attributen),
## bleibt aber fuer bestehende Aufrufe in der Signatur.
static func new_game(names: Array, start_cells: Array, _steps_per_turn: int = 0, p_map_id: String = "",
		p_settings: Dictionary = {}, chars: Array = [], p_map: HexMap = null) -> GameState:
	assert(names.size() == start_cells.size())
	var s := GameState.new()
	s.map = p_map
	s.map_id = p_map_id
	s.settings = GameModes.migrate(p_settings.duplicate(true))
	for i in names.size():
		s.players.append(make_player(i, str(names[i]), start_cells[i], chars[i] if i < chars.size() else {}))
	s.refill(0)
	for i in s.players.size():
		s.reveal(i, s.players[i]["pos"])
	return s


## Neuer Spieler-Datensatz (Spielstart und Einstieg ins laufende Spiel).
static func make_player(index: int, player_name: String, pos: Vector2i, character = {}) -> Dictionary:
	var c := Attributes.normalize_char(character)
	return {
		"id": "p%d" % (index + 1),
		"name": player_name,
		"pos": pos,
		"steps_left": 0,
		"actions_left": 0,
		"inv": ResourceConfig.empty_inventory(),
		"quests": [],
		"char": c,
		"lp": Combat.max_lp(c),
		"companion": {},
		"companion2": {},
		"xp": {},
		"paths": [],
		"bau": [],
		"werkzeug": {},
		"fahrzeug": [],
		"ausruestung": {},
		"camp": pos,
		"store": ResourceConfig.empty_inventory(),
		"goal": null,
		"team": "",
		"done": false,
	}


## Felder, die der Spieler von center aus sieht, aufdecken (Sichtweite
## PER + INT, Hoehen siehe Sight) und sich den Stand der Rohstoffe dort merken.
func reveal(i: int, center: Vector2i) -> void:
	var pid: String = players[i]["id"]
	if not explored.has(pid):
		explored[pid] = {}
	var seen: Dictionary = explored[pid]
	var vis := Sight.visible_set(map, center, sight_range(i))
	for c in vis:
		seen["%d,%d" % [c.x, c.y]] = 1
	if not memory.has(pid):
		memory[pid] = {}
	for id in resources:
		if vis.has(WorldObjects.id_cell(id)):
			memory[pid][id] = {"rec": resources[id].duplicate(), "round": round_number}


## Ganze Gegend aufdecken (Karte, Aussicht), ohne Sichtlinie.
func reveal_area(i: int, center: Vector2i, radius: int) -> void:
	var pid: String = players[i]["id"]
	if not explored.has(pid):
		explored[pid] = {}
	for c in HexCoord.area(center, radius):
		explored[pid]["%d,%d" % [c.x, c.y]] = 1


## Felder, die der Spieler gerade sieht (fuer Anzeige und Rohstoff-Stand).
func visible_now(i: int) -> Dictionary:
	var vis := Sight.visible_set(map, players[i]["pos"], sight_range(i))
	for j in group(i):
		if j != i:
			vis.merge(Sight.visible_set(map, players[j]["pos"], sight_range(j)))
	return vis


## Teams teilen die Sicht: erkundet, wenn ein Teammitglied es erkundet hat.
func is_explored(i: int, cell: Vector2i) -> bool:
	var key := "%d,%d" % [cell.x, cell.y]
	for j in group(i):
		if explored.get(players[j]["id"], {}).has(key):
			return true
	return false


## Schritte pro Zug (END + DEX).
## Aktionen pro Zug (Sammeln, Faellen, Abgeben, Untersuchen): PER + DEX.
func action_points(i: int) -> int:
	return maxi(1, Attributes.effect(players[i]["char"], "actions"))


## Zu Beginn eines Zugs: Schritte, Aktionen und Lebenspunkte auffuellen.
func refill(i: int) -> void:
	players[i]["steps_left"] = move_points(i)
	players[i]["actions_left"] = action_points(i)
	players[i]["lp"] = Combat.max_lp(players[i]["char"])


func move_points(i: int) -> int:
	var bonus := 1 if Specs.level(self, i, Specs.WANDERER) >= 2 else 0
	return Attributes.move_points(players[i]["char"]) + bonus


## Tragegrenze je Rohstoff (STR + END, Baer-Begleiter +5).
func carry_limit(i: int) -> int:
	var p := players[i]
	return Attributes.effect(p["char"], "carry") + int(Specs.ability(p)["carry"]) + _warden_bonus(i) \
		+ Buildings.carry_bonus(p.get("bau", [])) + Vehicles.carry_bonus(p.get("fahrzeug", []))


## Sichtweite in Feldern (PER + INT, Raben-/Fuchs-/Eulen-Begleiter mehr).
func sight_range(i: int) -> int:
	var p := players[i]
	var base := maxi(1, 2 * (Attributes.effect(p["char"], "sight") + int(Specs.ability(p)["sight"]) + _warden_bonus(i)))
	base += Buildings.sight_bonus(p)  # Sternwarte
	# Wissender Stufe 2: auf Huegeln und Bergen +1
	if map != null and Specs.level(self, i, Specs.SAGE) >= 2 and Sight.height(map, p["pos"]) >= 2:
		base += 1
	return maxi(1, base + Weather.sight_mod(weather()))


## Wildnishueter Stufe 1: Begleiter geben +1 Sicht und +1 Tragen.
func _warden_bonus(i: int) -> int:
	if Specs.companions(players[i]).is_empty():
		return 0
	return 1 if Specs.level(self, i, Specs.WARDEN) >= 1 else 0


func current() -> Dictionary:
	return players[current_player]


# ---------------------------------------------------------------- Teams

## Team eines Spielers ("" = keins).
func team_of(i: int) -> String:
	return str(players[i].get("team", ""))


func same_team(a: int, b: int) -> bool:
	return a == b or (team_of(a) != "" and team_of(a) == team_of(b))


## Spieler, die zusammen ziehen: das ganze Team bzw. nur der Spieler selbst.
func group(i: int) -> Array[int]:
	var out: Array[int] = []
	if team_of(i) == "":
		out.append(i)
		return out
	for j in players.size():
		if same_team(i, j):
			out.append(j)
	return out


## Darf der Spieler gerade handeln? (In der Gruppe am Zug und noch nicht fertig.)
func is_active(i: int) -> bool:
	return i >= 0 and i < players.size() and group(turn_player).has(i) and not players[i].get("done", false)


## Spieler, die gerade handeln duerfen.
func active_players() -> Array[int]:
	var out: Array[int] = []
	for i in group(turn_player):
		if not players[i].get("done", false):
			out.append(i)
	return out


## Freier Team-Name (A, B, C ...), deterministisch.
func free_team_name() -> String:
	for c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
		var used := false
		for p in players:
			if str(p.get("team", "")) == c:
				used = true
		if not used:
			return c
	return "T%d" % players.size()


## Besetzte Felder; Teammitglieder von except_player duerfen aufs selbe Feld.
func occupied_cells(except_player: int = -1) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for i in players.size():
		if i != except_player and not (except_player >= 0 and same_team(except_player, i)):
			cells.append(players[i]["pos"])
	return cells


## Aktueller Vorrat eines Objekts (0, wenn gefaellt/leer). Nachwachsen wird
## hier ausgerechnet, damit niemand jede Runde ueber alle Objekte laufen muss.
func resource_amount(id: String, kind: String) -> int:
	return _amount_of(resources.get(id, {}), kind, round_number)


## Vorrat aus einem resources-Eintrag ({} = unberuehrt) zur Runde at.
static func _amount_of(r: Dictionary, kind: String, at: int) -> int:
	var full: int = ResourceConfig.stock(kind)
	if r.is_empty():
		return full
	if r["gone"]:
		# Waldbaum, der nachwaechst: nach FOREST_REGROW_ROUNDS wieder voll da.
		if r.get("regrow", false) and at - int(r["since"]) >= ResourceConfig.FOREST_REGROW_ROUNDS:
			return full
		return 0
	var amount: int = r["amount"]
	if ResourceConfig.regrows(kind):
		amount += (at - int(r["since"])) / ResourceConfig.REGROW_ROUNDS
	return mini(amount, full)


## Vorrat, wie ihn der Spieler zuletzt gesehen hat.
func remembered_amount(i: int, id: String, kind: String) -> int:
	var m: Dictionary = memory.get(players[i]["id"], {})
	if not m.has(id):
		return ResourceConfig.stock(kind)
	return _amount_of(m[id]["rec"], kind, int(m[id]["round"]))


## Aktuelle Jahreszeit (Terrain.SPRING..WINTER) oder -1 ohne Jahreszeiten.
func season() -> int:
	return Terrain.season_for(round_number, int(settings.get("season_length", 0)))


func year() -> int:
	return Terrain.year_for(round_number, int(settings.get("season_length", 0)))


## Wetter dieser Runde (Weather.*, "" ohne Jahreszeiten).
func weather() -> String:
	return weather_in(round_number)


## Wetter einer beliebigen Runde (z. B. naechste Runde fuer die Sternwarte).
func weather_in(round_value: int) -> String:
	return Weather.for_round(int(settings.get("map", {}).get("seed", 0)), round_value,
		int(settings.get("season_length", 0)))


## Wetter des naechsten Abschnitts (Vorhersage, z. B. durch Eulen-Begleiter).
func forecast() -> String:
	var next := (int((round_number - 1) / Weather.SPELL_ROUNDS) + 1) * Weather.SPELL_ROUNDS + 1
	return Weather.for_round(int(settings.get("map", {}).get("seed", 0)), next, int(settings.get("season_length", 0)))


## Haerte des aktuellen (bzw. naechsten) Winters: 0 mild, 1 normal, 2 hart.
func winter_level() -> int:
	return Terrain.winter_level_for(int(settings.get("map", {}).get("seed", 0)), year())


## War das Objekt beim letzten Hinsehen des Spielers weg (gefaellt/erschoepft)?
func remembered_gone(i: int, id: String) -> bool:
	var e: Dictionary = memory.get(players[i]["id"], {}).get(id, {})
	if e.is_empty() or not e["rec"]["gone"]:
		return false
	var r: Dictionary = e["rec"]
	return not (r.get("regrow", false) and int(e["round"]) - int(r["since"]) >= ResourceConfig.FOREST_REGROW_ROUNDS)


func is_gone(id: String) -> bool:
	if not resources.has(id) or not resources[id]["gone"]:
		return false
	var r: Dictionary = resources[id]
	return not (r.get("regrow", false) and round_number - int(r["since"]) >= ResourceConfig.FOREST_REGROW_ROUNDS)


func duplicate_state() -> GameState:
	var s := GameState.from_dict(to_dict())
	s.map = map
	return s


func to_dict() -> Dictionary:
	var ps := []
	for p in players:
		ps.append({
			"id": p["id"],
			"name": p["name"],
			"pos": [p["pos"].x, p["pos"].y],
			"steps_left": p["steps_left"],
			"actions_left": p.get("actions_left", 0),
			"inv": p["inv"].duplicate(),
			"quests": p.get("quests", []).duplicate(),
			"char": p["char"].duplicate(true),
			"lp": int(p.get("lp", Combat.max_lp(p["char"]))),
			"companion": p.get("companion", {}).duplicate(),
			"companion2": p.get("companion2", {}).duplicate(),
			"xp": p.get("xp", {}).duplicate(),
			"paths": p.get("paths", []).duplicate(),
			"bau": p.get("bau", []).duplicate(),
			"werkzeug": p.get("werkzeug", {}).duplicate(),
			"fahrzeug": p.get("fahrzeug", []).duplicate(),
			"ausruestung": p.get("ausruestung", {}).duplicate(),
			"ruf_bonus": int(p.get("ruf_bonus", 0)),
			"siege": int(p.get("siege", 0)),
			"camp": [p["camp"].x, p["camp"].y],
			"store": p["store"].duplicate(),
			"goal": null if p.get("goal") == null else [p["goal"].x, p["goal"].y],
			"team": str(p.get("team", "")),
			"done": bool(p.get("done", false)),
		})
	return {
		"version": FORMAT_VERSION,
		"map_id": map_id,
		"settings": settings.duplicate(true),
		"round": round_number,
		"current_player": turn_player,
		"team_invites": team_invites.duplicate(true),
		"players": ps,
		"history": history.duplicate(true),
		"resources": resources.duplicate(true),
		"villages": villages.duplicate(),
		"relations": relations.duplicate(true),
		"alliances": alliances.duplicate(true),
		"needs_done": needs_done.duplicate(true),
		"explored": explored.duplicate(true),
		"memory": memory.duplicate(true),
		"sites": sites.duplicate(),
		"offers": offers.duplicate(true),
		"offer_seq": offer_seq,
		"projekte": projekte.duplicate(true),
		"bruecken": bruecken.map(func(c: Vector2i) -> Array: return [c.x, c.y]),
		"projekt_stufe": projekt_stufe.duplicate(),
		"gegner": Combat.gegner_to_dict(gegner),
		"dorf_vorrat": dorf_vorrat.duplicate(true),
	}


static func from_dict(d: Dictionary) -> GameState:
	var s := GameState.new()
	s.map_id = str(d.get("map_id", ""))
	var raw_settings = d.get("settings", {})
	# Aeltere Staende ohne Modus spielen als "Frei" (bisheriges Verhalten).
	s.settings = GameModes.migrate(raw_settings if raw_settings is Dictionary else {})
	s.round_number = int(d.get("round", 1))
	s.current_player = int(d.get("current_player", 0))
	for inv in d.get("team_invites", []):
		if inv is Array and inv.size() == 2:
			s.team_invites.append([int(inv[0]), int(inv[1])])
	for p in d.get("players", []):
		s.players.append({
			"id": str(p["id"]),
			"name": str(p["name"]),
			"pos": Vector2i(int(p["pos"][0]), int(p["pos"][1])),
			"steps_left": int(p["steps_left"]),
			"actions_left": int(p.get("actions_left", -1)),
			"inv": _read_inventory(p.get("inv", {})),
			"quests": Array(p.get("quests", [])).map(func(q): return str(q)),
			"char": Attributes.normalize_char(p.get("char", {})),
			"lp": int(p.get("lp", -1)),
			"companion": p.get("companion", {}) if p.get("companion", {}) is Dictionary else {},
			"companion2": p.get("companion2", {}) if p.get("companion2", {}) is Dictionary else {},
			"xp": _int_dict(p.get("xp", {})),
			"paths": Array(p.get("paths", [])).map(func(x): return str(x)),
			"bau": Array(p.get("bau", [])).map(func(x): return str(x)),
			"werkzeug": _int_dict(p.get("werkzeug", {})),
			"fahrzeug": Array(p.get("fahrzeug", [])).map(func(x): return str(x)),
			"ausruestung": _int_dict(p.get("ausruestung", {})),
			"ruf_bonus": int(p.get("ruf_bonus", 0)),
			"siege": int(p.get("siege", 0)),
			"camp": Vector2i(int(p.get("camp", p["pos"])[0]), int(p.get("camp", p["pos"])[1])),
			"store": _read_inventory(p.get("store", {})),
			"goal": _read_cell(p.get("goal")),
			"team": str(p.get("team", "")),
			"done": bool(p.get("done", false)),
		})
	# Aeltere Staende ohne Aktionen: Spieler am Zug bekommt volle Aktionen.
	for i in s.players.size():
		if s.players[i]["actions_left"] < 0:
			s.players[i]["actions_left"] = s.action_points(i) if i == s.current_player else 0
		# Aeltere Staende ohne Lebenspunkte: volle LP.
		if s.players[i]["lp"] < 0:
			s.players[i]["lp"] = Combat.max_lp(s.players[i]["char"])
	s.gegner = Combat.gegner_from_dict(d.get("gegner", {}))
	var res: Dictionary = d.get("resources", {})
	for id in res:
		var r: Dictionary = res[id]
		s.resources[str(id)] = {
			"amount": int(r.get("amount", 0)),
			"since": int(r.get("since", 1)),
			"gone": bool(r.get("gone", false)),
			"regrow": bool(r.get("regrow", false)),
		}
	s.villages = _dict(d.get("villages", {}))
	s.relations = _int_values(d.get("relations", {}))
	s.alliances = _int_values(d.get("alliances", {}))
	s.needs_done = _dict(d.get("needs_done", {})).duplicate(true)
	s.offer_seq = int(d.get("offer_seq", 0))
	var raw_proj = d.get("projekte", {})
	if raw_proj is Dictionary:
		for vid in raw_proj:
			var e = raw_proj[vid]
			if not (e is Dictionary):
				continue
			var contrib := {}
			var raw_c = e.get("contrib", {})
			if raw_c is Dictionary:
				for pid in raw_c:
					contrib[str(pid)] = _int_dict(raw_c[pid])
			s.projekte[str(vid)] = {"project": str(e.get("project", "")), "contrib": contrib}
	var raw_br = d.get("bruecken", [])
	if raw_br is Array:
		for raw in raw_br:
			var c = _read_cell(raw)
			if c != null and not s.bruecken.has(c):
				s.bruecken.append(c)
	s.projekt_stufe = _int_dict(d.get("projekt_stufe", {}))
	s.dorf_vorrat = _int_values(d.get("dorf_vorrat", {}))
	for o in d.get("offers", []):
		if o is Dictionary:
			var clean := {"id": str(o["id"]), "from": int(o["from"]), "to": int(o["to"]), "round": int(o.get("round", 1)),
				"give": {}, "want": {}, "give_map": str(o.get("give_map", "")), "want_map": str(o.get("want_map", ""))}
			for side in ["give", "want"]:
				for item in o.get(side, {}):
					clean[side][str(item)] = int(o[side][item])
			s.offers.append(clean)
	for pid in _dict(d.get("explored", {})):
		var seen := {}
		for key in d["explored"][pid]:
			seen[str(key)] = 1
		s.explored[str(pid)] = seen
	var raw_sites = d.get("sites", {})
	if raw_sites is Dictionary:
		for id in raw_sites:
			s.sites[str(id)] = str(raw_sites[id])
	var mem = d.get("memory", {})
	if mem is Dictionary:
		for pid in mem:
			var per := {}
			for id in mem[pid]:
				var e: Dictionary = mem[pid][id]
				var r: Dictionary = e.get("rec", {})
				per[str(id)] = {"round": int(e.get("round", 1)), "rec": {"amount": int(r.get("amount", 0)),
					"since": int(r.get("since", 1)), "gone": bool(r.get("gone", false)), "regrow": bool(r.get("regrow", false))}}
			s.memory[str(pid)] = per
	for entry in s.needs_done.values():
		for v in entry.values():
			var items := {}
			for item in v.get("items", {}):
				items[item] = int(v["items"][item])
			v["items"] = items
	for m in d.get("history", []):
		s.history.append(GameRules.normalize_move(m))
	# Aeltere Staende ohne Nebel-Daten: Umgebung der Figur aufdecken.
	for i in s.players.size():
		if not s.explored.has(s.players[i]["id"]):
			s.reveal(i, s.players[i]["pos"])
	return s


static func _dict(raw) -> Dictionary:
	return raw if raw is Dictionary else {}


## {a: {b: Zahl}} mit ganzen Zahlen (JSON liefert Kommazahlen).
static func _int_values(raw) -> Dictionary:
	var out := {}
	for a in _dict(raw):
		var inner := {}
		for b in raw[a]:
			inner[str(b)] = int(raw[a][b])
		out[str(a)] = inner
	return out


static func _read_cell(raw) -> Variant:
	if raw is Array and raw.size() >= 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	return null


static func _read_inventory(raw: Dictionary) -> Dictionary:
	var inv := ResourceConfig.empty_inventory()
	for item in inv:
		inv[item] = int(raw.get(item, 0))
	return inv


## pretty = eingerueckt (Speicherdateien); fuers Netz kompakt.
func to_json(pretty: bool = true) -> String:
	return JSON.stringify(to_dict(), "\t" if pretty else "")


static func from_json(text: String) -> GameState:
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return null
	return from_dict(parsed)


## {a: Zahl} mit ganzen Zahlen.
static func _int_dict(raw) -> Dictionary:
	var out := {}
	for a in _dict(raw):
		out[str(a)] = int(raw[a])
	return out
