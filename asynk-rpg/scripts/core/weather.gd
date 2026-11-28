class_name Weather
extends RefCounted
## Wetter: je zwei Runden aus Seed + Jahreszeit (alle Geraete gleich).
## Reine Logik; die Anzeige macht WeatherView. Wirkung haengt vom Gelaende ab:
##   Regen:       Sumpf und Fluss +1 Schritt
##   Sturm:       Huegel +1, Gebirge +2, Sicht -1
##   Schnee:      Wald, Huegel, Gebirge +1
##   Schneesturm: jedes Landfeld +1, Gebirge +2 (also 5), Sicht -1
##   Nebel:       Sicht -2
##   Duerre:      Fluss nur 1 Schritt (Niedrigwasser), Teiche geben keinen Fisch
## Mindestens 1 Feld Sicht bleibt immer.

const SUN := "sun"
const RAIN := "rain"
const STORM := "storm"
const SNOW := "snow"
const BLIZZARD := "blizzard"
const FOG := "fog"
const DROUGHT := "drought"
const NAMES := {SUN: "Sonnenschein", RAIN: "Regen", STORM: "Sturm", SNOW: "Schnee",
	BLIZZARD: "Schneesturm", FOG: "Nebel", DROUGHT: "Dürre"}
## Wahrscheinlichkeiten je Jahreszeit (Fruehling, Sommer, Herbst, Winter).
const CHANCES := [
	{SUN: 40, RAIN: 35, FOG: 15, STORM: 10},
	{SUN: 55, RAIN: 15, STORM: 10, DROUGHT: 20},
	{SUN: 25, RAIN: 35, FOG: 25, STORM: 15},
	{SUN: 25, SNOW: 40, FOG: 15, BLIZZARD: 20},
]
const SPELL_ROUNDS := 2


## Wetter in einer Runde ("" ohne Jahreszeiten).
static func for_round(seed_value: int, round_number: int, season_length: int) -> String:
	var season := Terrain.season_for(round_number, season_length)
	if season < 0:
		return ""
	var spell := int((round_number - 1) / SPELL_ROUNDS)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, spell, "weather"])
	var table: Dictionary = CHANCES[season]
	var roll := rng.randi() % 100
	for w in table:
		roll -= int(table[w])
		if roll < 0:
			return w
	return SUN


## Zusaetzliche Schritte auf diesem Gelaende (nur wenn es ueberhaupt begehbar ist).
static func move_extra(weather: String, kind: String) -> int:
	match weather:
		RAIN:
			return 1 if kind == Terrain.SWAMP or kind == Terrain.RIVER else 0
		STORM:
			return 2 if kind == Terrain.MOUNTAIN else (1 if kind == Terrain.HILLS else 0)
		SNOW:
			return 1 if kind in [Terrain.FOREST, Terrain.DENSE_FOREST, Terrain.HILLS, Terrain.MOUNTAIN] else 0
		BLIZZARD:
			if Terrain.is_water(kind) and kind != Terrain.RIVER:
				return 0
			return 2 if kind == Terrain.MOUNTAIN else 1
		DROUGHT:
			return -1 if kind == Terrain.RIVER else 0
	return 0


static func sight_mod(weather: String) -> int:
	match weather:
		FOG:
			return -2
		STORM, BLIZZARD:
			return -1
	return 0


static func blocks_fishing(weather: String, kind: String) -> bool:
	return weather == DROUGHT and kind == Terrain.POND
