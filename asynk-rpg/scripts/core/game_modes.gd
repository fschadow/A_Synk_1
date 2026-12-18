class_name GameModes
extends RefCounted
## Spielmodi als Daten, nicht als Codezweige. Ein Modus legt fest, welche
## Module an sind (features) und wann jemand gewinnt (win). Im Spielstand steht
## alles in settings: {"mode": id, "features": {...}, "win": {...}}, damit
## Regeln, KI und Anzeige nur GameRules.has_feature()/check_winner() fragen.
##
## Features:
##   combat   – Kampf samt Zubehoer (Gegner, Angriff, Ausruestung). Aus = taucht
##              nirgends auf (validate lehnt Kampfzuege ab, UI/Karte/KI fragen das Gate).
##   building – Bauprojekte in den Doerfern (Phase 2)
##   seasons  – Jahreszeiten (aus = season_length 0)
##
## Siegbedingungen (win.type):
##   none   – freies Spiel ohne Ziel (bisheriges Verhalten, alte Spielstaende)
##   ruf    – wer zuerst win.target Ruf hat, gewinnt (Ruf = erledigte Auftraege,
##            spaeter auch Bauprojekte)
##   points – nach win.rounds Runden gewinnt, wer die meisten Punkte hat
##            (POINTS_PER_QUEST je Auftrag + 1 je getragenem Rohstoff)
##   coop   – alle gemeinsam: bis Ende des ersten Winters zusammen win.target
##            Ruf (Auftraege) UND den Winterbedarf von win.vorrat Doerfern decken
##            (hoechstens alle Doerfer der Karte; Vorraete siehe DorfVorrat), sonst
##            verlieren alle. Ohne "vorrat" (alte Staende) zaehlen nur die Auftraege.
##   gegner – (Abenteuer) sind alle Gegner besiegt, ist das Spiel vorbei:
##            Platzierung nach besiegten Gegnern (player["siege"]), gleiche Zahl =
##            gleicher Platz; mehrere auf Platz 1 gewinnen gemeinsam.
##            Mit Rundenlimit entscheidet bei Limit ebenfalls die Platzierung.

const FREI := "frei"
const AUFBAU := "aufbau"
const RENNEN := "rennen"
const KOOP_WINTER := "koop_winter"
const ABENTEUER := "abenteuer"

const POINTS_PER_QUEST := 5
const ROUND_LIMITS := [0, 10, 20, 30, 50]

const MODES := {
	FREI: {"name": "Frei", "beschreibung": "Ohne Ziel: erkunden, sammeln, Aufträge erledigen.",
		"features": {"combat": false, "building": false, "seasons": true},
		"win": {"type": "none"}, "defaults": {"round_limit": 0}},
	AUFBAU: {"name": "Aufbau", "beschreibung": "Friedlich: Hilf den Dörfern. Wer zuerst genug Ruf hat, gewinnt.",
		"features": {"combat": false, "building": true, "seasons": true},
		"win": {"type": "ruf", "target": 8}, "defaults": {"round_limit": 0}},
	RENNEN: {"name": "Punkte-Rennen", "beschreibung": "Friedlich: Nach dem Rundenlimit gewinnt, wer die meisten Punkte hat (Aufträge, Rohstoffe).",
		"features": {"combat": false, "building": false, "seasons": true},
		"win": {"type": "points"}, "defaults": {"round_limit": 20}},
	KOOP_WINTER: {"name": "Kooperativ: Winter", "beschreibung": "Alle zusammen: Erledigt gemeinsam 10 Aufträge und füllt die Wintervorräte von 2 Dörfern (gibt es weniger Dörfer: allen), bevor der erste Winter endet.",
		"features": {"combat": false, "building": false, "seasons": true},
		"win": {"type": "coop", "target": 10, "vorrat": 2}, "defaults": {"round_limit": 0}},
	ABENTEUER: {"name": "Abenteuer", "beschreibung": "Mit Kampf: Besiegt die Schattenwesen. Ist das letzte besiegt, gewinnt, wer die meisten besiegt hat.",
		"features": {"combat": true, "building": true, "seasons": true},
		"win": {"type": "gegner"}, "defaults": {"round_limit": 0}},
}
const ORDER := [FREI, AUFBAU, RENNEN, KOOP_WINTER, ABENTEUER]
## Diese Modi brauchen Jahreszeiten bzw. ein Rundenlimit (Schalter gesperrt).
const NEEDS_SEASONS := [KOOP_WINTER]
const NEEDS_ROUND_LIMIT := [RENNEN]


static func get_mode(id: String) -> Dictionary:
	return MODES.get(id, MODES[FREI])


## Startwerte der Schalter fuer einen Modus (fuer die Lobby).
static func default_options(id: String) -> Dictionary:
	var m := get_mode(id)
	return {"combat": m["features"]["combat"], "seasons": m["features"]["seasons"],
		"round_limit": int(m["defaults"]["round_limit"])}


## Spiel-Einstellungen fuer GameState.settings aus Modus + Schaltern der Lobby.
## season_length: gewuenschte Laenge, wenn Jahreszeiten an sind.
static func settings_for(id: String, options: Dictionary = {}, season_length: int = 10) -> Dictionary:
	if not MODES.has(id):
		id = FREI
	var m := get_mode(id)
	var opts := default_options(id)
	opts.merge(options, true)
	var features: Dictionary = m["features"].duplicate()
	features["combat"] = bool(opts["combat"])
	features["seasons"] = bool(opts["seasons"]) or NEEDS_SEASONS.has(id)
	var win: Dictionary = m["win"].duplicate()
	var limit := int(opts["round_limit"])
	if NEEDS_ROUND_LIMIT.has(id) and limit <= 0:
		limit = int(m["defaults"]["round_limit"])
	win["rounds"] = limit
	return {"mode": id, "features": features, "win": win,
		"season_length": season_length if features["seasons"] else 0}


## Aeltere Spielstaende (ohne Modus) -> "Frei" mit heutigem Verhalten.
static func migrate(settings: Dictionary) -> Dictionary:
	if settings.has("mode"):
		return _normalize(settings)
	var s := settings.duplicate(true)
	s["mode"] = FREI
	var features := {"combat": false, "building": false,
		"seasons": int(s.get("season_length", 0)) > 0}
	features.merge(s.get("features", {}), true)
	s["features"] = features
	s["win"] = {"type": "none", "rounds": 0}
	return _normalize(s)


## JSON liefert Zahlen als float: Ganzzahlen wieder zu int machen, damit
## Spielstaende nach dem Laden genau gleich sind.
static func _normalize(settings: Dictionary) -> Dictionary:
	var s := settings
	if s.has("season_length"):
		s["season_length"] = int(s["season_length"])
	var win = s.get("win")
	if win is Dictionary:
		for key in ["rounds", "target", "vorrat"]:
			if win.has(key):
				win[key] = int(win[key])
	var features = s.get("features")
	if features is Dictionary:
		for key in features:
			features[key] = bool(features[key])
	return s


## Ruf eines Spielers (Aufbau-Modus): Auftraege + Ruf aus Dorf-Bauprojekten.
static func ruf(player: Dictionary) -> int:
	return player.get("quests", []).size() + int(player.get("ruf_bonus", 0))


## Besiegte Gegner eines Spielers (Abenteuer).
static func siege(player: Dictionary) -> int:
	return int(player.get("siege", 0))


## Punkte eines Spielers (Punkte-Rennen).
static func points(player: Dictionary) -> int:
	var p: int = player.get("quests", []).size() * POINTS_PER_QUEST
	for item in player.get("inv", {}):
		p += int(player["inv"][item])
	return p


## Letzte Runde des ersten Winters (Koop) oder -1 ohne Jahreszeiten.
static func first_winter_end(season_length: int) -> int:
	if season_length <= 0:
		return -1
	return 4 * season_length
