class_name DriveAuth
extends Node
## Google-Anmeldung fuer das Drive-Spiel (nur Scope drive.file).
##
## - App (PC, Android): "Geraete-Anmeldung" (OAuth Device Flow). Die App zeigt
##   einen Code, man oeffnet google.com/device (auf diesem oder einem anderen
##   Geraet), gibt ihn ein und erlaubt den Zugriff. Kein Redirect, kein Plugin.
##   Danach gibt es ein Refresh-Token, die Anmeldung bleibt also bestehen.
##   Braucht eine OAuth-Client-ID vom Typ "Fernseher und Geraete mit
##   eingeschraenkter Eingabe" (client_id + client_secret).
## - Browser (Web-Export): Google Identity Services (GoogleAuthWeb), Client-ID
##   Typ "Webanwendung"; das Token gilt eine Stunde.
##
## Zugangsdaten: res://drive_config.json (beim Export mitgeliefert), darf durch
## user://drive_config.json ueberschrieben werden. Siehe docs/drive.md.

signal login_code(user_code: String, url: String)
signal login_finished(ok: bool, message: String)

const SCOPE := "https://www.googleapis.com/auth/drive.file"
## Tests: ASYNK_GOOGLE_OAUTH = nachgebauter Server.
static var OAUTH := OS.get_environment("ASYNK_GOOGLE_OAUTH") if OS.get_environment("ASYNK_GOOGLE_OAUTH") != "" else "https://oauth2.googleapis.com"
static var DEVICE_URL := OAUTH + "/device/code"
static var TOKEN_URL := OAUTH + "/token"
const CONFIG_RES := "res://drive_config.json"
const CONFIG_USER := "user://drive_config.json"
## Datei fuer das Refresh-Token (Tests: eine je Prozess).
var tokens_path := "user://drive_auth.cfg"

var config := {"api_key": "", "client_id": "", "client_secret": "", "web_client_id": ""}
var _access := ""
var _expires_ms := 0
var _refresh := ""
var _polling := false
var _web: GoogleAuthWeb


func _ready() -> void:
	load_config()
	var cfg := ConfigFile.new()
	if cfg.load(tokens_path) == OK:
		_refresh = str(cfg.get_value("google", "refresh_token", ""))


## Andere Token-Datei benutzen (Tests: eine je Prozess) und neu einlesen.
func use_tokens(path: String) -> void:
	tokens_path = path
	_access = ""
	_refresh = ""
	var cfg := ConfigFile.new()
	if cfg.load(tokens_path) == OK:
		_refresh = str(cfg.get_value("google", "refresh_token", ""))


func load_config() -> void:
	for path in [CONFIG_RES, CONFIG_USER]:
		if FileAccess.file_exists(path):
			var d = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary:
				for k in config:
					if str(d.get(k, "")) != "":
						config[k] = str(d[k])


## Eigene Zugangsdaten speichern (Einstellungsfeld im Drive-Menue).
func save_user_config(values: Dictionary) -> void:
	for k in config:
		if values.has(k):
			config[k] = str(values[k]).strip_edges()
	var f := FileAccess.open(CONFIG_USER, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(config, "\t"))


## Sind API-Key und passende Client-ID eingetragen?
func is_configured() -> bool:
	if config["api_key"] == "":
		return false
	if OS.has_feature("web"):
		return config["web_client_id"] != ""
	return config["client_id"] != "" and config["client_secret"] != ""


func is_logged_in() -> bool:
	return _refresh != "" or (_access != "" and Time.get_ticks_msec() < _expires_ms)


func logout() -> void:
	_access = ""
	_refresh = ""
	_expires_ms = 0
	_polling = false
	_store_refresh()


## Anmeldung starten. App: login_code kommt mit Code + Adresse, dann
## login_finished. Browser: Google-Knopf wird eingeblendet.
func start_login() -> void:
	if not is_configured():
		login_finished.emit(false, "Google-Zugangsdaten fehlen (siehe Einrichtung).")
		return
	if OS.has_feature("web"):
		_web_login()
		return
	var res := await _post(DEVICE_URL, {"client_id": config["client_id"], "scope": SCOPE})
	if not res["ok"]:
		login_finished.emit(false, "Anmeldung nicht möglich: " + _error_text(res))
		return
	var d: Dictionary = res["data"]
	var url := str(d.get("verification_url", d.get("verification_uri", "https://www.google.com/device")))
	login_code.emit(str(d.get("user_code", "")), url)
	_poll_device(str(d.get("device_code", "")), maxi(1, int(d.get("interval", 5))), int(d.get("expires_in", 900)))


func cancel_login() -> void:
	_polling = false


func _poll_device(device_code: String, interval: int, expires_in: int) -> void:
	_polling = true
	var end := Time.get_ticks_msec() + expires_in * 1000
	while _polling and Time.get_ticks_msec() < end:
		await get_tree().create_timer(interval).timeout
		if not _polling:
			return
		var res := await _post(TOKEN_URL, {"client_id": config["client_id"], "client_secret": config["client_secret"],
			"device_code": device_code, "grant_type": "urn:ietf:params:oauth:grant-type:device_code"})
		var err := str(res["data"].get("error", "")) if res["data"] is Dictionary else ""
		if res["ok"]:
			_take_tokens(res["data"])
			_polling = false
			login_finished.emit(true, "Mit Google verbunden.")
			return
		if err == "authorization_pending":
			continue
		if err == "slow_down":
			interval += 5
			continue
		_polling = false
		login_finished.emit(false, "Anmeldung abgebrochen: " + _error_text(res))
		return
	if _polling:
		_polling = false
		login_finished.emit(false, "Der Code ist abgelaufen. Bitte neu anmelden.")


## Gueltiges Access-Token (frischt bei Bedarf auf). "" = nicht angemeldet.
func token() -> String:
	if _access != "" and Time.get_ticks_msec() < _expires_ms - 60000:
		return _access
	if _refresh == "":
		return ""
	var res := await _post(TOKEN_URL, {"client_id": config["client_id"], "client_secret": config["client_secret"],
		"refresh_token": _refresh, "grant_type": "refresh_token"})
	if not res["ok"]:
		if res["data"] is Dictionary and str(res["data"].get("error", "")) == "invalid_grant":
			logout()  # Zugriff wurde widerrufen
		return ""
	_take_tokens(res["data"])
	return _access


func _take_tokens(d: Dictionary) -> void:
	_access = str(d.get("access_token", ""))
	_expires_ms = Time.get_ticks_msec() + int(d.get("expires_in", 3600)) * 1000
	if str(d.get("refresh_token", "")) != "":
		_refresh = str(d["refresh_token"])
		_store_refresh()


func _store_refresh() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("google", "refresh_token", _refresh)
	cfg.save(tokens_path)


func _web_login() -> void:
	if _web == null:
		_web = GoogleAuthWeb.new()
		add_child(_web)
		_web.token_received.connect(func(t: String):
			_access = t
			_expires_ms = Time.get_ticks_msec() + 3500 * 1000
			login_finished.emit(true, "Mit Google verbunden."))
		_web.auth_failed.connect(func(r: String): login_finished.emit(false, "Anmeldung fehlgeschlagen: " + r))
	_web.show_login_button(config["web_client_id"])


func _post(url: String, fields: Dictionary) -> Dictionary:
	var parts := []
	for k in fields:
		parts.append("%s=%s" % [k, str(fields[k]).uri_encode()])
	var http := HTTPRequest.new()
	add_child(http)
	var err := http.request(url, ["Content-Type: application/x-www-form-urlencoded"], HTTPClient.METHOD_POST, "&".join(parts))
	if err != OK:
		http.queue_free()
		return {"ok": false, "code": -1, "data": {}, "text": "Keine Verbindung"}
	var r: Array = await http.request_completed
	http.queue_free()
	var text := (r[3] as PackedByteArray).get_string_from_utf8()
	var data = JSON.parse_string(text) if text != "" else {}
	if not data is Dictionary:
		data = {}
	return {"ok": int(r[1]) >= 200 and int(r[1]) < 300, "code": int(r[1]), "data": data, "text": text}


static func _error_text(res: Dictionary) -> String:
	var d = res.get("data", {})
	if d is Dictionary and d.has("error"):
		return str(d.get("error_description", d["error"]))
	return "Fehler %d" % int(res.get("code", -1))
