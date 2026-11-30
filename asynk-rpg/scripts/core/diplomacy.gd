class_name Diplomacy
extends RefCounted
## Beziehungen zwischen Spielern und Tier-Staemmen (pro Spieler).
## Reine Logik; Daten der Staemme in res://data/tribes.json.
##
## Beziehung -100..100:
##   unter -20 feindlich · bis 19 neutral · ab 20 freundlich (Handel)
##   ab 50 vertraut (Begleiter) · ab 75 verbuendet (Stamm produziert Vorraete)
## Steigt durch Geschenke (Vorlieben, Beduerfnisse der Jahreszeit doppelt) und
## Auftraege, jeweils mal Diplomatie-Faktor (CHA + WIL). Sinkt, wenn ein
## befreundeter Stamm in einer Jahreszeit sein Beduerfnis nicht bekommt.

const FRIENDLY := 20
const TRUSTED := 50
const ALLIED := 75
const HOSTILE := -20
const SAME_SPECIES_BONUS := 15
const QUEST_POINTS := 15
const TRADE_POINTS := 1
const NEED_PENALTY := 10
## Hoechstens so viel liegt bei einem verbuendeten Stamm zum Abholen bereit (je Rohstoff).
const STOCK_CAP := 8


static func level_name(value: int) -> String:
	if value < HOSTILE:
		return "feindlich"
	if value < FRIENDLY:
		return "neutral"
	if value < TRUSTED:
		return "freundlich"
	if value < ALLIED:
		return "vertraut"
	return "verbündet"


static func species_data(kind: String) -> Dictionary:
	return GameData.species(Villages.species_of(kind))


## Aktuelle Beziehung (ohne Eintrag: Startwert, eigene Tierart +15).
static func relation(state: GameState, player: int, village_id: String, kind: String) -> int:
	var pid: String = state.players[player]["id"]
	var rel: Dictionary = state.relations.get(pid, {})
	if rel.has(village_id):
		return int(rel[village_id])
	return SAME_SPECIES_BONUS if state.players[player]["char"]["species"] == Villages.species_of(kind) else 0


static func set_relation(state: GameState, player: int, village_id: String, value: int) -> void:
	var pid: String = state.players[player]["id"]
	if not state.relations.has(pid):
		state.relations[pid] = {}
	value = clampi(value, -100, 100)
	state.relations[pid][village_id] = value
	# Buendnis beginnt bzw. endet: ab dann wird produziert.
	var allies: Dictionary = state.alliances.get(pid, {})
	if value >= ALLIED and not allies.has(village_id):
		allies[village_id] = state.round_number
	elif value < ALLIED:
		allies.erase(village_id)
	state.alliances[pid] = allies


static func add_relation(state: GameState, player: int, village_id: String, kind: String, points: int) -> void:
	set_relation(state, player, village_id, relation(state, player, village_id, kind) + points)


## Was der Stamm in der naechsten Jahreszeit brauchen wird (Diplomat Stufe 3).
static func next_need(state: GameState, kind: String) -> Dictionary:
	var season := state.season()
	if season < 0:
		return {}
	var raw: Dictionary = species_data(kind).get("needs", {}).get(str((season + 1) % 4), {})
	var out := {}
	for item in raw:
		out[item] = int(raw[item])
	return out


## Was der Stamm in der aktuellen Jahreszeit braucht ({} = nichts).
static func need(state: GameState, kind: String) -> Dictionary:
	var season := state.season()
	if season < 0:
		return {}
	var raw: Dictionary = species_data(kind).get("needs", {}).get(str(season), {})
	var out := {}
	for item in raw:
		out[item] = int(raw[item])  # JSON liefert Kommazahlen
	return out


static func need_key(state: GameState) -> String:
	return "y%d_s%d" % [state.year(), state.season()]


## Schon gelieferte Menge fuer das aktuelle Beduerfnis: {item: n}
static func need_delivered(state: GameState, player: int, village_id: String) -> Dictionary:
	var entry: Dictionary = state.needs_done.get(state.players[player]["id"], {}).get(village_id, {})
	return entry.get("items", {}) if entry.get("key", "") == need_key(state) else {}


static func need_fulfilled(state: GameState, player: int, village_id: String, kind: String) -> bool:
	var want := need(state, kind)
	if want.is_empty():
		return true
	var got := need_delivered(state, player, village_id)
	for item in want:
		if int(got.get(item, 0)) < int(want[item]):
			return false
	return true


## Beziehungspunkte fuer ein Geschenk (vor dem Uebergeben berechnet).
static func gift_points(state: GameState, player: int, village_id: String, kind: String, item: String, amount: int) -> int:
	var likes: Dictionary = species_data(kind).get("likes", {})
	var per := float(likes.get(item, 0.5))
	var want := need(state, kind)
	var still_needed := 0
	if want.has(item):
		still_needed = maxi(0, int(want[item]) - int(need_delivered(state, player, village_id).get(item, 0)))
	var needed := mini(amount, still_needed)
	var points := per * (amount + needed)  # was gebraucht wird, zaehlt doppelt
	if Specs.level(state, player, Specs.DIPLOMAT) >= 1:
		points *= 1.25  # Diplomat: Geschenke wirken staerker
	return maxi(1, roundi(points * Attributes.diplomacy_factor(state.players[player]["char"])))


static func quest_points(state: GameState, player: int) -> int:
	var bonus := 1.25 if Specs.level(state, player, Specs.DIPLOMAT) >= 2 else 1.0
	return roundi(QUEST_POINTS * bonus * Attributes.diplomacy_factor(state.players[player]["char"]))


static func trades(kind: String) -> Array:
	return species_data(kind).get("trades", [])


static func companion_info(kind: String) -> Dictionary:
	return species_data(kind).get("companion", {})


## Vorraete, die ein verbuendeter Stamm fuer den Spieler bereithaelt: {item: n}.
## Wird nicht jede Runde gespeichert, sondern aus "verbuendet seit" berechnet.
static func pending_stock(state: GameState, player: int, village_id: String, kind: String) -> Dictionary:
	var since = state.alliances.get(state.players[player]["id"], {}).get(village_id)
	if since == null:
		return {}
	var prod: Dictionary = species_data(kind).get("produces", {})
	var items: Dictionary = prod.get("items", {})
	var every := maxi(1, int(prod.get("every", 1)))
	var length := int(state.settings.get("season_length", 0))
	var rounds := 0
	for r in range(int(since) + 1, state.round_number + 1):
		if prod.get("winter", false) or Terrain.season_for(r, length) != Terrain.WINTER:
			rounds += 1
	var cycles := rounds / every
	var out := {}
	if cycles <= 0:
		return out
	for item in items:
		out[item] = mini(STOCK_CAP, cycles * int(items[item]))
	return out


## Am Ende einer Jahreszeit: befreundete Staemme, deren Beduerfnis nicht erfuellt
## wurde, sind enttaeuscht. Wird von GameRules beim Jahreszeitenwechsel aufgerufen,
## solange state noch in der alten Jahreszeit ist.
static func season_ends(state: GameState) -> void:
	for i in state.players.size():
		for village_id in state.villages:
			var kind: String = state.villages[village_id]
			if need(state, kind).is_empty():
				continue
			if relation(state, i, village_id, kind) >= FRIENDLY and not need_fulfilled(state, i, village_id, kind):
				add_relation(state, i, village_id, kind, -NEED_PENALTY)
