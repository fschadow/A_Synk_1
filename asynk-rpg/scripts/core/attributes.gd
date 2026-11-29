class_name Attributes
extends RefCounted
## Attribute einer Figur (player["attr"]) und die daraus abgeleiteten Werte.
## Rein statisch, damit Regeln, KI und Anzeige dieselben Zahlen benutzen.
## Werte 1–5, Start je 2. Mit den Startwerten ergibt sich genau das bisherige
## Verhalten (4 Schritte, Traglimit 10).
##
## | Attribut     | wirkt auf                               | Formel (Start 2)                    |
## | sicht        | Sichtweite (Nebel/Gelaende)             | 2 + Sicht -> 4                      |
## | wahrnehmung  | Erkundungsweite (Ressourcen erkennen)   | min(Sicht/2, 1 + Wahrn./2) -> 2     |
## | ausdauer     | Schritte pro Zug                        | 2 + Ausdauer -> 4                   |
## | staerke      | Traglimit (im Kampfmodus: Schaden)      | 6 + 2 * Staerke -> 10               |
## | geschick     | +1 Ertrag beim Sammeln/Fischen ab 4     | (im Kampfmodus: Ausweichen)         |

const SICHT := "sicht"
const WAHRNEHMUNG := "wahrnehmung"
const AUSDAUER := "ausdauer"
const STAERKE := "staerke"
const GESCHICK := "geschick"
const NAMES := [SICHT, WAHRNEHMUNG, AUSDAUER, STAERKE, GESCHICK]
const LABELS := {SICHT: "Sicht", WAHRNEHMUNG: "Wahrnehmung", AUSDAUER: "Ausdauer",
	STAERKE: "Stärke", GESCHICK: "Geschick"}
const START := 2
const MIN := 1
const MAX := 5
## Ab diesem Geschick gibt Sammeln/Fischen ein Stueck mehr.
const SKILL_BONUS_FROM := 4


static func defaults() -> Dictionary:
	var a := {}
	for n in NAMES:
		a[n] = START
	return a


## Aus Speicherdaten lesen: fehlende/kaputte Werte -> Start, alles auf 1–5.
static func read(raw) -> Dictionary:
	var a := defaults()
	if raw is Dictionary:
		for n in NAMES:
			a[n] = clampi(int(raw.get(n, START)), MIN, MAX)
	return a


static func value(player: Dictionary, attr_name: String) -> int:
	return int(player.get("attr", {}).get(attr_name, START))


static func sight_range(player: Dictionary) -> int:
	return 2 + value(player, SICHT)


## Erkundung: Kombination aus Sicht und Wahrnehmung, nie mehr als die halbe Sichtweite.
static func explore_range(player: Dictionary) -> int:
	return mini(sight_range(player) / 2, 1 + value(player, WAHRNEHMUNG) / 2)


static func steps_per_turn(player: Dictionary) -> int:
	return 2 + value(player, AUSDAUER)


static func carry_limit(player: Dictionary) -> int:
	return 6 + 2 * value(player, STAERKE)


## Zusaetzlicher Ertrag je Stueck beim Sammeln und Fischen.
static func harvest_bonus(player: Dictionary, action: String) -> int:
	if action != ResourceConfig.ACT_COLLECT and action != ResourceConfig.ACT_FISH:
		return 0
	return 1 if value(player, GESCHICK) >= SKILL_BONUS_FROM else 0
