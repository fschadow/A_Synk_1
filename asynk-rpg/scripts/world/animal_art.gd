class_name AnimalArt
extends RefCounted
## Zeichnet vermenschlichte Tiere (Platzhalter-Grafik, im Spiel und im
## Werkzeug tools/gen_animals.gd): Portraet fuer Dialoge/Charaktergenerator,
## Dorf-Kachel fuer die Karte und eine kleine Spielfigur. Farben frei waehlbar.
##
## look = {"fur", "light", "cloth", "accent"} als Color

const OUTLINE := Color("2a1d16")

var _img: Image
var _s := 2  # Supersampling


## Farben fuer einen Charakter (Attributes-Charakter) bzw. eine Tierart.
static func look_for(species: String, fur_hex := "", cloth_hex := "") -> Dictionary:
	var base: Dictionary = GameData.species(species).get("look", {})
	var fur := Color(str(base.get("fur", "d9762a")))
	var light := Color(str(base.get("light", "fff1e0")))
	if fur_hex != "" and fur_hex.is_valid_html_color() and Color(fur_hex) != fur:
		fur = Color(fur_hex)
		light = fur.lightened(0.6)
	var cloth := Color(cloth_hex) if cloth_hex.is_valid_html_color() else Color(str(base.get("cloth", "3f6e8c")))
	return {"fur": fur, "light": light, "cloth": cloth, "accent": Color(str(base.get("accent", "e8c872")))}


static func look_for_char(c: Dictionary) -> Dictionary:
	return look_for(str(c.get("species", "fuchs")), str(c.get("fur", "")), str(c.get("cloth", "")))


# ------------------------------------------------------------- Ergebnisse

func portrait(species: String, look: Dictionary) -> Image:
	_canvas(256, 2)
	ellipse(128, 128, 124, 124, Color("6b4428"))
	ellipse(128, 128, 114, 114, Color("e9dcc0"))
	ellipse(128, 150, 112, 70, (look["cloth"] as Color).lightened(0.55))
	animal(species, look, 128, 120, 1.0)
	# Holzrahmen vorne, damit die Schultern innen bleiben
	var size := 256 * _s
	for y in size:
		for x in size:
			var d := Vector2(x, y).distance_to(Vector2(128 * _s, 128 * _s))
			if d > 114 * _s and d <= 124 * _s:
				_img.set_pixel(x, y, Color("6b4428").lerp(Color("8a5a36"), clampf((124 * _s - d) / (10.0 * _s), 0, 1)))
			elif d > 124 * _s:
				_img.set_pixel(x, y, Color(0, 0, 0, 0))
	return _finish(256)


func village(species: String, look: Dictionary) -> Image:
	_canvas(256, 2)
	var ground := 150.0
	ellipse(128, ground + 6, 96, 22, Color(0.55, 0.42, 0.28, 0.55))
	_hut(78, ground - 4, 58, Color("d8b04a"))
	_hut(168, ground - 14, 46, Color("c89a3a"))
	for i in 7:
		var x := 40.0 + i * 13.0
		line(Vector2(x, ground + 18), Vector2(x, ground + 2), 3.0, Color("6b4428"))
	line(Vector2(36, ground + 8), Vector2(122, ground + 8), 2.5, Color("6b4428"))
	line(Vector2(206, ground + 8), Vector2(206, ground - 92), 3.0, Color("4a2e1c"))
	poly([Vector2(207, ground - 92), Vector2(240, ground - 82), Vector2(207, ground - 70)], look["accent"], 2.0)
	ellipse(146, ground + 26, 26, 8, Color(0, 0, 0, 0.25))
	animal(species, look, 146, ground - 30, 0.42)
	return _finish(256)


## Kleine Spielfigur (128x128), Fuesse bei y = 120.
## pupils = false: ohne Pupillen (die zeichnet dann FigureEyes beweglich darueber).
func figure(species: String, look: Dictionary, pupils := true) -> Image:
	_canvas(128, 2)
	ellipse(64, 121, 22, 6, Color(0, 0, 0, 0.3))
	# Beine
	ellipse(54, 112, 7, 10, (look["cloth"] as Color).darkened(0.35), 0, 1.5)
	ellipse(74, 112, 7, 10, (look["cloth"] as Color).darkened(0.35), 0, 1.5)
	animal(species, look, 64, 52, 0.5, true, pupils)
	return _finish(128)


# ---------------------------------------------------------- Zeichenhilfen

func _canvas(size: int, supersample: int) -> void:
	_s = supersample
	_img = Image.create(size * _s, size * _s, false, Image.FORMAT_RGBA8)
	_img.fill(Color(0, 0, 0, 0))


func _finish(size: int) -> Image:
	_img.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return _img


func _blend(x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= _img.get_width() or y >= _img.get_height():
		return
	var dst := _img.get_pixel(x, y)
	var a := c.a + dst.a * (1.0 - c.a)
	if a <= 0.0:
		return
	var rgb := (Color(c.r, c.g, c.b) * c.a + Color(dst.r, dst.g, dst.b) * dst.a * (1.0 - c.a)) / a
	_img.set_pixel(x, y, Color(rgb.r, rgb.g, rgb.b, a))


func ellipse(cx: float, cy: float, rx: float, ry: float, c: Color, rot := 0.0, outline := 0.0) -> void:
	if outline > 0.0:
		ellipse(cx, cy, rx + outline, ry + outline, OUTLINE, rot)
	var r := deg_to_rad(rot)
	var cr := cos(r)
	var sr := sin(r)
	var m := maxf(rx, ry)
	for y in range(int((cy - m) * _s), int((cy + m) * _s) + 1):
		for x in range(int((cx - m) * _s), int((cx + m) * _s) + 1):
			var dx := x / float(_s) - cx
			var dy := y / float(_s) - cy
			var u := dx * cr + dy * sr
			var v := -dx * sr + dy * cr
			if (u * u) / (rx * rx) + (v * v) / (ry * ry) <= 1.0:
				_blend(x, y, c)


func poly(points: Array, c: Color, outline := 0.0) -> void:
	if outline > 0.0:
		var center := Vector2.ZERO
		for p in points:
			center += p
		center /= points.size()
		var big := []
		for p in points:
			big.append(p + (p - center).normalized() * outline)
		poly(big, OUTLINE)
	var pts := PackedVector2Array()
	var minp := Vector2(INF, INF)
	var maxp := Vector2(-INF, -INF)
	for p in points:
		pts.append(p * _s)
		minp = minp.min(p * _s)
		maxp = maxp.max(p * _s)
	for y in range(int(minp.y), int(maxp.y) + 1):
		for x in range(int(minp.x), int(maxp.x) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(x, y), pts):
				_blend(x, y, c)


func line(a: Vector2, b: Vector2, width: float, c: Color) -> void:
	var steps := int(a.distance_to(b) * 2.0) + 1
	for i in steps + 1:
		var p := a.lerp(b, i / float(steps))
		ellipse(p.x, p.y, width * 0.5, width * 0.5, c)


func _hut(cx: float, ground: float, w: float, roof: Color) -> void:
	ellipse(cx, ground - w * 0.35, w * 0.55, w * 0.42, Color("c8a878"), 0, 2.5)
	ellipse(cx, ground - w * 0.18, w * 0.16, w * 0.24, Color("4a2e1c"))
	poly([Vector2(cx - w * 0.75, ground - w * 0.55), Vector2(cx + w * 0.75, ground - w * 0.55),
		Vector2(cx, ground - w * 1.35)], roof, 2.5)
	for i in 4:
		line(Vector2(cx - w * 0.55 + i * w * 0.37, ground - w * 0.6), Vector2(cx, ground - w * 1.25), 1.5, roof.darkened(0.25))


# ----------------------------------------------------------------- Tiere

## Kopf + Oberkoerper. (cx, cy) = Kopfmitte, k = Groesse (1 = Portraet).
func animal(kind: String, look: Dictionary, cx: float, cy: float, k: float, body := true, pupils := true) -> void:
	var fur: Color = look["fur"]
	var light: Color = look["light"]
	var cloth: Color = look["cloth"]
	var accent: Color = look["accent"]
	var o := 3.0 * k
	if body:
		ellipse(cx, cy + 95 * k, 70 * k, 48 * k, cloth, 0, o)
		poly([Vector2(cx - 18 * k, cy + 52 * k), Vector2(cx + 18 * k, cy + 52 * k), Vector2(cx, cy + 95 * k)], light)
		ellipse(cx, cy + 50 * k, 30 * k, 11 * k, accent, 0, o * 0.7)
		ellipse(cx - 28 * k, cy + 92 * k, 5 * k, 5 * k, accent)
		ellipse(cx + 28 * k, cy + 92 * k, 5 * k, 5 * k, accent)
	var dark := fur.darkened(0.55)
	match kind:
		"fuchs":
			poly([Vector2(cx - 50 * k, cy - 20 * k), Vector2(cx - 40 * k, cy - 78 * k), Vector2(cx - 12 * k, cy - 38 * k)], fur, o)
			poly([Vector2(cx + 50 * k, cy - 20 * k), Vector2(cx + 40 * k, cy - 78 * k), Vector2(cx + 12 * k, cy - 38 * k)], fur, o)
			poly([Vector2(cx - 40 * k, cy - 30 * k), Vector2(cx - 37 * k, cy - 62 * k), Vector2(cx - 22 * k, cy - 38 * k)], Color("3a2418"))
			poly([Vector2(cx + 40 * k, cy - 30 * k), Vector2(cx + 37 * k, cy - 62 * k), Vector2(cx + 22 * k, cy - 38 * k)], Color("3a2418"))
			ellipse(cx, cy, 50 * k, 44 * k, fur, 0, o)
			poly([Vector2(cx - 48 * k, cy + 2 * k), Vector2(cx + 48 * k, cy + 2 * k), Vector2(cx, cy + 46 * k)], light)
			ellipse(cx, cy + 30 * k, 7 * k, 5 * k, OUTLINE)
		"dachs":
			ellipse(cx - 40 * k, cy - 30 * k, 12 * k, 12 * k, fur, 0, o)
			ellipse(cx + 40 * k, cy - 30 * k, 12 * k, 12 * k, fur, 0, o)
			ellipse(cx, cy + 4 * k, 50 * k, 46 * k, light, 0, o)
			ellipse(cx - 22 * k, cy - 2 * k, 10 * k, 34 * k, Color("2a2a2a"), -8)
			ellipse(cx + 22 * k, cy - 2 * k, 10 * k, 34 * k, Color("2a2a2a"), 8)
			ellipse(cx, cy + 30 * k, 8 * k, 6 * k, OUTLINE)
		"hase":
			ellipse(cx - 20 * k, cy - 70 * k, 12 * k, 42 * k, fur, -10, o)
			ellipse(cx + 20 * k, cy - 70 * k, 12 * k, 42 * k, fur, 10, o)
			ellipse(cx - 20 * k, cy - 68 * k, 6 * k, 32 * k, accent, -10)
			ellipse(cx + 20 * k, cy - 68 * k, 6 * k, 32 * k, accent, 10)
			ellipse(cx, cy, 46 * k, 44 * k, fur, 0, o)
			ellipse(cx, cy + 22 * k, 24 * k, 18 * k, light)
			ellipse(cx, cy + 16 * k, 6 * k, 4 * k, Color("d06080"))
			line(Vector2(cx, cy + 20 * k), Vector2(cx, cy + 30 * k), 2.0 * k, OUTLINE)
		"baer":
			ellipse(cx - 40 * k, cy - 36 * k, 16 * k, 16 * k, fur, 0, o)
			ellipse(cx + 40 * k, cy - 36 * k, 16 * k, 16 * k, fur, 0, o)
			ellipse(cx - 40 * k, cy - 36 * k, 8 * k, 8 * k, light)
			ellipse(cx + 40 * k, cy - 36 * k, 8 * k, 8 * k, light)
			ellipse(cx, cy, 54 * k, 48 * k, fur, 0, o)
			ellipse(cx, cy + 22 * k, 24 * k, 18 * k, light)
			ellipse(cx, cy + 14 * k, 9 * k, 6 * k, OUTLINE)
		"igel":
			for i in 11:
				var a := deg_to_rad(-170 + i * 16)
				var base := Vector2(cx, cy - 4 * k)
				poly([base + Vector2(cos(a - 0.25), sin(a - 0.25)) * 40 * k,
					base + Vector2(cos(a), sin(a)) * 74 * k,
					base + Vector2(cos(a + 0.25), sin(a + 0.25)) * 40 * k], dark, o * 0.6)
			ellipse(cx, cy + 6 * k, 44 * k, 40 * k, light, 0, o)
			ellipse(cx, cy + 26 * k, 7 * k, 6 * k, OUTLINE)
		"eule":
			poly([Vector2(cx - 46 * k, cy - 22 * k), Vector2(cx - 44 * k, cy - 64 * k), Vector2(cx - 20 * k, cy - 36 * k)], fur, o)
			poly([Vector2(cx + 46 * k, cy - 22 * k), Vector2(cx + 44 * k, cy - 64 * k), Vector2(cx + 20 * k, cy - 36 * k)], fur, o)
			ellipse(cx, cy, 52 * k, 48 * k, fur, 0, o)
			ellipse(cx - 22 * k, cy - 2 * k, 22 * k, 22 * k, light)
			ellipse(cx + 22 * k, cy - 2 * k, 22 * k, 22 * k, light)
			poly([Vector2(cx - 7 * k, cy + 12 * k), Vector2(cx + 7 * k, cy + 12 * k), Vector2(cx, cy + 28 * k)], Color("e8a040"), o * 0.5)
		"rabe":
			# Federschopf, schlanker Kopf, grosser grauer Schnabel
			for i in 3:
				poly([Vector2(cx - 10 * k + i * 10 * k, cy - 40 * k), Vector2(cx - 4 * k + i * 12 * k, cy - 66 * k),
					Vector2(cx + 4 * k + i * 10 * k, cy - 38 * k)], fur, o * 0.6)
			ellipse(cx, cy, 46 * k, 46 * k, fur, 0, o)
			ellipse(cx, cy + 14 * k, 30 * k, 20 * k, light)
			poly([Vector2(cx - 12 * k, cy + 6 * k), Vector2(cx + 12 * k, cy + 6 * k), Vector2(cx, cy + 42 * k)], Color("9aa0aa"), o * 0.6)
			line(Vector2(cx - 6 * k, cy + 16 * k), Vector2(cx + 6 * k, cy + 16 * k), 1.5 * k, OUTLINE)
		"biber":
			ellipse(cx - 38 * k, cy - 30 * k, 10 * k, 10 * k, fur, 0, o)
			ellipse(cx + 38 * k, cy - 30 * k, 10 * k, 10 * k, fur, 0, o)
			ellipse(cx, cy + 2 * k, 50 * k, 46 * k, fur, 0, o)
			ellipse(cx, cy + 22 * k, 26 * k, 18 * k, light)
			ellipse(cx, cy + 12 * k, 9 * k, 6 * k, OUTLINE)
			# grosse Nagezaehne
			poly([Vector2(cx - 7 * k, cy + 26 * k), Vector2(cx + 7 * k, cy + 26 * k), Vector2(cx + 7 * k, cy + 40 * k),
				Vector2(cx - 7 * k, cy + 40 * k)], Color("f6f0d8"), o * 0.4)
			line(Vector2(cx, cy + 26 * k), Vector2(cx, cy + 40 * k), 1.2 * k, OUTLINE)
	# Augen (bei der Eule gross), Wangen
	var eye_r := 9.0 if kind == "eule" else 6.5
	var ey := cy - 4 * k
	for side in [-1, 1]:
		var ex: float = cx + side * 22 * k
		ellipse(ex, ey, eye_r * k, eye_r * k, Color.WHITE, 0, o * 0.6)
		if pupils:
			ellipse(ex + 1.5 * k, ey + 1 * k, eye_r * 0.55 * k, eye_r * 0.55 * k, OUTLINE)
			ellipse(ex + 3 * k, ey - 2 * k, 1.8 * k, 1.8 * k, Color.WHITE)
		if kind != "eule" and kind != "rabe":
			ellipse(cx + side * 34 * k, cy + 16 * k, 8 * k, 5 * k, Color(1, 0.5, 0.5, 0.45))
