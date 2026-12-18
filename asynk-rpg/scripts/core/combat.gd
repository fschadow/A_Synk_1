class_name Combat
extends RefCounted
## Kampf-Modul (nur mit Modus-Feature "combat", z. B. "Abenteuer").
## Der Rest des Spiels ruft Kampf-Code nur hinter dem Gate
## GameRules.has_feature(state, "combat") auf; ist es aus, taucht Kampf nirgends
## auf. Kein PvP: Gegner sind nur Schattenwesen, nie andere Spieler.
##
## Spielstand:
##   state.gegner = {gegner_id: {"cell": Vector2i, "kind": str, "hp": int, "max_hp": int}}
##   player["lp"] = Lebenspunkte (10 + END-Bonus, zu Beginn jedes Zugs wieder voll)
##   player["siege"] = besiegte Gegner (Siegbedingung "gegner", fehlt = 0)
## Gegnerfelder sind fuer Spieler gesperrt (GameRules.walk_cost).
## Verhalten je Art (DATA "verhalten"): STATIONAER bleibt stehen, VERFOLGER geht
## einmal pro Rundenwechsel 1 Feld auf den naechsten Spieler im Umkreis
## PURSUE_RADIUS zu (pursue). Verfolger greifen nie selbst an. Ein Angriff kostet 1 Aktion und ist ein Schlagabtausch:
## Spieler wuerfelt (W6 + STR-Bonus + Waffe) gegen die Verteidigung des Gegners,
## dann schlaegt der Gegner (falls er noch lebt) einmal zurueck. Wuerfel aus
## Kartenseed + Runde + Zahl der bisherigen Zuege + Spieler (replay-fest).

const TYPE_ATTACK := "attack"
## Zugtypen dieses Moduls -> Feature, das an sein muss.
const MOVE_FEATURES := {TYPE_ATTACK: "combat"}

const WOLF := "schatten_wolf"
const GEIST := "schatten_geist"
const KINDS := [WOLF, GEIST]
const STATIONAER := "stationaer"
const VERFOLGER := "verfolger"
## Verfolger reagieren auf Spieler bis zu dieser Hex-Distanz.
const PURSUE_RADIUS := 3
## Werte je Art: hp, Angriff (= Schaden je Treffer und Bonus auf den Gegenwurf),
## Verteidigung (so viel muss der Spieler mit W6 + Bonus erreichen), Beute, Verhalten.
const DATA := {
	WOLF: {"name": "Schattenwolf", "hp": 6, "angriff": 2, "verteidigung": 4, "beute": {"fasern": 2},
		"verhalten": VERFOLGER},
	GEIST: {"name": "Schattengeist", "hp": 4, "angriff": 3, "verteidigung": 5, "beute": {"selten": 1},
		"verhalten": STATIONAER},
}
const ACTION_COST := 1
const BASE_LP := 10
## Verteidigung der Spieler gegen den Gegenschlag: Basis + END-Bonus.
const PLAYER_DEFENSE := 5
## Lebenspunkte nach einer Niederlage (zurueck im Lager).
const DEFEAT_LP := 5
const KILL_XP_PAIR := "str+end"
const KILL_XP := 3
## Waffen: Werkzeuge, die im Kampf +1 geben (und 1 Nutzung verbrauchen).
const WEAPONS := [Crafting.AXT, Crafting.SPITZHACKE]
const WEAPON_BONUS := 1
## Platzierung: Abstand zu Lagern/Startfeldern und zueinander, Anzahl je Feldern.
const CAMP_GAP := 4
const ENEMY_GAP := 5
const CELLS_PER_ENEMY := 300
const MIN_ENEMIES := 3
const MAX_ENEMIES := 16
## Standard-Attributwert (ohne Bonus); darueber gibt es je Punkt +1.
const ATTR_BASE := 4


## Bonus eines einzelnen Attributs: je Punkt ueber ATTR_BASE +1 (nie negativ).
static func attr_bonus(c: Dictionary, attr: String) -> int:
	return maxi(0, Attributes.value(c, attr) - ATTR_BASE)


## Volle Lebenspunkte eines Charakters.
static func max_lp(c: Dictionary) -> int:
	return BASE_LP + attr_bonus(c, "end")


static func info(kind: String) -> Dictionary:
	return DATA.get(kind, {})


## Waffe des Spielers ("" = keine): Axt vor Spitzhacke.
static func weapon_of(me: Dictionary) -> String:
	for id in WEAPONS:
		if int(me.get("werkzeug", {}).get(id, 0)) > 0:
			return id
	return ""


## Gegner auf einem Feld ("" = keiner).
static func enemy_at(state: GameState, cell: Vector2i) -> String:
	for id in state.gegner:
		if state.gegner[id]["cell"] == cell:
			return id
	return ""


## Verhalten einer Gegnerart (STATIONAER oder VERFOLGER).
static func verhalten(kind: String) -> String:
	return str(info(kind).get("verhalten", STATIONAER))


# ---------------------------------------------------------------- Verfolger

## Verfolger bewegen sich (einmal pro Rundenwechsel, GameRules._maybe_advance):
## Steht ein Spieler hoechstens PURSUE_RADIUS Felder entfernt, geht der Gegner
## 1 Feld auf den naechsten zu (Gleichstand: kleinster Spielerindex). Zielfeld:
## Nachbar, der naeher am Spieler liegt (der naechste; Gleichstand: Reihenfolge von
## HexMap.neighbors), begehbar, kein Wasser, kein Spieler, kein Dorf, kein Gegner.
## Gibt es keins, bleibt er stehen. Gegner in sortierter ID-Reihenfolge (replay-fest).
## Ohne Karte (map == null) bewegt sich niemand.
static func pursue(state: GameState, map: HexMap) -> void:
	if map == null or state.gegner.is_empty():
		return
	var taken := {}
	for p in state.players:
		taken[p["pos"]] = true
	for id in state.villages:
		taken[WorldObjects.id_cell(id)] = true
	for id in state.gegner:
		taken[state.gegner[id]["cell"]] = true
	var ids := state.gegner.keys()
	ids.sort()
	for id in ids:
		var e: Dictionary = state.gegner[id]
		if verhalten(str(e["kind"])) != VERFOLGER:
			continue
		var from: Vector2i = e["cell"]
		var target := Vector2i.ZERO
		var best := -1
		for p in state.players:
			var d := HexMap.distance(from, p["pos"])
			if d <= PURSUE_RADIUS and (best < 0 or d < best):
				best = d
				target = p["pos"]
		if best <= 1:
			continue  # niemand in der Naehe oder schon daneben
		var step := from
		var step_d := best
		for n in map.neighbors(from):
			var d := HexMap.distance(n, target)
			if d < step_d and not taken.has(n) and map.is_walkable(n) and not Terrain.is_water(map.kind_at(n)):
				step = n
				step_d = d
		if step != from:
			taken.erase(from)
			taken[step] = true
			e["cell"] = step


# ---------------------------------------------------------------- Platzierung

## Gegner beim Spielstart verteilen (nur mit Feature combat und Karte).
## blocked: weitere Felder, auf die kein Gegner darf (Doerfer, besondere Orte).
## Deterministisch aus dem Kartenseed; Lager, Spieler und Doerfer bleiben frei.
static func setup(state: GameState, map: HexMap, blocked: Array = []) -> void:
	if map == null or not GameRules.has_feature(state, "combat"):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|gegner" % int(state.settings.get("map", {}).get("seed", 0)))
	var no_go := {}
	for c in blocked:
		no_go[c] = true
	for id in state.villages:
		no_go[WorldObjects.id_cell(id)] = true
	var camps: Array[Vector2i] = []
	for p in state.players:
		camps.append(p["camp"])
		no_go[p["pos"]] = true
	# Nur Felder, die man vom ersten Lager aus zu Fuss erreicht (sonst stuende ein
	# Gegner z. B. auf einer anderen Insel und das Abenteuer endete nie).
	var reach := {}
	if not camps.is_empty():
		for c in map.reachable(camps[0], [], -1, GameRules.cost_func(state, map)):
			reach[c] = true
	var count := clampi(map.cell_count() / CELLS_PER_ENEMY, MIN_ENEMIES, MAX_ENEMIES)
	state.gegner = place(map, func(c): return not no_go.has(c) and reach.has(c), camps, count, rng)


## Reine Verteilung (testbar): free(cell) -> bool. Liefert {id: Eintrag}.
static func place(map: HexMap, free: Callable, camps: Array, count: int, rng: RandomNumberGenerator) -> Dictionary:
	var cells := map.cells()
	# Feste Reihenfolge unabhaengig vom Aufbau der Karte, dann mischen.
	cells.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	for i in range(cells.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = cells[i]
		cells[i] = cells[j]
		cells[j] = t
	var out := {}
	var chosen: Array[Vector2i] = []
	for c in cells:
		if chosen.size() >= count:
			break
		if Terrain.is_water(map.kind_at(c)) or not free.call(c):
			continue
		var ok := true
		for camp in camps:
			if HexMap.distance(c, camp) < CAMP_GAP:
				ok = false
				break
		for other in chosen:
			if ok and HexMap.distance(c, other) < ENEMY_GAP:
				ok = false
		if not ok:
			continue
		var kind: String = KINDS[rng.randi() % KINDS.size()]
		var hp := int(DATA[kind]["hp"])
		out["g%d" % (chosen.size() + 1)] = {"cell": c, "kind": kind, "hp": hp, "max_hp": hp}
		chosen.append(c)
	return out


# ---------------------------------------------------------------- Angriff

static func make_attack(state: GameState, target: String) -> Dictionary:
	return {"type": TYPE_ATTACK, "player": state.current_player, "round": state.round_number, "target": target}


## Prueft einen Kampfzug (Feature und Zugrecht sind schon geprueft).
static func validate(state: GameState, _map: HexMap, move: Dictionary) -> String:
	match move.get("type"):
		TYPE_ATTACK:
			return _validate_attack(state, move)
	return "Unbekannter Kampfzug"


static func _validate_attack(state: GameState, move: Dictionary) -> String:
	var player := int(move.get("player", -1))
	var target := str(move.get("target", ""))
	if not state.gegner.has(target):
		return "Dort ist kein Gegner"
	var e: Dictionary = state.gegner[target]
	if not state.is_explored(player, e["cell"]):
		return "Dort ist es dir zu unbekannt"
	var me := state.players[player]
	if HexMap.distance(me["pos"], e["cell"]) != 1:
		return "Der Gegner ist zu weit weg (nur auf dem Nachbarfeld)"
	if int(me.get("actions_left", 0)) < ACTION_COST:
		return GameRules.NO_ACTIONS
	return ""


## Wuerfel fuer einen Angriff: Kartenseed + Runde + Zahl der bisherigen Zuege + Spieler.
static func attack_rng(state: GameState, player: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%d|%d|%d|kampf" % [int(state.settings.get("map", {}).get("seed", 0)),
		state.round_number, state.history.size(), player])
	return rng


## Fuehrt den Schlagabtausch aus und legt das Ergebnis im Zug ab (m["kampf"]):
## {"wurf", "bonus", "treffer", "schaden", "gegen_wurf", "gegen_treffer", "gegen_schaden",
##  "gegner_besiegt", "spieler_besiegt", "beute": {item: n}}
static func apply(state: GameState, m: Dictionary) -> void:
	var p := int(m["player"])
	var me := state.players[p]
	var id := str(m["target"])
	var e: Dictionary = state.gegner[id]
	var d := info(e["kind"])
	me["actions_left"] = int(me["actions_left"]) - ACTION_COST
	var rng := attack_rng(state, p)
	var res := {"gegner": id, "kind": e["kind"]}
	# Spieler schlaegt zu
	var bonus := attr_bonus(me["char"], "str")
	# Nur die staerkste Waffe zaehlt (Speer +2 vor Axt/Spitzhacke +1) und verliert 1 Nutzung.
	var best := Equipment.best_weapon(me)
	var weapon := str(best.get("id", ""))
	if not best.is_empty():
		bonus += int(best["bonus"])
		Equipment.use_weapon(me, best)
	var roll := rng.randi_range(1, 6)
	var hit := roll + bonus >= int(d["verteidigung"])
	var dmg := maxi(1, 2 + bonus / 2) if hit else 0
	e["hp"] = int(e["hp"]) - dmg
	res.merge({"wurf": roll, "bonus": bonus, "waffe": weapon, "treffer": hit, "schaden": dmg})
	# Gegenschlag (nur, wenn der Gegner noch steht)
	var counter_roll := 0
	var counter_hit := false
	var counter_dmg := 0
	if int(e["hp"]) > 0:
		counter_roll = rng.randi_range(1, 6)
		counter_hit = counter_roll + int(d["angriff"]) >= PLAYER_DEFENSE + attr_bonus(me["char"], "end")
		# Fellruestung: 1 Schaden weniger (mindestens 0)
		counter_dmg = maxi(0, int(d["angriff"]) - Equipment.armor(me)) if counter_hit else 0
		me["lp"] = int(me.get("lp", max_lp(me["char"]))) - counter_dmg
	res.merge({"gegen_wurf": counter_roll, "gegen_treffer": counter_hit, "gegen_schaden": counter_dmg})
	# Gegner besiegt: weg, Erfahrung, Beute (bis zum Traglimit)
	var beute := {}
	if int(e["hp"]) <= 0:
		state.gegner.erase(id)
		me["siege"] = int(me.get("siege", 0)) + 1
		Specs.add_xp(me, KILL_XP_PAIR, KILL_XP)
		var limit := state.carry_limit(p)
		for item in d["beute"]:
			var have := int(me["inv"].get(item, 0))
			var got := clampi(int(d["beute"][item]), 0, maxi(0, limit - have))
			me["inv"][item] = have + got
			beute[item] = got
	res["gegner_besiegt"] = not state.gegner.has(id)
	res["beute"] = beute
	# Spieler besiegt: zurueck ins Lager, halbe Rohstoffe weg, Zug vorbei
	var defeated := int(me.get("lp", 1)) <= 0
	res["spieler_besiegt"] = defeated
	if defeated:
		var verlust := {}
		for item in me["inv"]:
			var lost := int(me["inv"][item]) / 2
			if lost > 0:
				me["inv"][item] = int(me["inv"][item]) - lost
				verlust[item] = lost
		res["verlust"] = verlust
		me["pos"] = me["camp"]
		me["lp"] = DEFEAT_LP
		me["steps_left"] = 0
		me["actions_left"] = 0
		state.reveal(p, me["pos"])
	m["kampf"] = res


## Kurztext fuers Protokoll ("" ohne Kampfergebnis).
static func result_text(m: Dictionary) -> String:
	var r: Dictionary = m.get("kampf", {})
	if r.is_empty():
		return ""
	var foe: String = info(str(r.get("kind", ""))).get("name", "Gegner")
	var parts := []
	if r.get("treffer", false):
		parts.append("trifft %s (%d Schaden)" % [foe, int(r["schaden"])])
	else:
		parts.append("verfehlt %s" % foe)
	if r.get("gegen_treffer", false):
		parts.append("wird getroffen (%d Schaden)" % int(r["gegen_schaden"]))
	if r.get("gegner_besiegt", false):
		parts.append("besiegt ihn")
	if r.get("spieler_besiegt", false):
		parts.append("unterliegt und flieht ins Lager")
	return ", ".join(parts)


## Kampfergebnis aus JSON wieder in feste Typen bringen.
static func normalize_result(raw) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var out := {}
	for key in raw:
		var v = raw[key]
		if v is float:
			out[str(key)] = int(v)
		elif v is Dictionary:
			var inner := {}
			for item in v:
				inner[str(item)] = int(v[item])
			out[str(key)] = inner
		elif v is bool or v is int:
			out[str(key)] = v
		else:
			out[str(key)] = str(v)
	return out


# ---------------------------------------------------------------- Speichern

static func gegner_to_dict(gegner: Dictionary) -> Dictionary:
	var out := {}
	for id in gegner:
		var e: Dictionary = gegner[id]
		out[id] = {"cell": [e["cell"].x, e["cell"].y], "kind": e["kind"], "hp": int(e["hp"]), "max_hp": int(e["max_hp"])}
	return out


static func gegner_from_dict(raw) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		return out
	for id in raw:
		var e = raw[id]
		if not e is Dictionary or not e.get("cell") is Array or e["cell"].size() < 2:
			continue
		out[str(id)] = {"cell": Vector2i(int(e["cell"][0]), int(e["cell"][1])), "kind": str(e.get("kind", WOLF)),
			"hp": int(e.get("hp", 1)), "max_hp": int(e.get("max_hp", e.get("hp", 1)))}
	return out
