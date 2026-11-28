class_name HexCoord
extends RefCounted
## Umrechnungsschicht: Godot-TileMap-Koordinaten <-> axiale/kubische
## Hex-Koordinaten. Fuer alles, was mit Entfernungen zu tun hat (Sicht,
## Reichweite, Ringe, Flaechen), damit niemand mit dem Godot-Layout
## ("Diamond Down", Offset-Achse vertikal) rechnen muss.
##
## In diesem Layout sind die Godot-Koordinaten (x, y) bereits axial, nur mit
## gespiegelter zweiter Achse: q = x, r = -y. Die sechs Nachbarn sind
## immer dieselben Versaetze (siehe HexMap.NEIGHBOR_OFFSETS).

## Godot-Feld -> axial (q, r)
static func to_axial(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x, -cell.y)


## axial (q, r) -> Godot-Feld
static func from_axial(a: Vector2i) -> Vector2i:
	return Vector2i(a.x, -a.y)


## Godot-Feld -> kubisch (x, y, z) mit x + y + z = 0
static func to_cube(cell: Vector2i) -> Vector3i:
	var a := to_axial(cell)
	return Vector3i(a.x, -a.x - a.y, a.y)


static func from_cube(c: Vector3i) -> Vector2i:
	return from_axial(Vector2i(c.x, c.z))


## Anzahl Schritte zwischen zwei Feldern (ohne Gelaende).
static func distance(a: Vector2i, b: Vector2i) -> int:
	var d := to_cube(a) - to_cube(b)
	return (absi(d.x) + absi(d.y) + absi(d.z)) / 2


static func neighbors(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for o in HexMap.NEIGHBOR_OFFSETS:
		out.append(cell + o)
	return out


## Alle Felder mit genau diesem Abstand (Ring). radius 0 = nur die Mitte.
static func ring(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if radius <= 0:
		out.append(center)
		return out
	var c := to_cube(center)
	for dx in range(-radius, radius + 1):
		for dy in range(maxi(-radius, -dx - radius), mini(radius, -dx + radius) + 1):
			var dz := -dx - dy
			if maxi(absi(dx), maxi(absi(dy), absi(dz))) == radius:
				out.append(from_cube(c + Vector3i(dx, dy, dz)))
	return out


## Alle Felder im Umkreis (inklusive Mitte).
static func area(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var c := to_cube(center)
	for dx in range(-radius, radius + 1):
		for dy in range(maxi(-radius, -dx - radius), mini(radius, -dx + radius) + 1):
			out.append(from_cube(c + Vector3i(dx, dy, -dx - dy)))
	return out
