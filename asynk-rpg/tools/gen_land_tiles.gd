extends SceneTree
## Erzeugt Land-Tiles und Natur-Objekte im gemalten Stil (zum Uebermalen):
##   assets/tiles/Tiles-Land.png      Zeilen = Terrain.LAND_ROWS (Wald, dichter Wald,
##                                    Huegel, Gebirge, Sumpf, Wueste, Tundra),
##                                    Spalten 0-3 = Fruehling..Winter, 4 = gefroren (Sumpf)
##   assets/tiles/Objekte-Natur.png   Zeile 0 = links im Feld, Zeile 1 = rechts im Feld;
##                                    Spalten: 0 Erz, 1 Kristall, 2 Kraeuter, 3 Schilf,
##                                    4 Zelt (Lager, nur Zeile 0, mittig)
##   godot --headless --path asynk-rpg -s res://tools/gen_land_tiles.gd

const CELL := 256
const CX := 128.0
const CY := 129.0
const SPILL := 22.0

var _noise := FastNoiseLite.new()
var _fine := FastNoiseLite.new()
var _edge := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_noise.seed = 2024
	_noise.frequency = 0.012
	_noise.fractal_octaves = 3
	_fine.seed = 99
	_fine.frequency = 0.09
	_edge.seed = 31
	_edge.frequency = 0.05
	var land := Image.create(CELL * 8, CELL * 8, false, Image.FORMAT_RGBA8)
	land.fill(Color(0, 0, 0, 0))
	for row in Terrain.LAND_ROWS.size():
		var kind: String = Terrain.LAND_ROWS[row]
		for season in 5:
			if season == 4 and not Terrain.FREEZES.has(kind):
				continue
			_paint_tile(land, Vector2i(season, row), kind, season)
	land.save_png(ProjectSettings.globalize_path("res://assets/tiles/Tiles-Land.png"))
	print("gespeichert: Tiles-Land.png")
	_objects().save_png(ProjectSettings.globalize_path("res://assets/tiles/Objekte-Natur.png"))
	print("gespeichert: Objekte-Natur.png")
	quit()


static func _hex_dist(x: float, y: float) -> float:
	var dx := absf(x - CX)
	var dy := absf(y - CY)
	return maxf(dy - 64.0, (dx + dy - 128.0) * 0.7071)


static func _mix3(cols: Array, t: float) -> Color:
	t = clampf(t, 0.0, 1.0)
	if t < 0.5:
		return (cols[0] as Color).lerp(cols[1], t * 2.0)
	return (cols[1] as Color).lerp(cols[2], (t - 0.5) * 2.0)


func _grass(season: int) -> Array:
	return [
		[Color("6f9a2a"), Color("3b6400"), Color("2a4a08")],
		[Color("7faa3a"), Color("4d6f2c"), Color("2f4a18")],
		[Color("a8a840"), Color("7f8c25"), Color("5a5a18")],
		[Color("f2f2ff"), Color("d6d8fa"), Color("a8aed8")],
		[Color("f2f2ff"), Color("d6d8fa"), Color("a8aed8")],
	][season]


func _paint_tile(img: Image, slot: Vector2i, kind: String, season: int) -> void:
	_rng.seed = hash([kind, season])
	var off := Vector2(_rng.randf() * 1000.0, _rng.randf() * 1000.0)
	var winter := season >= 3
	for y in CELL:
		for x in CELL:
			var d := _hex_dist(x, y)
			var alpha := 1.0
			if d > 0.0:
				var n := (_edge.get_noise_2d(x + off.x, y + off.y) + 1.0) * 0.5
				alpha = clampf(1.0 - d / (SPILL * (0.35 + n)), 0.0, 1.0)
				if alpha <= 0.02:
					continue
			var px := x + off.x
			var py := y + off.y
			var stroke := (_noise.get_noise_2d(px * 0.45, py * 1.7) + 1.0) * 0.5
			var fine := _fine.get_noise_2d(px, py) * 0.08
			var c := _pixel(kind, season, winter, x, y, px, py, stroke, fine)
			if absf(d) < 1.6:
				c = Color(0.02, 0.02, 0.02)
				alpha = 1.0
			c.a = alpha
			img.set_pixel(slot.x * CELL + x, slot.y * CELL + y, c)


func _pixel(kind: String, season: int, winter: bool, x: float, y: float, px: float, py: float,
		stroke: float, fine: float) -> Color:
	var g := _grass(season)
	match kind:
		Terrain.FOREST, Terrain.DENSE_FOREST:
			var floor_cols: Array = [[Color("4f7a2a"), Color("2f5218"), Color("1a3008")],
				[Color("4a6e28"), Color("2a4a16"), Color("16300a")],
				[Color("b8782a"), Color("8a5020"), Color("4a3018")],
				[Color("eef0fa"), Color("c8ccdc"), Color("7a8494")],
				[Color("eef0fa"), Color("c8ccdc"), Color("7a8494")]][season]
			var c := _mix3(floor_cols, stroke + fine + (0.18 if kind == Terrain.DENSE_FOREST else 0.0))
			var dots := _fine.get_noise_2d(px * 2.2, py * 2.2)
			if dots > 0.45:
				c = c.lerp([Color("e8e070"), Color("2a3a10"), Color("d04a18"), Color("3a4a3a"), Color("3a4a3a")][season], 0.6)
			return c
		Terrain.HILLS:
			var c := _mix3(g, stroke * 0.7 + fine + 0.1)
			# zwei, drei Kuppen mit Licht von links oben
			for m: Vector3 in [Vector3(88, 120, 40), Vector3(160, 112, 34), Vector3(128, 150, 30)]:
				var dx := (x - m.x) / m.z
				var dy := (y - m.y) / (m.z * 0.55)
				var r := dx * dx + dy * dy
				if r < 1.0:
					var light := clampf(0.5 - dx * 0.35 - dy * 0.35, 0.0, 1.0)
					c = _mix3(g, 0.9 - light).lerp(c, r * 0.4)
			return c
		Terrain.MOUNTAIN:
			var rock := [Color("b0aca4"), Color("807a72"), Color("4a4640")]
			var c := _mix3(rock, stroke + fine)
			var snow_line: float = [0.55, 0.7, 0.55, 0.15, 0.15][season]
			for pk: Vector3 in [Vector3(100, 150, 60), Vector3(162, 150, 48)]:
				var h := pk.z * 1.4
				var top := Vector2(pk.x, pk.y - h)
				var rel := (y - top.y) / h
				if rel > 0.0 and rel < 1.0 and absf(x - pk.x) < pk.z * rel:
					var left := x < pk.x + (_fine.get_noise_2d(px, py) * 6.0)
					c = rock[0].lerp(rock[1], 0.3) if left else rock[2].lerp(rock[1], 0.3)
					c = c.lerp(_mix3(rock, stroke), 0.25)
					if rel < snow_line + _edge.get_noise_2d(px, py) * 0.1:
						c = Color("f6f8ff") if left else Color("c8d0e0")
			return c
		Terrain.SWAMP:
			var mud: Array = [[Color("7a8a40"), Color("4f5a28"), Color("2f3418")], [Color("6a8a38"), Color("3f5a20"), Color("24340e")],
				[Color("8a7a40"), Color("5a4a28"), Color("342a18")], [Color("8a90a0"), Color("5a6070"), Color("343a48")],
				[Color("e8f0f8"), Color("b8c8d8"), Color("7890a8")]][season]
			var c := _mix3(mud, stroke + fine)
			var pool := _noise.get_noise_2d(px * 1.6, py * 1.6)
			if pool > 0.15:
				c = Color("2a3a30").lerp(Color("4a6a60"), stroke) if season < 4 else Color("dceaf4")
			if season < 3 and absf(_fine.get_noise_2d(px * 3.0, py * 0.35)) < 0.035:
				c = c.lerp(Color("3a4a18"), 0.7)  # Schilfstriche
			return c
		Terrain.DESERT:
			var sand := [Color("f4dca0"), Color("e0b870"), Color("b88a48")]
			if winter:
				sand = [Color("efe6d0"), Color("d4c8a8"), Color("a89878")]
			var dune := sin((y + _noise.get_noise_2d(px * 0.6, py * 0.6) * 30.0) * 0.18) * 0.5 + 0.5
			return _mix3(sand, dune * 0.6 + stroke * 0.3 + fine)
		Terrain.TUNDRA:
			var moss: Array = [[Color("a0a890"), Color("6e7a5e"), Color("44503a")], [Color("98ac80"), Color("667a50"), Color("3e4e30")],
				[Color("b8906a"), Color("8a6a4a"), Color("54402e")], [Color("f2f4fc"), Color("d0d6e8"), Color("9aa4bc")],
				[Color("f2f4fc"), Color("d0d6e8"), Color("9aa4bc")]][season]
			var c := _mix3(moss, stroke + fine)
			if _fine.get_noise_2d(px * 1.8, py * 1.8) > 0.5:
				c = c.lerp(Color("8a8884"), 0.7)  # Steinchen
			return c
	return _mix3(g, stroke)


# --------------------------------------------------------------- Objekte

func _objects() -> Image:
	var out := Image.create(CELL * 8, CELL * 2, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var art := AnimalArt.new()
	for row in 2:
		var cx := 88.0 if row == 0 else 168.0
		for col in 4:
			art._canvas(CELL, 2)
			_draw_object(art, col, cx, 150.0)
			out.blit_rect(art._finish(CELL), Rect2i(0, 0, CELL, CELL), Vector2i(col * CELL, row * CELL))
	art._canvas(CELL, 2)
	_draw_tent(art, 128.0, 150.0)
	out.blit_rect(art._finish(CELL), Rect2i(0, 0, CELL, CELL), Vector2i(4 * CELL, 0))
	return out


func _draw_object(art: AnimalArt, col: int, cx: float, ground: float) -> void:
	art.ellipse(cx, ground + 4, 34, 9, Color(0, 0, 0, 0.25))
	match col:
		0:  # Erzader
			art.ellipse(cx, ground - 18, 34, 24, Color("8a8680"), 0, 2.5)
			art.ellipse(cx - 10, ground - 26, 16, 10, Color("a8a49c"))
			for p in [Vector2(-14, -14), Vector2(6, -24), Vector2(14, -10), Vector2(-2, -6)]:
				art.ellipse(cx + p.x, ground + p.y, 4, 3, Color("c86a2a"), 0, 1.0)
			for p in [Vector2(-20, -22), Vector2(18, -18)]:
				art.ellipse(cx + p.x, ground + p.y, 3, 3, Color("4a8ac8"), 0, 1.0)
		1:  # Kristall
			for k in [[-14, 46, Color("8a5ac8")], [6, 62, Color("b07ae8")], [22, 38, Color("6a9ae0")]]:
				var x0: float = cx + k[0]
				var h: float = k[1]
				art.poly([Vector2(x0 - 8, ground), Vector2(x0 + 8, ground), Vector2(x0 + 6, ground - h + 10),
					Vector2(x0, ground - h), Vector2(x0 - 6, ground - h + 10)], k[2], 2.0)
				art.poly([Vector2(x0 - 2, ground - 4), Vector2(x0 + 4, ground - 4), Vector2(x0, ground - h + 6)],
					(k[2] as Color).lightened(0.45))
		2:  # Kraeuter
			for b in [Vector3(-14, -14, 16), Vector3(10, -18, 18), Vector3(-2, -26, 14)]:
				art.ellipse(cx + b.x, ground + b.y, b.z, b.z * 0.75, Color("4f8a2a"), 0, 2.0)
			for f in [Vector2(-16, -22), Vector2(4, -30), Vector2(14, -20), Vector2(-4, -12)]:
				art.ellipse(cx + f.x, ground + f.y, 3.5, 3.5, Color("f4f0c0"), 0, 0.8)
				art.ellipse(cx + f.x, ground + f.y, 1.5, 1.5, Color("e8a020"))
		3:  # Schilf
			for i in 6:
				var x0 := cx - 20 + i * 8
				var top := ground - 50 - (i % 3) * 10
				art.line(Vector2(x0, ground), Vector2(x0 + (i % 2) * 3, top), 2.5, Color("5a7a2a"))
				if i % 2 == 0:
					art.ellipse(x0 + 1, top + 8, 3.5, 9, Color("6a4020"), 0, 1.0)


func _draw_tent(art: AnimalArt, cx: float, ground: float) -> void:
	art.ellipse(cx, ground + 6, 60, 14, Color(0, 0, 0, 0.25))
	art.poly([Vector2(cx - 58, ground), Vector2(cx + 58, ground), Vector2(cx, ground - 78)], Color("d8c49a"), 3.0)
	art.poly([Vector2(cx - 14, ground), Vector2(cx + 14, ground), Vector2(cx, ground - 40)], Color("5a3a22"))
	art.line(Vector2(cx, ground - 78), Vector2(cx, ground - 110), 3.0, Color("4a2e1c"))
	art.poly([Vector2(cx + 1, ground - 110), Vector2(cx + 30, ground - 101), Vector2(cx + 1, ground - 92)], Color("c0392b"), 1.5)
	for k in [-1, 1]:
		art.line(Vector2(cx + k * 30, ground - 38), Vector2(cx + k * 70, ground + 4), 1.5, Color("6b4428"))
	# Kisten und Saecke davor
	art.poly([Vector2(cx + 34, ground + 2), Vector2(cx + 60, ground + 2), Vector2(cx + 60, ground - 20), Vector2(cx + 34, ground - 20)], Color("a0703a"), 2.0)
	art.ellipse(cx - 44, ground - 8, 14, 12, Color("c8b080"), 0, 2.0)
