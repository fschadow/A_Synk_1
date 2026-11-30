class_name Sight
extends RefCounted
## Sicht mit Hoehen: welche Felder sieht eine Figur von ihrem Feld aus?
## Reine Logik ohne Nodes (gleich auf allen Geraeten).
##
## Hoehe kommt aus der Gelaendeart: Wasser 0, Ebene 1, Huegel 2, Berg 3.
## Wald verdeckt wie ein Feld eine Stufe hoeher (Baeume), man steht darin aber
## auf normaler Hoehe.
## - Ein Feld zwischen Figur und Ziel verdeckt das Ziel, wenn es hoeher ist als
##   die Figur steht und mindestens so hoch wie das Ziel (hohe Ziele wie
##   Berge sieht man also ueber Huegel hinweg).
## - Von oben sieht man weiter: auf Huegel +1, auf Berg +2 Felder, aber nur
##   auf tiefer liegende Felder.
## Ohne Karte (oder auf der gemalten Karte, die keine Gelaendearten kennt)
## ist alles flach: dann zaehlt nur die Sichtweite.

const LOW := [Terrain.FLAT, Terrain.SHALLOW, Terrain.DEEP, Terrain.OCEAN, Terrain.POND, Terrain.LAKE, Terrain.RIVER]


## Hoehe des Bodens (0..3).
static func height(map: HexMap, cell: Vector2i) -> int:
	if map == null:
		return 1
	var k := map.kind_at(cell)
	match k:
		Terrain.HILLS:
			return 2
		Terrain.MOUNTAIN:
			return 3
	return 0 if LOW.has(k) else 1


## Wie hoch etwas auf dem Feld die Sicht verdeckt (Boden + Wald).
static func obstacle(map: HexMap, cell: Vector2i) -> int:
	var h := height(map, cell)
	if map != null and Terrain.FOREST_KINDS.has(map.kind_at(cell)):
		h += 1
	return h


## Felder auf der geraden Linie von a nach b (inklusive a und b), jedes ein
## Nachbar des vorigen. nudge verschiebt die Linie minimal, damit sie nicht
## genau zwischen zwei Feldern verlaeuft (+1 / -1 fuer die beiden Seiten).
static func line(a: Vector2i, b: Vector2i, nudge: int = 1) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var n := HexCoord.distance(a, b)
	var ca := HexCoord.to_cube(a)
	var cb := HexCoord.to_cube(b)
	var eps := Vector3(1e-6, 2e-6, -3e-6) * nudge
	var fa := Vector3(ca) + eps
	var fb := Vector3(cb) + eps
	for i in n + 1:
		var t := 0.0 if n == 0 else float(i) / n
		out.append(HexCoord.from_cube(_round(fa.lerp(fb, t))))
	return out


static func _round(v: Vector3) -> Vector3i:
	var r := Vector3(roundf(v.x), roundf(v.y), roundf(v.z))
	var d := (r - v).abs()
	if d.x > d.y and d.x > d.z:
		r.x = -r.y - r.z
	elif d.y > d.z:
		r.y = -r.x - r.z
	else:
		r.z = -r.x - r.y
	return Vector3i(r)


## Sieht man von "from" aus das Feld "to" (Sichtweite "radius")?
static func can_see(map: HexMap, from: Vector2i, to: Vector2i, radius: int) -> bool:
	var dist := HexCoord.distance(from, to)
	if dist <= 1:
		return dist <= radius or dist == 0
	var eye := height(map, from)
	var target := height(map, to)
	var bonus := eye - 1 if target < eye else 0
	if dist > radius + maxi(0, bonus):
		return false
	if map == null:
		return true
	for nudge in [1, -1]:
		var clear := true
		var cells := line(from, to, nudge)
		for k in range(1, cells.size() - 1):
			var o := obstacle(map, cells[k])
			if o > eye and o >= target:
				clear = false
				break
		if clear:
			return true
	return false


## Alle Felder, die man von center aus sieht.
static func visible_cells(map: HexMap, center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var reach := radius + maxi(0, height(map, center) - 1)
	for c in HexCoord.area(center, reach):
		if can_see(map, center, c, radius):
			out.append(c)
	return out


## Wie visible_cells, als Menge {Vector2i: true}.
static func visible_set(map: HexMap, center: Vector2i, radius: int) -> Dictionary:
	var out := {}
	for c in visible_cells(map, center, radius):
		out[c] = true
	return out
