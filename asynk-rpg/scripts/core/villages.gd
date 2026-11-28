class_name Villages
extends RefCounted
## Tier-Staemme: vermenschlichte Tiere, die auf einem Feld ein Dorf haben.
## Daten in res://data/tribes.json; hier nur Logik (ohne Szene).
##
## Ein Dorf ist ein Kartenobjekt mit ID "x,y,V" und Art "village_<tier>_<n>"
## (n = welcher Stamm dieser Art, fuer Name/Anfuehrer). Pro Tierart kann es
## mehrere Staemme geben. Auftraege: {"id", "text", "want", "reward"}.

const KIND_PREFIX := "village_"


static func is_village(kind: String) -> bool:
	return kind.begins_with(KIND_PREFIX)


static func make_kind(species: String, n: int) -> String:
	return "%s%s_%d" % [KIND_PREFIX, species, n]


## Tierart eines Dorfs ("village_fuchs_1" -> "fuchs").
static func species_of(kind: String) -> String:
	return kind.trim_prefix(KIND_PREFIX).get_slice("_", 0)


## Welcher Stamm dieser Art (fuer Namen).
static func tribe_number(kind: String) -> int:
	var parts := kind.trim_prefix(KIND_PREFIX).split("_")
	return int(parts[1]) if parts.size() > 1 else 0


## Spalte in den Grafik-Atlanten.
static func animal_index(kind: String) -> int:
	return GameData.species_order().find(species_of(kind))


static func _pick(list: Array, n: int) -> String:
	return str(list[n % list.size()]) if not list.is_empty() else ""


## Anzeige-Infos eines Stamms: {"species", "name", "village", "leader", "greeting", "people", "focus"}
static func animal(kind: String) -> Dictionary:
	var sp := species_of(kind)
	var d := GameData.species(sp)
	if d.is_empty():
		return {}
	var n := tribe_number(kind)
	return {"species": sp, "people": d.get("people", ""), "focus": d.get("focus", ""),
		"tribe": _pick(d.get("tribes", []), n), "village": _pick(d.get("villages", []), n),
		"name": _pick(d.get("leaders", []), n), "greeting": _pick(d.get("greetings", []), n)}


static func quests_for(kind: String) -> Array:
	return GameData.species(species_of(kind)).get("quests", [])


static func quest_by_id(quest_id: String) -> Dictionary:
	for sp in GameData.species_order():
		for q in GameData.species(sp).get("quests", []):
			if q["id"] == quest_id:
				return q
	return {}


## Naechster Auftrag dieses Dorfs fuer den Spieler ({} = alle erledigt).
static func current_quest(state: GameState, kind: String, player: int) -> Dictionary:
	var done: Array = state.players[player].get("quests", [])
	for q in quests_for(kind):
		if not done.has(q["id"]):
			return q
	return {}


static func items_text(items: Dictionary) -> String:
	var parts := []
	for item in items:
		parts.append("%d %s" % [int(items[item]), ResourceConfig.ITEM_NAMES.get(item, item)])
	return ", ".join(parts)


## Doerfer verteilen: auf freier Wiese, mit Abstand zueinander und zum Start.
## Die Tierarten wechseln sich ab; auf grossen Karten gibt es so mehrere
## Staemme pro Art. land_ok(cell) / free(cell) -> bool.
static func place(cells: Array, land_ok: Callable, free: Callable, start: Vector2i, count: int,
		rng: RandomNumberGenerator) -> Dictionary:
	var out := {}
	var chosen: Array[Vector2i] = []
	var candidates := cells.duplicate()
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = t
	var order := GameData.species_order()
	# Startreihenfolge der Arten mischen, damit nicht immer der Fuchs vorne liegt.
	var offset := rng.randi() % maxi(1, order.size())
	for c in candidates:
		if chosen.size() >= count:
			break
		if not land_ok.call(c) or not free.call(c):
			continue
		if HexCoord.distance(c, start) < 3:
			continue
		var spaced := true
		for other in chosen:
			if HexCoord.distance(c, other) < 6:
				spaced = false
				break
		if not spaced:
			continue
		var i := chosen.size()
		chosen.append(c)
		var species: String = order[(i + offset) % order.size()]
		out[WorldObjects.make_id(c, WorldObjects.SLOT_VILLAGE)] = make_kind(species, i / order.size())
	return out
