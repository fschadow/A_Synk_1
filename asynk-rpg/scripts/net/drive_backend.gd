class_name DriveBackend
extends RefCounted
## Speicherort fuer Drive-Spieldateien. Zwei Umsetzungen:
## - DriveRestBackend: echtes Google Drive (OAuth zum Schreiben, API-Key zum Lesen)
## - DriveLocalBackend: Ordner auf diesem Rechner (Tests, mehrere Fenster am PC)
## Alle Methoden koennen mit await aufgerufen werden. Fehlertext in last_error.

var last_error := ""


func label() -> String:
	return ""


## Bereit zum Schreiben (angemeldet)?
func can_write() -> bool:
	return false


## Neue Datei anlegen und "jeder mit Link: Leser" freigeben. Liefert ID oder "".
func create(_file_name: String, _data: Dictionary) -> String:
	return ""


## Eigene Datei ueberschreiben.
func write(_id: String, _data: Dictionary) -> bool:
	return false


## Beliebige (freigegebene) Datei lesen. Dictionary oder null.
func read(_id: String) -> Variant:
	return null


## Billige Aenderungsabfrage: Versions-Kennung oder "" bei Fehler.
func version(_id: String) -> String:
	return ""
