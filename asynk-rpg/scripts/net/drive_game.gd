class_name DriveGame
extends RefCounted
## Reine Daten-Logik des asynchronen Drive-Spiels (ohne Netz, testbar).
##
## Ein Drive-Spiel besteht aus einer Datei pro Geraet. Jedes Geraet schreibt
## nur SEINE Datei (Scope drive.file), alle anderen lesen sie oeffentlich.
## - Spieldatei des Hosts (kind "asynk-game"): Lobby, Datei-IDs aller Geraete,
##   Startstand und die Zuege des Hosts. Ihre ID ist der Einladungscode.
## - Zugdatei eines Mitspielers (kind "asynk-moves"): Name, Charakter und
##   seine Zuege. Ihre ID ist der Antwortcode, den der Host eintraegt.
## Jeder Zug hat eine fortlaufende Nummer (seq = wie viele Zuege seit dem
## Startstand schon ausgefuehrt waren). Weil immer nur ein Geraet am Zug ist,
## gibt es keine Konflikte: alle Dateien zusammen ergeben eine lueckenlose
## Zugfolge, die jedes Geraet mit GameRules nachspielt.
## "check" = [seq, Pruefsumme des Stands nach seq Zuegen] erkennt Abweichungen.
## KI-Zuege macht das Geraet, dessen Zug direkt davor kam (bzw. der Host am Anfang),
## und schreibt sie in seine eigene Datei.

const FORMAT := 1
const KIND_GAME := "asynk-game"
const KIND_MOVES := "asynk-moves"


## Spieldatei des Hosts.
static func game_file(game_id: String, device: String, host_name: String, lobby: Dictionary,
		files: Dictionary, start: Variant, moves: Array, check: Array) -> Dictionary:
	return {"kind": KIND_GAME, "v": FORMAT, "game": game_id, "device": device, "name": host_name,
		"lobby": public_lobby(lobby), "files": files.duplicate(), "start": start,
		"moves": moves.duplicate(true), "check": check.duplicate()}


## Zugdatei eines Mitspielers.
static func moves_file(game_id: String, device: String, player_name: String, character: Dictionary,
		moves: Array, check: Array) -> Dictionary:
	return {"kind": KIND_MOVES, "v": FORMAT, "game": game_id, "device": device, "name": player_name,
		"char": character.duplicate(true), "moves": moves.duplicate(true), "check": check.duplicate()}


## Lobby ohne geraetebezogene Felder (peer/connected sind auf jedem Geraet anders).
static func public_lobby(lobby: Dictionary) -> Dictionary:
	var l := lobby.duplicate(true)
	l.erase("drive")
	for p in l.get("players", []):
		p.erase("peer")
		p.erase("connected")
	return l


## Lobby aus der Spieldatei fuer DIESES Geraet: eigene Spieler peer 1, fremde 2.
static func local_lobby(game: Dictionary, my_device: String) -> Dictionary:
	var l: Dictionary = game.get("lobby", {}).duplicate(true)
	for p in l.get("players", []):
		var mine: bool = str(p.get("device", "")) == my_device and not bool(p.get("ai", false))
		p["peer"] = 1 if mine else (0 if bool(p.get("ai", false)) else 2)
		p["connected"] = true
	l["lan"] = false
	return l


## Prueft, ob data eine gueltige Datei dieser Art ist ("" = ok, sonst Grund).
static func check_file(data: Variant, kind: String, game_id := "") -> String:
	if not data is Dictionary:
		return "Datei nicht lesbar."
	if str(data.get("kind", "")) != kind:
		return "Das ist kein Einladungscode." if kind == KIND_GAME else "Das ist kein Antwortcode."
	if int(data.get("v", 0)) > FORMAT:
		return "Die Datei stammt aus einer neueren Spielversion."
	if game_id != "" and str(data.get("game", "")) != game_id:
		return "Der Code gehört zu einem anderen Spiel."
	return ""


## Eintrag fuer die Zugliste: [seq, Zug].
static func entry(seq: int, move: Dictionary) -> Array:
	return [seq, GameRules.normalize_move(move)]


## Alle Zuege ab seq `from` in Reihenfolge, aus allen Dateien zusammengesetzt.
## files = {Geraet: Dateiinhalt}. Ergebnis: {"moves": [[seq, Zug, Geraet], ...]
## (lueckenlos ab from), "error": "" oder Grund (zwei verschiedene Zuege mit
## derselben Nummer)}.
static func merge(files: Dictionary, from: int) -> Dictionary:
	var by_seq := {}
	for device in files:
		var data = files[device]
		if not data is Dictionary:
			continue
		for e in data.get("moves", []):
			if not e is Array or e.size() < 2 or not e[1] is Dictionary:
				continue
			var seq := int(e[0])
			if seq < from:
				continue
			var m := GameRules.normalize_move(e[1])
			if by_seq.has(seq):
				if by_seq[seq][1] != m:
					return {"moves": [], "error": "Zug %d gibt es doppelt (verschiedene Geräte)." % seq}
				continue
			by_seq[seq] = [seq, m, str(device)]
	var out := []
	var seq := from
	while by_seq.has(seq):
		out.append(by_seq[seq])
		seq += 1
	return {"moves": out, "error": ""}


## Pruefsummen aller Dateien: {seq: [Pruefsumme, Geraet]}.
static func checks(files: Dictionary) -> Dictionary:
	var out := {}
	for device in files:
		var data = files[device]
		if data is Dictionary:
			var c = data.get("check", [])
			if c is Array and c.size() >= 2:
				out[int(c[0])] = [str(c[1]), str(device)]
	return out


## Pruefsumme eines Spielstands (gleich auf allen Geraeten, wenn alle gleich nachgespielt haben).
## Normalisiert wie nach Speichern+Laden (Zahlen als JSON, Standardfelder) und
## ohne Zughistorie (die enthaelt nur Anzeige-Zusaetze wie "got"), Schluessel sortiert.
static func state_hash(state: GameState) -> String:
	var d := GameState.from_json(JSON.stringify(state.to_dict())).to_dict()
	d.erase("history")
	return JSON.stringify(d, "", true).sha256_text().left(16)


## Darf dieses Geraet die KI ziehen lassen? Ja, wenn der letzte Zug von hier
## kam (es hat den Zug an die KI weitergegeben) oder am Anfang als Host.
static func runs_ai(last_device: String, my_device: String, applied: int, is_host: bool) -> bool:
	if applied == 0 or last_device == "":
		return is_host
	return last_device == my_device


## Warum ein Drive-Spiel (noch) nicht starten kann ("" = kann starten).
static func start_problem(lobby: Dictionary) -> String:
	for p in lobby.get("players", []):
		if str(p.get("team", "")) != "":
			return "Teams gibt es im Drive-Spiel noch nicht."
	if lobby.get("players", []).size() < 2:
		return "Mindestens 2 Spieler."
	return ""
