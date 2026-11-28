class_name WebServer
extends RefCounted
## Kleiner HTTP-Server fuer die Browser-Version im LAN: liefert die
## Web-Export-Dateien (index.html, .js, .wasm, .pck …) aus einem Ordner aus.
## Mit TLSOptions laeuft er als HTTPS-Server (Browser starten Godot-Seiten
## nur in einem "sicheren Kontext"). Laeuft in einem eigenen Thread, damit grosse Dateien das Spiel nicht
## anhalten. Nur GET, nur Dateien direkt im Ordner (keine Unterordner, kein "..").

const CHUNK := 65536
const TYPES := {
	"html": "text/html; charset=utf-8", "js": "application/javascript", "wasm": "application/wasm",
	"pck": "application/octet-stream", "png": "image/png", "svg": "image/svg+xml",
	"ico": "image/x-icon", "json": "application/json", "webmanifest": "application/manifest+json",
}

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
	while _is_running():
		if _server.is_connection_available():
			var tcp := _server.take_connection()
			if tcp:
				var conn: Variant = _wrap(tcp)
				if conn:
					_handle(conn)
		else:
			OS.delay_msec(10)


## Bei HTTPS die TCP-Verbindung in TLS einpacken (Handshake abwarten). null = Fehler.
func _wrap(tcp: StreamPeerTCP) -> Variant:
	tcp.set_no_delay(true)
	if _tls == null:
		return tcp
	var tls := StreamPeerTLS.new()
	if tls.accept_stream(tcp, _tls) != OK:
		tcp.disconnect_from_host()
		return null
	var deadline := Time.get_ticks_msec() + 5000
	while tls.get_status() == StreamPeerTLS.STATUS_HANDSHAKING and Time.get_ticks_msec() < deadline:
		tls.poll()
		OS.delay_msec(2)
	if tls.get_status() != StreamPeerTLS.STATUS_CONNECTED:
		# z. B. Zertifikat noch nicht bestaetigt oder http:// statt https://
		tls.disconnect_from_host()
		tcp.disconnect_from_host()
		return null
	return tls


static func _connected(conn) -> bool:
	if conn is StreamPeerTLS:
		return conn.get_status() == StreamPeerTLS.STATUS_CONNECTED
	return conn.get_status() == StreamPeerTCP.STATUS_CONNECTED


func _handle(conn) -> void:  # StreamPeerTCP oder StreamPeerTLS
	var request := ""
	var deadline := Time.get_ticks_msec() + 3000
	while not request.contains("\r\n\r\n") and Time.get_ticks_msec() < deadline:
		conn.poll()
		if not _connected(conn):
			return
		var n: int = conn.get_available_bytes()
		if n > 0:
			request += conn.get_utf8_string(n)
		else:
			OS.delay_msec(2)
	var first := request.get_slice("\r\n", 0).split(" ")
	if first.size() < 2 or first[0] != "GET":
		_reply(conn, 405, "text/plain", "Nur GET".to_utf8_buffer())
		return
	var name := first[1].get_slice("?", 0).trim_prefix("/").uri_decode()
	if name == "":
		name = "index.html"
	if name.contains("/") or name.contains("\\") or name.contains(".."):
		_reply(conn, 404, "text/plain", "Nicht gefunden".to_utf8_buffer())
		return
	var path := root.path_join(name)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_reply(conn, 404, "text/plain", "Nicht gefunden".to_utf8_buffer())
		return
	var size := f.get_length()
	var type: String = TYPES.get(name.get_extension().to_lower(), "application/octet-stream")
	conn.put_data(_header(200, type, size).to_utf8_buffer())
	while f.get_position() < size and _connected(conn):
		conn.put_data(f.get_buffer(CHUNK))
	f.close()
	conn.disconnect_from_host()


func _reply(conn, code: int, type: String, body: PackedByteArray) -> void:
	conn.put_data(_header(code, type, body.size()).to_utf8_buffer())
	conn.put_data(body)
	conn.disconnect_from_host()


static func _header(code: int, type: String, size: int) -> String:
	var text: String = {200: "OK", 404: "Not Found", 405: "Method Not Allowed"}.get(code, "OK")
	return "HTTP/1.1 %d %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n" % [code, text, type, size]
