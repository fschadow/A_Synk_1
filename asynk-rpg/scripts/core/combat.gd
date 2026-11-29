class_name Combat
extends RefCounted
## Kampf-Modul (nur mit Modus-Feature "combat", z. B. "Abenteuer").
## Der Rest des Spiels ruft Kampf-Code nur hinter dem Gate
## GameRules.has_feature(state, "combat") auf; ist es aus, taucht Kampf nirgends
## auf. Phase 1 legt nur das Geruest an: Zugtyp + Gate. Gegner, Werte (LP,
## Angriff), Wuerfel aus Seed + Runde + Zugindex und Ausruestung folgen in
## Phase 2 (siehe docs/roadmap.md).

const TYPE_ATTACK := "attack"
## Zugtypen dieses Moduls -> Feature, das an sein muss.
const MOVE_FEATURES := {TYPE_ATTACK: "combat"}


## Prueft einen Kampfzug (Feature ist schon geprueft).
static func validate(_state: GameState, _map: HexMap, move: Dictionary) -> String:
	match move.get("type"):
		TYPE_ATTACK:
			return "Angreifen kommt in einer späteren Version"
	return "Unbekannter Kampfzug"
