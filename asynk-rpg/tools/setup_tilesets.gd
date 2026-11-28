extends SceneTree
## Traegt die generierten Atlanten in die Tilesets ein:
##   Gelaende (tile_set_Teraing.tres): 10 = Wasser, 11 = Fluss, 12 = Land
##   Objekte links/rechts (tile_set_OL/OR.tres): 5 = Natur-Objekte (Zeile 0 bzw. 1)
## Einmal ausfuehren, nachdem neue Kacheln dazugekommen sind:
##   godot --headless --path asynk-rpg -s res://tools/setup_tilesets.gd
## Beim Speichern im Headless-Modus gehen die uid-Angaben verloren; das Skript
## setzt sie danach wieder ein, damit Szenen die Dateien weiter finden.

const TERRAIN := "res://Ressurses/tile_set_Teraing.tres"
const OBJ_LEFT := "res://Ressurses/tile_set_OL.tres"
const OBJ_RIGHT := "res://Ressurses/tile_set_OR.tres"
const NATURE := "res://assets/tiles/Objekte-Natur.png"


func _initialize() -> void:
	_setup(TERRAIN, [
		[10, "res://assets/tiles/Tiles-Wasser.png", range(Terrain.WATER_ROWS.size()), 5, 0],
		[11, "res://assets/tiles/Tiles-Fluss.png", range(6), 5, 0],
		[12, "res://assets/tiles/Tiles-Land.png", range(Terrain.LAND_ROWS.size()), 5, 0],
	])
	_setup(OBJ_LEFT, [[5, NATURE, [0], 4, 22]])
	_setup(OBJ_RIGHT, [[5, NATURE, [1], 4, 22]])
	quit()


## sources: [[id, Textur, Zeilen, Spalten, y_sort_origin]]
func _setup(path: String, sources: Array) -> void:
	var original := FileAccess.get_file_as_string(path)
	var ts: TileSet = load(path)
	for s in sources:
		var id: int = s[0]
		if ts.has_source(id):
			ts.remove_source(id)
		var src := TileSetAtlasSource.new()
		src.texture = load(s[1])
		src.texture_region_size = Vector2i(256, 256)
		var img := src.texture.get_image()
		for row in s[2]:
			for col in s[3]:
				# Nur Kacheln anlegen, auf denen etwas gemalt ist.
				var used := false
				for py in range(8, 256, 8):
					for px in range(8, 256, 8):
						if img.get_pixel(col * 256 + px, row * 256 + py).a > 0.3:
							used = true
				if used:
					src.create_tile(Vector2i(col, row))
					src.get_tile_data(Vector2i(col, row), 0).y_sort_origin = s[4]
		ts.add_source(src, id)
		print("%s: Quelle %d mit %d Kacheln" % [path.get_file(), id, src.get_tiles_count()])
	ResourceSaver.save(ts, path)
	_restore_uids(path, original)


func _restore_uids(path: String, original: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	var re := RegEx.create_from_string('uid="(uid://[a-z0-9]+)"')
	var header := original.get_slice("\n", 0)
	var m := re.search(header)
	if m and not text.get_slice("\n", 0).contains("uid="):
		text = text.replace(text.get_slice("\n", 0), text.get_slice("\n", 0).trim_suffix("]") + ' uid="%s"]' % m.get_string(1))
	var lines := text.split("\n")
	var path_re := RegEx.create_from_string('path="([^"]+)"')
	for i in lines.size():
		var line: String = lines[i]
		if line.begins_with("[ext_resource") and not line.contains("uid="):
			var pm := path_re.search(line)
			if pm:
				var import_text := FileAccess.get_file_as_string(pm.get_string(1) + ".import")
				var um := re.search(import_text)
				if um:
					lines[i] = line.replace(" path=", ' uid="%s" path=' % um.get_string(1))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join(lines))
	print("uids wiederhergestellt: ", path.get_file())
