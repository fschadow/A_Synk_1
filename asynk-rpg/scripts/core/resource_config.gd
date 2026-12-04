class_name ResourceConfig
extends RefCounted
## Alle Zahlen und Zuordnungen rund um Rohstoffe an einer Stelle.
## Zum Balancing nur hier etwas aendern.

# --- Rohstoffe (Schluessel im Inventar) ---
const HOLZ := "holz"
const AESTE := "aeste"
const OBST := "obst"
const LAUB := "laub"
const STEIN := "stein"
const FISCH := "fisch"
const KRAEUTER := "kraeuter"
const ERZ := "erz"
const SELTEN := "selten"
const FASERN := "fasern"
const ITEMS: Array[String] = [HOLZ, AESTE, OBST, LAUB, STEIN, FISCH, KRAEUTER, ERZ, FASERN, SELTEN]
const ITEM_NAMES := {
	HOLZ: "Holz", AESTE: "Äste", OBST: "Obst", LAUB: "Laub", STEIN: "Stein", FISCH: "Fisch",
	KRAEUTER: "Kräuter", ERZ: "Erz", FASERN: "Fasern", SELTEN: "Seltenes",
}

## Tragegrenze ohne Charakter (alte Spielstaende). Sonst: Attributes.carry_limit
## (STR + END) bzw. GameState.carry_limit().
const CARRY_LIMIT := 10

# --- Faehigkeiten (Knoepfe in der Aktionsleiste) ---
const ACT_WALK := "walk"
const ACT_COLLECT := "collect"  # Aeste + Obst/Laub vom Baum, waechst nach
const ACT_FELL := "fell"        # Baum faellen: Holz, Baum ist fuer immer weg
const ACT_MINE := "mine"        # Steinhaufen abbauen, leer = weg
const ACT_FISH := "fish"        # an Pfuetzen und Gewaessern fischen, waechst nach

## Was es kostet, einmal abzubauen (in Schritten).
## Abbauen/Sammeln kostet eine Aktion (Aktionen sind von den Schritten getrennt).
const ACTION_COST := 1

# --- Objektarten auf der Karte ---
const KIND_TREE_BLOSSOM := "tree_blossom"
const KIND_TREE_APPLE := "tree_apple"
const KIND_TREE_AUTUMN := "tree_autumn"
const KIND_TREE_BARE := "tree_bare"
const KIND_STONE := "stone"
const KIND_PUDDLE := "puddle"
const KIND_REEDS := "reeds"      # Schilf (Sumpf/Wiese): Sammeln -> Fasern
## Was "Sammeln" an Natur-Objekten bringt. Erz, Kraeuter und Seltenes haben
## kein eigenes Vorkommen mehr, sie fallen nur zufaellig beim Sammeln ab
## (siehe BONUS_DROPS).
const NATURE_YIELD := {KIND_REEDS: FASERN}

# --- Zufallsfunde beim Sammeln/Abbauen/Fischen (Faellen nicht) ---
const RARE_CHANCE := 0.05   # Seltenes bei jedem Sammeln (Baeume, Stein, Fischen, Schilf)
const ORE_CHANCE := 0.10    # Erz beim Abbauen an Stein
const HERB_CHANCE := 0.10   # Kraeuter beim Sammeln an Baeumen
## Apfelbaum: so oft Obst je Jahreszeit, der Rest je zur Haelfte Aeste und Laub.
## Herbst und Winter: kein Obst.
const SUMMER_FRUIT_CHANCE := 0.75
const SPRING_FRUIT_CHANCE := 0.10
const SEASON_SPRING := 0
const SEASON_SUMMER := 1
const SEASON_AUTUMN := 2
const SEASON_WINTER := 3
## Gefaellte Waldbaeume wachsen nach so vielen Runden nach (wenn der Wald bleibt).
const FOREST_REGROW_ROUNDS := 8

## Atlas-Koordinaten in Tiles-Objeckte_O-R.png (Ebenen O-L und O-R) -> Objektart.
const OBJECT_ATLAS := {
	Vector2i(0, 0): KIND_TREE_BLOSSOM,
	Vector2i(2, 0): KIND_TREE_APPLE,
	Vector2i(4, 0): KIND_TREE_AUTUMN,
	Vector2i(6, 0): KIND_TREE_BARE,
	Vector2i(0, 1): KIND_STONE,
}
## Atlas-Koordinaten in Tiles-Teraing.png, auf denen Pfuetzen sind (Fischen).
const PUDDLE_ATLAS: Array[Vector2i] = [Vector2i(1, 1), Vector2i(3, 1), Vector2i(5, 1), Vector2i(7, 1)]

const TREE_KINDS: Array[String] = [KIND_TREE_BLOSSOM, KIND_TREE_APPLE, KIND_TREE_AUTUMN, KIND_TREE_BARE]

## Startvorrat je Objekt (wie oft man abbauen kann).
const STOCK := {
	KIND_TREE_BLOSSOM: 3,
	KIND_TREE_APPLE: 3,
	KIND_TREE_AUTUMN: 3,
	KIND_TREE_BARE: 3,
	KIND_STONE: 3,
	KIND_PUDDLE: 1,  # Pfuetzen geben nur wenig Fisch
	KIND_REEDS: 3,
}

## Holz beim Faellen eines Baums.
const FELL_WOOD := 3

## Alle wie viele Runden ein Vorrat um 1 nachwaechst. Steine wachsen nicht nach.
const REGROW_ROUNDS := 3
const REGROWS := {
	KIND_TREE_BLOSSOM: true,
	KIND_TREE_APPLE: true,
	KIND_TREE_AUTUMN: true,
	KIND_TREE_BARE: true,
	KIND_STONE: false,
	KIND_PUDDLE: true,
	KIND_REEDS: true,
}



## Startvorrat eines Objekts (Gewaesser: siehe Terrain.FISH_STOCK).
static func stock(kind: String) -> int:
	if Terrain.FISH_STOCK.has(kind):
		return Terrain.FISH_STOCK[kind]
	return STOCK.get(kind, 0)


static func regrows(kind: String) -> bool:
	return Terrain.FISH_STOCK.has(kind) or REGROWS.get(kind, false)


static func is_tree(kind: String) -> bool:
	return TREE_KINDS.has(kind)


## Passt diese Faehigkeit zu dieser Objektart?
static func action_fits(action: String, kind: String) -> bool:
	match action:
		ACT_COLLECT:
			return TREE_KINDS.has(kind) or kind == KIND_REEDS
		ACT_FELL:
			return TREE_KINDS.has(kind)
		ACT_MINE:
			return kind == KIND_STONE
		ACT_FISH:
			return kind == KIND_PUDDLE or Terrain.is_water(kind)
	return false


## Welche Sorten eine Aktion an diesem Objekt hergeben KANN (je 1 Stueck,
## ohne Zufallsfunde): fuer Menue, Anzeige und die Tragegrenze.
## Was wirklich herauskommt, wuerfelt roll(). season -1 = ohne Jahreszeiten.
static func yields(action: String, kind: String, season := -1) -> Dictionary:
	match action:
		ACT_COLLECT:
			if NATURE_YIELD.has(kind):
				return {NATURE_YIELD[kind]: 1}
			if not is_tree(kind):
				return {}
			if season == SEASON_WINTER:
				return {AESTE: 1}
			var y := {AESTE: 1, LAUB: 1}
			if kind == KIND_TREE_APPLE and fruit_chance(season) > 0.0:
				y[OBST] = 1
			return y
		ACT_FELL:
			return {HOLZ: FELL_WOOD}
		ACT_MINE:
			return {STEIN: 1}
		ACT_FISH:
			return {FISCH: 1}
	return {}


## Obst-Chance am Apfelbaum (season -1 = ohne Jahreszeiten: gleich verteilt).
static func fruit_chance(season: int) -> float:
	match season:
		SEASON_SPRING:
			return SPRING_FRUIT_CHANCE
		SEASON_SUMMER:
			return SUMMER_FRUIT_CHANCE
		SEASON_AUTUMN, SEASON_WINTER:
			return 0.0
	return 1.0 / 3.0


## Zufallsfunde zusaetzlich zum Ertrag: {item: chance}.
static func bonus_drops(action: String, kind: String) -> Dictionary:
	match action:
		ACT_COLLECT:
			if is_tree(kind):
				return {KRAEUTER: HERB_CHANCE, SELTEN: RARE_CHANCE}
			return {SELTEN: RARE_CHANCE}
		ACT_MINE:
			return {ERZ: ORE_CHANCE, SELTEN: RARE_CHANCE}
		ACT_FISH:
			return {SELTEN: RARE_CHANCE}
	return {}


## Wuerfelt den Ertrag einer Aktion: {item: menge}. Baeume geben genau eine
## Sorte (Aeste/Laub, Apfelbaum auch Obst nach fruit_chance), dazu
## unabhaengig die Zufallsfunde. rng muss auf allen Geraeten gleich geseedet
## sein (siehe GameRules.harvest_rng).
static func roll(action: String, kind: String, season: int, rng: RandomNumberGenerator) -> Dictionary:
	var base := yields(action, kind, season)
	var y := {}
	if action == ACT_COLLECT and is_tree(kind) and base.size() > 1:
		var pick := rng.randf()
		var item := AESTE
		if base.has(OBST):
			var rest := (1.0 - fruit_chance(season)) / 2.0
			item = AESTE if pick < rest else (LAUB if pick < 2.0 * rest else OBST)
		else:
			var keys: Array = base.keys()
			item = keys[mini(int(pick * keys.size()), keys.size() - 1)]
		y[item] = 1
	else:
		y = base.duplicate()
	var drops := bonus_drops(action, kind)
	for item in drops:
		if rng.randf() < float(drops[item]):
			y[item] = int(y.get(item, 0)) + 1
	return y


## Ist das ein besonderer Fund (fuer hervorgehobene Anzeige)?
static func is_special(item: String) -> bool:
	return item == SELTEN or item == ERZ or item == KRAEUTER


static func empty_inventory() -> Dictionary:
	var inv := {}
	for item in ITEMS:
		inv[item] = 0
	return inv
