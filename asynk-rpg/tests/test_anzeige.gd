extends SceneTree
## Tests fuer Piktogramm-Zuordnung und Anzeige-Modus. Ausfuehren mit:
##   godot --headless --path asynk-rpg -s res://tests/test_anzeige.gd

var _failures := 0
var _checks := 0


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)


func _initialize() -> void:
	# Jede Spiel-ID hat ein Bild.
	for id in ResourceConfig.ITEM_NAMES:
		_check(Icons.has(Icons.item(id)), "Rohstoff " + id)
	for id in Buildings.DATA:
		_check(Icons.has(Icons.building(id)), "Gebaeude " + id)
	for id in Crafting.DATA:
		_check(Icons.has(Icons.craft(id)), "Werkzeug " + id)
	for id in Equipment.DATA:
		_check(Icons.has(Icons.craft(id)), "Ausruestung " + id)
	for id in Vehicles.DATA:
		_check(Icons.has(Icons.vehicle(id)), "Fahrzeug " + id)
	for id in Combat.DATA:
		_check(Icons.has(Icons.enemy(id)), "Gegner " + id)
	for id in Projects.DATA:
		_check(Icons.has(Icons.project(id)), "Projekt " + id)
	for id in Weather.NAMES:
		_check(Icons.has(Icons.weather(id)), "Wetter " + id)
	for id in Terrain.NAMES:
		_check(Icons.has(Icons.terrain(id)), "Gelaende " + id)
	for id in Sites.NAMES:
		_check(Icons.has(Icons.place(id)), "Ort " + id)
	for id in TileInfo.KIND_NAMES:
		_check(Icons.has(Icons.place(id)), "Feldobjekt " + id)
	for a in Icons.ACTIONS:
		_check(Icons.has(Icons.ACTIONS[a]), "Aktion " + a)
	for a in Icons.ATTRIBUTES:
		_check(Icons.has(Icons.attribute(a)), "Attribut " + a)
	# Modus und Bausteine.
	var an := root.get_node("Anzeige")
	_check(an.mode == an.BILD, "Standard ist Bild")
	var b := Button.new()
	an.apply(b, Icons.item("obst"), "Obst")
	_check(b.icon != null and b.text == "" and b.tooltip_text == "Obst", "Knopf im Bildmodus")
	an.mode = an.TEXT
	an.changed.emit()
	_check(b.icon == null and b.text == "Obst", "Knopf im Textmodus")
	an.mode = an.BEIDES
	an.changed.emit()
	_check(b.icon != null and b.text == "Obst", "Knopf mit Bild und Text")
	an.mode = an.BILD
	var row: HBoxContainer = an.count(Icons.item("obst"), 5, "Obst")
	_check(row.get_child_count() == 5, "5 Aepfel = 5 Bilder")
	row = an.count(Icons.item("obst"), 14, "Obst")
	_check(row.get_child_count() == an.MAX_ICONS + 1, "ab 11: 10 Bilder plus Zahl")
	row = an.count(Icons.item("obst"), 0, "Obst")
	_check(row.get_child_count() == 0, "0 = leer")
	an.mode = an.TEXT
	row = an.count(Icons.item("obst"), 5, "Obst")
	_check(row.get_child_count() == 1 and row.get_child(0) is Label, "Textmodus: Beschriftung")
	an.mode = an.BILD
	b.free()
	Icons._cache.clear()
	print("%d Checks, %d Fehler" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
