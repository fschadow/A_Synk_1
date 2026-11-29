class_name WebServer
extends RefCounted
## Kleiner HTTP-Server fuer die Browser-Version im LAN: liefert die
## Web-Export-Dateien (index.html, .js, .wasm, .pck …) aus einem Ordner aus.
## Mit TLSOptions laeuft er als HTTPS-Server (Browser starten Godot-Seiten
## nur in einem "sicheren Kontext"). Laeuft in einem eigenen Thread, damit grosse
## Dateien das Spiel nicht anhalten. Nur GET, nur Dateien direkt im Ordner
## (keine Unterordner, kein "..").
##
## Der Thread arbeitet alle offenen Verbindungen reihum ab (Handshake ->
## Anfrage lesen -> in Stuecken senden), damit ein langsamer Browser oder ein
## haengender TLS-Handshake die anderen nicht blockiert. Jede Verbindung hat
## eine eigene Frist.

const CHUNK := 65536
## Hoechstens so viele Verbindungen gleichzeitig (Browser oeffnen mehrere).
const MAX_CONNECTIONS := 16
## Frist fuer Handshake + Anfrage bzw. fuer Funkstille beim Senden (ms).
const TIMEOUT_MS := 8000
const TYPES := {
	"html": "text/html; charset=utf-8", "js": "application/javascript", "wasm": "application/wasm",
	"pck": "application/octet-stream", "png": "image/png", "svg": "image/svg+xml",
	"ico": "image/x-icon", "json": "application/json", "webmanifest": "application/manifest+json",
}

enum Phase {HANDSHAKE, REQUEST, SEND, FLUSH}

var port := 0
var root := ""
var _server: TCPServer
var _tls: TLSOptions
var _thread: Thread
var _running := false
var _mutex := Mutex.new()


## Startet den Server auf dem ersten freien Port ab first_port. "" = ok.
func start(folder: String, first_port: int, tls: TLSOptions = null) -> String:
	stop()
	_tls = tls
	if not FileAccess.file_exists(folder.path_join("index.html")):
		return "Keine Browser-Version gefunden (%s)" % folder
	root = folder
	_server = TCPServer.new()
	for p in range(first_port, first_port + 10):
		if _server.listen(p) == OK:
			port = p
			_running = true
			_thread = Thread.new()
			_thread.start(_loop)
			return ""
	_server = null
	return "Kein freier Port für den Webserver"


## Haelt den Server an. Der Thread beendet sich beim naechsten Durchlauf
## (spaetestens nach einem Chunk) und schliesst alle Verbindungen selbst.
func stop() -> void:
	if _thread:
		_mutex.lock()
		_running = false
		_mutex.unlock()
		_thread.wait_to_finish()
		_thread = null
	if _server:
		_server.stop()
	_server = null
	port = 0


func is_running() -> bool:
	return _server != null


func _is_running() -> bool:
	_mutex.lock()
	var r := _running
	_mutex.unlock()
	return r


func _loop() -> void:
	var conns: Array[Dictionary] = []
	while _is_running():
		while _server.is_connection_available() and conns.size() < MAX_CONNECTIONS:
			var c := _accept(_server.take_connection())
			if not c.is_empty():
				conns.append(c)
		var busy := false
		for c in conns.duplicate():
			if not _is_running():
				break
			if _step(c):
				busy = true
			if c["done"]:
				_close(c)
				conns.erase(c)
		if not busy:
			OS.delay_msec(5)
	for c in conns:
		_close(c)


## Neue Verbindung: bei HTTPS in TLS einpacken. {} = Fehler.
func _accept(tcp: StreamPeerTCP) -> Dictionary:
	if tcp == null:
		return {}
	tcp.set_no_delay(true)
	var c := {"tcp": tcp, "conn": tcp, "phase": Phase.REQUEST, "request": "", "file": null,
		"out": PackedByteArray(), "deadline": Time.get_ticks_msec() + TIMEOUT_MS, "done": false}
	if _tls:
		var tls := StreamPeerTLS.new()
		if tls.accept_stream(tcp, _tls) != OK:
			tcp.disconnect_from_host()
			return {}
		c["conn"] = tls
		c["phase"] = Phase.HANDSHAKE
	return c


## Ein Arbeitsschritt fuer eine Verbindung. true = es ist etwas passiert.
func _step(c: Dictionary) -> bool:
	var conn = c["conn"]  # StreamPeerTCP oder StreamPeerTLS
	conn.poll()
	if Time.get_ticks_msec() > int(c["deadline"]):
		c["done"] = true
		return false
	match c["phase"]:
		Phase.HANDSHAKE:
			var st: int = conn.get_status()
			if st == StreamPeerTLS.STATUS_CONNECTED:
				c["phase"] = Phase.REQUEST
				return true
			if st != StreamPeerTLS.STATUS_HANDSHAKING:
				# z. B. Zertifikat noch nicht bestaetigt oder http:// statt https://
				c["done"] = true
			return false
		Phase.REQUEST:
			if not _connected(conn):
				c["done"] = true
				return false
			var n: int = conn.get_available_bytes()
			if n <= 0:
				return false
			c["request"] += conn.get_utf8_string(n)
			if c["request"].contains("\r\n\r\n"):
				_answer(c)
			elif c["request"].length() > 16384:
				c["done"] = true
			return true
		Phase.SEND, Phase.FLUSH:
			return _send(c)
	return false


## Anfrage auswerten und Antwort vorbereiten.
func _answer(c: Dictionary) -> void:
	var first: PackedStringArray = c["request"].get_slice("\r\n", 0).split(" ")
	if first.size() < 2 or first[0] != "GET":
		_reply(c, 405, "text/plain", "Nur GET".to_utf8_buffer())
		return
	var name := first[1].get_slice("?", 0).trim_prefix("/").uri_decode()
	if name == "":
		name = "index.html"
	if name.contains("/") or name.contains("\\") or name.contains(".."):
		_reply(c, 404, "text/plain", "Nicht gefunden".to_utf8_buffer())
		return
	var f := FileAccess.open(root.path_join(name), FileAccess.READ)
	if f == null:
		_reply(c, 404, "text/plain", "Nicht gefunden".to_utf8_buffer())
		return
	var type: String = TYPES.get(name.get_extension().to_lower(), "application/octet-stream")
	c["out"] = _header(200, type, f.get_length()).to_utf8_buffer()
	c["file"] = f
	c["phase"] = Phase.SEND


func _reply(c: Dictionary, code: int, type: String, body: PackedByteArray) -> void:
	var out := _header(code, type, body.size()).to_utf8_buffer()
	out.append_array(body)
	c["out"] = out
	c["phase"] = Phase.SEND


## Sendet den naechsten Teil. Was nicht angenommen wurde, bleibt in "out".
func _send(c: Dictionary) -> bool:
	var conn = c["conn"]
	if not _connected(conn):
		c["done"] = true
		return false
	var f: FileAccess = c["file"]
	if c["out"].is_empty() and f and f.get_position() < f.get_length():
		c["out"] = f.get_buffer(CHUNK)
	if c["out"].is_empty():
		# Alles uebergeben: noch kurz pollen, damit TLS/TCP die letzten Bytes
		# wirklich rausschickt, dann schliessen.
		if c["phase"] == Phase.SEND:
			c["phase"] = Phase.FLUSH
			c["deadline"] = Time.get_ticks_msec() + 200
		return false
	var res: Array = conn.put_partial_data(c["out"])
	if res[0] != OK:
		c["done"] = true
		return false
	var sent: int = res[1]
	if sent <= 0:
		return false
	c["out"] = c["out"].slice(sent)
	c["deadline"] = Time.get_ticks_msec() + TIMEOUT_MS
	return true


func _close(c: Dictionary) -> void:
	if c["file"]:
		c["file"].close()
		c["file"] = null
	if c["conn"] is StreamPeerTLS:
		c["conn"].disconnect_from_stream()
	else:
		c["conn"].disconnect_from_host()
	if c["conn"] != c["tcp"]:
		c["tcp"].disconnect_from_host()


static func _connected(conn) -> bool:
	if conn is StreamPeerTLS:
		return conn.get_status() == StreamPeerTLS.STATUS_CONNECTED
	return conn.get_status() == StreamPeerTCP.STATUS_CONNECTED


static func _header(code: int, type: String, size: int) -> String:
	var text: String = {200: "OK", 404: "Not Found", 405: "Method Not Allowed"}.get(code, "OK")
	return "HTTP/1.1 %d %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n" % [code, text, type, size]
