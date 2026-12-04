class_name DriveLocalBackend
extends DriveBackend
## Drive-Ersatz: jede "Datei" ist <ordner>/<id>.json. Mehrere Spielfenster auf
## demselben Rechner teilen sich den Ordner und koennen so asynchron
## gegeneinander spielen (Testmodus ohne Google-Konto).

var folder := "user://drive_local"


func _init(dir := "") -> void:
	if dir != "":
		folder = dir
	elif OS.get_environment("ASYNK_DRIVE_DIR") != "":
		folder = OS.get_environment("ASYNK_DRIVE_DIR")


func label() -> String:
	return "Lokaler Testordner"


func can_write() -> bool:
	return true


func _path(id: String) -> String:
	return folder.path_join(id.validate_filename() + ".json")


func create(_file_name: String, data: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var id := "L" + Crypto.new().generate_random_bytes(12).hex_encode()
	return id if write(id, data) else ""


func write(id: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(folder)
	var f := FileAccess.open(_path(id), FileAccess.WRITE)
	if f == null:
		last_error = "Datei nicht schreibbar (%s)" % _path(id)
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return true


func read(id: String) -> Variant:
	if id.strip_edges() == "" or not FileAccess.file_exists(_path(id)):
		last_error = "Datei nicht gefunden."
		return null
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(_path(id)))
	if not parsed is Dictionary:
		last_error = "Datei kaputt."
		return null
	return parsed


func version(id: String) -> String:
	if not FileAccess.file_exists(_path(id)):
		last_error = "Datei nicht gefunden."
		return ""
	return FileAccess.get_md5(_path(id))
