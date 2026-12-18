class_name Specs
extends RefCounted
## Fortschritt: Erfahrung je Attribut-Paar und Spezialisierungs-Pfade.
## Daten in res://data/specializations.json, hier nur Logik (ohne Szene).
##
## Im Spieler-Datensatz:
##   "xp": {Paar: Punkte}  (z. B. "end+dex": 17)
##   "paths": [Pfad-ID]    (gewaehlte Pfade, hoechstens max_active)
##   "companion2": {}      (zweiter Begleiter, Wildnishueter Stufe 3)
## Die Stufe eines Pfads wird aus dem Paar-Wert berechnet, nicht gespeichert.

const WANDERER := "wanderer"
const WARDEN := "warden"
const DIPLOMAT := "diplomat"
const SAGE := "sage"


static func data() -> Dictionary:
	return GameData.load_json("specializations")


static func max_active() -> int:
	return int(data().get("max_active", 2))


static func path_ids() -> Array:
	return data().get("order", [])


static func path(id: String) -> Dictionary:
	return data().get("paths", {}).get(id, {})


## Erfahrung fuer +1 Attribut auf diesem Paar (0 = Paar sammelt keine Erfahrung).
static func xp_cost(pair: String) -> int:
	return int(data().get("xp_cost", {}).get(pair, 0))


static func xp_pairs() -> Array:
	return data().get("xp_cost", {}).keys()


## Summe der beiden Attribute eines Paars (mit Herkunftsbonus).
static func pair_value(c: Dictionary, pair: String) -> int:
	var parts := pair.split("+")
	return Attributes.value(c, parts[0]) + Attributes.value(c, parts[1])


## Erfahrung gutschreiben (Bibliothek: +50 %, aufgerundet).
static func add_xp(p: Dictionary, pair: String, amount: int) -> void:
	if amount <= 0 or xp_cost(pair) <= 0:
		return
	amount = Buildings.xp_amount(p, amount)
	if not p.has("xp"):
		p["xp"] = {}
	p["xp"][pair] = int(p["xp"].get(pair, 0)) + amount


static func xp(p: Dictionary, pair: String) -> int:
	return int(p.get("xp", {}).get(pair, 0))


## Wie weit ist der Spieler bei der Tat eines Pfads?
static func deed_count(state: GameState, i: int, deed: String) -> int:
	var pid: String = state.players[i]["id"]
	match deed:
		"explored":
			return state.explored.get(pid, {}).size()
		"friends":
			var n := 0
			for v in state.relations.get(pid, {}).values():
				if int(v) >= Diplomacy.FRIENDLY:
					n += 1
			return n
		"alliances":
			return state.alliances.get(pid, {}).size()
		"sites":
			return state.sites.values().count(pid)
	return 0


## "" = Pfad kann gewaehlt werden, sonst der Grund.
static func unlock_reason(state: GameState, i: int, id: String) -> String:
	var d := path(id)
	if d.is_empty():
		return "Unbekannter Pfad"
	var p := state.players[i]
	if p.get("paths", []).has(id):
		return "Schon gewählt"
	if p.get("paths", []).size() >= max_active():
		return "Höchstens %d Pfade" % max_active()
	var need := int(d["unlock"])
	if pair_value(p["char"], d["pair"]) < need:
		return "%s braucht %s ≥ %d" % [d["name"], str(d["pair"]).to_upper(), need]
	if deed_count(state, i, d["deed"]) < int(d["count"]):
		return "Noch nicht: %s (%d/%d)" % [d["deed_text"], deed_count(state, i, d["deed"]), int(d["count"])]
	return ""


## Stufe 0..3 eines gewaehlten Pfads (0 = nicht gewaehlt).
static func level(state: GameState, i: int, id: String) -> int:
	if i < 0 or i >= state.players.size():
		return 0
	var p := state.players[i]
	if not p.get("paths", []).has(id):
		return 0
	var d := path(id)
	var v := pair_value(p["char"], d["pair"])
	var unlock := int(d["unlock"])
	return clampi(1 + (v - unlock) / 2, 1, 3)


## Pfade, die der Spieler jetzt waehlen koennte.
static func available(state: GameState, i: int) -> Array:
	return path_ids().filter(func(id): return unlock_reason(state, i, id) == "")


## Paare, auf denen ein Attributpunkt bereitliegt.
static func ready_pairs(p: Dictionary) -> Array:
	var out := []
	for pair in xp_pairs():
		var parts := str(pair).split("+")
		var c: Dictionary = p["char"]
		var room := false
		for a in parts:
			if int(c["attrs"].get(a, 0)) < int(Attributes.data().get("max", 10)):
				room = true
		if room and xp(p, pair) >= xp_cost(pair):
			out.append(pair)
	return out


## Alle Begleiter eines Spielers (0 bis 2).
static func companions(p: Dictionary) -> Array:
	var out := []
	for key in ["companion", "companion2"]:
		var comp = p.get(key, {})
		if comp is Dictionary and not comp.is_empty():
			out.append(comp)
	return out


## Faehigkeiten aller Begleiter zusammen (Zahlen addiert, Ertrag zusammengelegt).
static func ability(p: Dictionary) -> Dictionary:
	var out := {"sight": 0, "carry": 0, "river_cost": 0, "forecast": false, "yield": {}}
	for comp in companions(p):
		var a := Attributes.companion_ability(comp)
		out["sight"] += int(a.get("sight", 0))
		out["carry"] += int(a.get("carry", 0))
		var r := int(a.get("river_cost", 0))
		if r > 0:
			out["river_cost"] = r if out["river_cost"] == 0 else mini(out["river_cost"], r)
		out["forecast"] = out["forecast"] or bool(a.get("forecast", false))
		var y: Dictionary = a.get("yield", {})
		for action in y:
			if not out["yield"].has(action):
				out["yield"][action] = {}
			for item in y[action]:
				out["yield"][action][item] = int(out["yield"][action].get(item, 0)) + int(y[action][item])
	return out
