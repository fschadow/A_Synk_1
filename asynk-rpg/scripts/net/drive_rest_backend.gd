class_name DriveRestBackend
extends DriveBackend
## Echtes Google Drive: Schreiben mit OAuth-Token (drive.file), Lesen fremder
## Dateien nur mit API-Key, weil jede Spieldatei "jeder mit Link: Leser" ist
## (siehe docs/drive-poc.md).

var _client: DriveClient
var _auth: DriveAuth


func _init(client: DriveClient, auth: DriveAuth) -> void:
	_client = client
	_auth = auth


func label() -> String:
	return "Google Drive"


func can_write() -> bool:
	return _auth.is_logged_in()


func _ready_to_write() -> bool:
	var t: String = await _auth.token()
	if t == "":
		last_error = "Nicht bei Google angemeldet."
		return false
	_client.access_token = t
	return true


func create(file_name: String, data: Dictionary) -> String:
	if not await _ready_to_write():
		return ""
	var id: String = await _client.create_json_file(file_name, data)
	if id == "":
		last_error = "Datei konnte nicht angelegt werden."
		return ""
	if not await _client.share_anyone_with_link(id):
		last_error = "Datei konnte nicht freigegeben werden (Firmen-/Schulkonto?)."
		return ""
	return id


func write(id: String, data: Dictionary) -> bool:
	if not await _ready_to_write():
		return false
	var ok: bool = await _client.update_json_file(id, data)
	if not ok:
		last_error = "Hochladen fehlgeschlagen."
	return ok


func read(id: String) -> Variant:
	_client.api_key = _auth.config["api_key"]
	var t := ""
	if _auth.is_logged_in():
		t = await _auth.token()
	_client.access_token = t
	var d = await _client.read_public_json(id.strip_edges())
	if not d is Dictionary:
		last_error = "Datei nicht gefunden oder nicht freigegeben."
		return null
	return d


func version(id: String) -> String:
	_client.api_key = _auth.config["api_key"]
	var d = await _client.get_public_version(id)
	if not d is Dictionary:
		last_error = "Google Drive antwortet nicht (Netz oder Freigabe)."
		return ""
	return str(d.get("version", ""))
