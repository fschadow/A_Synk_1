extends SceneTree
## Schnelltest gegen ECHTES Google Drive (nach der Einrichtung aus docs/drive.md).
##   godot --path asynk-rpg -s res://tests/drive_smoke.gd
## (ohne --headless, damit sich der Browser fuer die Anmeldung oeffnet)
## Prueft: Zugangsdaten da, Anmeldung per Geraete-Code, Datei anlegen + freigeben,
## verschluesselt schreiben, ohne Anmeldung nur mit API-Schluessel lesen,
## Versionsabfrage, Ueberschreiben. Die Testdatei bleibt im eigenen Drive
## (Name asynk_smoke_*.json) und kann danach geloescht werden.

var _fail := 0


func ok(cond: bool, what: String) -> void:
	print(("ok:     " if cond else "FEHLER: ") + what)
	if not cond:
		_fail += 1


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var drive = root.get_node("Drive")
	var auth: DriveAuth = drive.auth
	ok(auth.is_configured(), "Zugangsdaten eingetragen (drive_config.json / Einrichtung)")
	if not auth.is_configured():
		_end()
		return
	if not auth.is_logged_in():
		auth.login_code.connect(func(code, url):
			print("\n>>> Im Browser %s öffnen und Code %s eingeben <<<\n" % [url, code])
			OS.shell_open(url))
		auth.start_login()
		var res: Array = await auth.login_finished
		ok(res[0], "Anmeldung: " + str(res[1]))
		if not res[0]:
			_end()
			return
	var b: DriveBackend = drive.backend(drive.BACKEND_GOOGLE)
	var key := DriveGame.new_key()
	var data := DriveGame.moves_file("smoke", "smoke-dev", "Test", {}, [[0, {"type": "end_turn", "player": 0, "round": 1}]], [])
	var id: String = await b.create("asynk_smoke_%d.json" % Time.get_unix_time_from_system(), DriveGame.seal(data, key))
	ok(id != "", "Datei angelegt und freigegeben (%s) %s" % [id, b.last_error])
	if id == "":
		_end()
		return
	var v1: String = await b.version(id)
	ok(v1 != "", "Version ohne Anmeldung lesbar (%s)" % v1)
	var raw = await b.read(id)
	var back = DriveGame.unseal(raw, key)
	ok(back is Dictionary and back.get("name") == "Test", "Inhalt nur mit API-Schluessel gelesen und entschluesselt")
	ok(raw is Dictionary and not JSON.stringify(raw).contains("Test"), "Ohne Schluessel nicht lesbar")
	data["name"] = "Test2"
	var written: bool = await b.write(id, DriveGame.seal(data, key))
	ok(written, "Ueberschrieben")
	var v2: String = await b.version(id)
	# Godot 4.7.2: hier lieferte v2 != "" nach mehreren awaits ein
	# GDScriptFunctionState statt bool, daher is_empty().
	var changed: bool = not v2.is_empty() and v2 != v1
	ok(changed, "Neue Version erkannt (%s -> %s)" % [v1, v2])
	_end()


func _end() -> void:
	print("\nDrive-Schnelltest: ", "OK" if _fail == 0 else "%d Fehler" % _fail)
	quit(1 if _fail > 0 else 0)
