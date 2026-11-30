class_name Sites
extends RefCounted
## Besondere Orte auf der Karte (Ruinen, Steinkreise, Quellen, ...).
## Reine Logik ohne Nodes. Ein Ort ist ein Kartenobjekt mit ID "x,y,S" und
## Art "site_<art>". Wer ihn zuerst untersucht, bekommt den Fund (nur einmal
## pro Welt, GameState.sites). Der Fund haengt nur vom Kartenseed und der
## Orts-ID ab, ist also auf allen Geraeten gleich.
## Manche Orte sind verborgen: man sieht sie erst mit PER + INT >= HIDDEN_SENSE.

const KIND_PREFIX := "site_"
const RUIN := "site_ruin"
const STONES := "site_stones"
const SPRING := "site_spring"
const BEES := "site_bees"
const CAVE := "site_cave"
const WRECK := "site_wreck"
const KINDS: Array[String] = [RUIN, STONES, SPRING, BEES, CAVE, WRECK]

const NAMES := {RUIN: "Ruine", STONES: "Steinkreis", SPRING: "Quelle", BEES: "Bienenwald",
	CAVE: "Bärenhöhle", WRECK: "Schiffswrack"}
## Symbol-Buchstabe und Farbe fuer die Karte
const ICONS := {RUIN: ["R", Color(0.78, 0.7, 0.55)], STONES: ["K", Color(0.7, 0.72, 0.8)],
	SPRING: ["Q", Color(0.45, 0.75, 0.95)], BEES: ["H", Color(0.95, 0.8, 0.3)],
	CAVE: ["B", Color(0.6, 0.48, 0.38)], WRECK: ["W", Color(0.55, 0.62, 0.7)]}

## Schritte fuer das Untersuchen
const STEP_COST := 2
## PER + INT, ab der man verborgene Orte sieht
const HIDDEN_SENSE := 10
## Orte je 1600 Felder: 2 bis 3
const PER_CELLS := 1600
## Mindestabstand zwischen Orten und zum Start
const MIN_GAP := 8
const START_GAP := 4


static func is_site(kind: String) -> bool:
	return kind.begins_with(KIND_PREFIX)


static func site_name(kind: String) -> String:
	return NAMES.get(kind, "Besonderer Ort")


## Wie viele Orte bekommt eine Karte mit so vielen Feldern? (2-3 je 1600)
static func count_for(cells: int, rng: RandomNumberGenerator) -> int:
	var base := cells * 2 / PER_CELLS
	var extra := rng.randi_range(0, maxi(0, cells / PER_CELLS))
	return maxi(1, base + extra)


## Ist der Ort verborgen? (fest aus der ID: Ruinen und Hoehlen je jede zweite)
static func is_hidden(id: String, kind: String) -> bool:
	if kind != RUIN and kind != CAVE:
		return false
	return absi(id.hash()) % 2 == 0


## Schritte fuer das Untersuchen (Wissender Stufe 3: 1).
static func step_cost(state: GameState, player: int) -> int:
	return 1 if Specs.level(state, player, Specs.SAGE) >= 3 else STEP_COST


## Kann der Spieler den Ort sehen (erkundet und, falls verborgen, mit genug Gespür)?
static func is_known(state: GameState, player: int, id: String, kind: String) -> bool:
	if not state.is_explored(player, WorldObjects.id_cell(id)):
		return false
	if not is_hidden(id, kind) or Specs.level(state, player, Specs.SAGE) >= 3:
		return true
	var c: Dictionary = state.players[player]["char"]
	return Attributes.value(c, "per") + Attributes.value(c, "int") >= HIDDEN_SENSE


## Passt die Art zum Feld? kind_at(cell) -> Gelaendeart.
static func fits(kind: String, cell: Vector2i, kind_at: Callable, on_map: Callable) -> bool:
	var k: String = kind_at.call(cell)
	var around := []
	for n in HexCoord.neighbors(cell):
		if on_map.call(n):
			around.append(kind_at.call(n))
	match kind:
		WRECK:
			return k == Terrain.BEACH and around.any(func(a): return a in [Terrain.SHALLOW, Terrain.DEEP, Terrain.OCEAN])
		STONES:
			return k == Terrain.HILLS
		CAVE:
			return k == Terrain.HILLS and around.has(Terrain.MOUNTAIN)
		BEES:
			return k in Terrain.FOREST_KINDS
		SPRING:
			return k in [Terrain.GRASS, Terrain.FOREST, Terrain.HILLS]
	# Ruine: auf festem Land
	return k in [Terrain.GRASS, Terrain.DESERT, Terrain.TUNDRA, Terrain.HILLS]


## Orte verteilen. cells: alle Felder; kind_at/on_map wie in fits();
## free(cell) -> bool (kein Dorf/Baum/Stein dort). Liefert {id: Art}.
static func place(cells: Array, kind_at: Callable, on_map: Callable, free: Callable, start: Vector2i,
		rng: RandomNumberGenerator) -> Dictionary:
	var out := {}
	var count := count_for(cells.size(), rng)
	var candidates := cells.duplicate()
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = t
	var chosen: Array[Vector2i] = []
	var offset := rng.randi() % KINDS.size()
	for i in count:
		# Gewuenschte Art; gibt es kein passendes Feld, wird es eine Ruine.
		var want: String = KINDS[(i + offset) % KINDS.size()]
		for kind in [want, RUIN]:
			var cell = _pick(candidates, kind, kind_at, on_map, free, start, chosen)
			if cell != null:
				chosen.append(cell)
				out[WorldObjects.make_id(cell, WorldObjects.SLOT_SITE)] = kind
				break
	return out


static func _pick(candidates: Array, kind: String, kind_at: Callable, on_map: Callable, free: Callable,
		start: Vector2i, chosen: Array[Vector2i]) -> Variant:
	for c in candidates:
		if HexCoord.distance(c, start) < START_GAP or not free.call(c):
			continue
		if not fits(kind, c, kind_at, on_map):
			continue
		var spaced := true
		for o in chosen:
			if HexCoord.distance(c, o) < MIN_GAP:
				spaced = false
				break
		if spaced:
			return c
	return null


## Was man am Ort findet (fest aus Kartenseed + ID):
## {"items": {item: n}, "reveal": [Mitte, Radius] oder [], "text": String}
static func find(state: GameState, id: String, kind: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(state.settings.get("map", {}).get("seed", 0)), id])
	var cell := WorldObjects.id_cell(id)
	var items := {}
	var reveal := []
	var text := ""
	match kind:
		RUIN:
			items = {ResourceConfig.SELTEN: rng.randi_range(1, 2)}
			text = "In der Ruine liegen alte, glänzende Fundstücke."
			if rng.randf() < 0.5:
				reveal = [_far_cell(cell, rng, 10), 5]
				text += " Dazu eine verblasste Karte!"
		STONES:
			items = {ResourceConfig.KRAEUTER: 1}
			reveal = [cell, 12]
			text = "Vom Steinkreis überblickst du das weite Land."
		SPRING:
			items = {ResourceConfig.KRAEUTER: 2, ResourceConfig.OBST: 2}
			text = "An der Quelle wachsen Heilkräuter und Beeren."
		BEES:
			items = {ResourceConfig.OBST: 3, ResourceConfig.FASERN: 1}
			text = "Die Bienen teilen ihren Honig und ihr Wachs."
		CAVE:
			items = {ResourceConfig.ERZ: 2}
			text = "In der verlassenen Bärenhöhle glitzert Erz."
			if rng.randf() < 0.5:
				items[ResourceConfig.SELTEN] = 1
				text += " Ganz hinten liegt etwas Seltenes."
		WRECK:
			items = {ResourceConfig.HOLZ: 3, ResourceConfig.FASERN: 2}
			reveal = [_far_cell(cell, rng, 8), 6]
			text = "Im Wrack findest du Planken, Seile und eine Seekarte."
	return {"items": items, "reveal": reveal, "text": text}


## Ein Feld etwa dist Felder entfernt in zufaelliger Richtung.
static func _far_cell(cell: Vector2i, rng: RandomNumberGenerator, dist: int) -> Vector2i:
	var ring := HexCoord.ring(cell, dist)
	return ring[rng.randi() % ring.size()]


## Text fuer Fund-Meldung und Feld-Info ("3 Seltenes, Karte").
static func find_summary(f: Dictionary) -> String:
	var parts := []
	if not f["items"].is_empty():
		parts.append(Villages.items_text(f["items"]))
	if not f["reveal"].is_empty():
		parts.append("Karte der Gegend")
	return ", ".join(parts)
