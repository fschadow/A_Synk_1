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
## (lueckenlos ab from), "error": "" oder Grund, "overridden": {Geraet: seq}}.
## prefer = Geraet des Hosts: hat der Host einen Zug mit derselben Nummer anders
## (er hat einen abwesenden Spieler von der KI vertreten lassen), gilt seiner und
## alle Zuege des anderen Geraets ab dieser Nummer verfallen ("overridden").
## Ohne prefer sind zwei verschiedene Zuege mit gleicher Nummer ein Fehler.
static func merge(files: Dictionary, from: int, prefer := "") -> Dictionary:
	var lists := {}
	for device in files:
		var data = files[device]
		if not data is Dictionary:
			continue
		var list := []
		for e in data.get("moves", []):
			if e is Array and e.size() >= 2 and e[1] is Dictionary:
				list.append([int(e[0]), GameRules.normalize_move(e[1])])
		list.sort_custom(func(a, b): return a[0] < b[0])
		lists[str(device)] = list
	var by_seq := {}
	if lists.has(prefer):
		for e in lists[prefer]:
			by_seq[e[0]] = [e[0], e[1], prefer]
	var overridden := {}
	for device in lists:
		if device == prefer:
			continue
		for e in lists[device]:
			var seq: int = e[0]
			if by_seq.has(seq):
				if by_seq[seq][1] == e[1]:
					continue
				if by_seq[seq][2] == prefer:
					overridden[device] = seq
					break
				return {"moves": [], "error": "Zug %d gibt es doppelt (verschiedene Geräte)." % seq, "overridden": {}}
			by_seq[seq] = [seq, e[1], device]
	var out := []
	var seq := from
	while by_seq.has(seq):
		out.append(by_seq[seq])
		seq += 1
	return {"moves": out, "error": "", "overridden": overridden}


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


## Team-Zug im Drive-Spiel: Mitglieder ziehen nacheinander (immer nur ein
## Geraet am Zug, sonst gaebe es zwei Zuege mit derselben Nummer). Dran ist das
## erste Mitglied, das seinen Teil noch nicht beendet hat.
static func drive_actor(state: GameState) -> int:
	var act := state.active_players()
	return act[0] if not act.is_empty() else state.turn_player


## Warum ein Drive-Spiel (noch) nicht starten kann ("" = kann starten).
static func start_problem(lobby: Dictionary) -> String:
	if lobby.get("players", []).size() < 2:
		return "Mindestens 2 Spieler."
	return ""


# ------------------------------------------------------------ Verschluesselung
## Jede Datei ist "jeder mit Link: Leser". Damit nur Mitspieler den Inhalt sehen,
## ist alles ausser kind/v/game/device mit AES-256 (CBC) verschluesselt. Der
## Schluessel steht nur im Einladungscode: "<Datei-ID>.<Schluessel>".

const PLAIN_FIELDS := ["kind", "v", "game", "device"]


static func new_key() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


## Einladungscode aus Datei-ID und Schluessel.
static func invite(file_id: String, key: String) -> String:
	return file_id if key == "" else "%s.%s" % [file_id, key]


## Einladungscode zerlegen: [Datei-ID, Schluessel] (alte Codes ohne Schluessel: "").
static func split_invite(code: String) -> Array:
	code = code.strip_edges()
	var i := code.rfind(".")
	if i <= 0:
		return [code, ""]
	return [code.left(i), code.substr(i + 1)]


static func seal(data: Dictionary, key: String) -> Dictionary:
	if key == "":
		return data
	var out := {}
	var secret := {}
	for k in data:
		if PLAIN_FIELDS.has(k):
			out[k] = data[k]
		else:
			secret[k] = data[k]
	var plain := JSON.stringify(secret).to_utf8_buffer()
	var pad := 16 - plain.size() % 16
	for i in pad:
		plain.append(pad)
	var iv := Crypto.new().generate_random_bytes(16)
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT, key.sha256_buffer(), iv)
	var ct := aes.update(plain)
	aes.finish()
	out["enc"] = Marshalls.raw_to_base64(iv + ct)
	return out


## Entschluesseln. Unverschluesselte Daten kommen unveraendert zurueck;
## falscher/fehlender Schluessel -> null.
static func unseal(data: Variant, key: String) -> Variant:
	if not data is Dictionary or not data.has("enc"):
		return data
	if key == "":
		return null
	var raw := Marshalls.base64_to_raw(str(data["enc"]))
	if raw.size() < 32 or raw.size() % 16 != 0:
		return null
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT, key.sha256_buffer(), raw.slice(0, 16))
	var plain := aes.update(raw.slice(16))
	aes.finish()
	var pad := plain[plain.size() - 1]
	if pad < 1 or pad > 16:
		return null
	var parsed = JSON.parse_string(plain.slice(0, plain.size() - pad).get_string_from_utf8())
	if not parsed is Dictionary:
		return null
	for k in PLAIN_FIELDS:
		if data.has(k):
			parsed[k] = data[k]
	return parsed
