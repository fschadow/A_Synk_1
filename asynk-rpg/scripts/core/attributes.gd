class_name Attributes
extends RefCounted
## Charakter und Dual-Attribut-System. Daten in res://data/attributes.json.
##
## Ein Charakter (im Spielstand Spieler-Feld "char"):
##   {"species": "fuchs", "fur": "d9762a", "cloth": "3f6e8c",
##    "attrs": {"str": 4, "end": 4, ...}}
## Jeder spielmechanische Effekt haengt an GENAU einem Attribut-Paar
## (z. B. Bewegung = END + DEX). Die Tierart gibt +1 auf ein Attribut.

static func data() -> Dictionary:
	return GameData.attributes()


static func ids() -> Array:
	return data().get("attributes", []).map(func(a): return a["id"])


static func attr_info(id: String) -> Dictionary:
	for a in data().get("attributes", []):
		if a["id"] == id:
			return a
	return {}


## Standard-Charakter einer Tierart (ausgeglichene Werte).
static func default_char(species := "fuchs") -> Dictionary:
	var look: Dictionary = GameData.species(species).get("look", {})
	var attrs := {}
	var defaults: Dictionary = data().get("default", {})
	for id in ids():
		attrs[id] = int(defaults.get(id, data().get("start", 3)))  # JSON liefert Kommazahlen
	return {"species": species, "fur": str(look.get("fur", "d9762a")), "cloth": str(look.get("cloth", "3f6e8c")),
		"attrs": attrs}


## Fehlende Felder ergaenzen, Werte in die erlaubten Grenzen bringen.
static func normalize_char(raw) -> Dictionary:
	var species := "fuchs"
	if raw is Dictionary and GameData.species(str(raw.get("species", ""))).size() > 0:
		species = str(raw["species"])
	var c := default_char(species)
	if raw is Dictionary:
		for key in ["fur", "cloth"]:
			if raw.has(key) and str(raw[key]).is_valid_html_color():
				c[key] = str(raw[key])
		var attrs = raw.get("attrs", {})
		if attrs is Dictionary:
			for id in ids():
				if attrs.has(id):
					c["attrs"][id] = clampi(int(attrs[id]), int(data()["min"]), int(data()["max"]))
	return c


## Punkte, die bei der Erstellung insgesamt verteilt werden duerfen.
static func creation_total() -> int:
	return int(data()["start"]) * ids().size() + int(data()["free_points"])


static func points_left(c: Dictionary) -> int:
	var used := 0
	for id in ids():
		used += int(c["attrs"].get(id, 0))
	return creation_total() - used


## "" = gueltiger neuer Charakter, sonst Grund.
static func validate_creation(c: Dictionary) -> String:
	for id in ids():
		var v := int(c["attrs"].get(id, 0))
		if v < int(data()["min"]) or v > int(data()["start_max"]):
			return "%s muss zwischen %d und %d liegen" % [attr_info(id)["name"], data()["min"], data()["start_max"]]
	var left := points_left(c)
	if left != 0:
		return "Noch %d Punkte zu verteilen" % left if left > 0 else "%d Punkte zu viel verteilt" % -left
	return ""


## Attributwert inklusive Tierart-Bonus.
static func value(c: Dictionary, id: String) -> int:
	var bonus: Dictionary = GameData.species(str(c.get("species", ""))).get("bonus", {})
	return int(c["attrs"].get(id, 0)) + int(bonus.get(id, 0))


## Schluessel eines Paars in fester Reihenfolge, z. B. "end+dex".
static func pair_key(a: String, b: String) -> String:
	var order := ids()
	return "%s+%s" % [a, b] if order.find(a) <= order.find(b) else "%s+%s" % [b, a]


## Alle 21 Paare: [{"key", "a", "b", "name", "text", "effects"}]
static func all_pairs() -> Array:
	var out := []
	var order := ids()
	for i in order.size():
		for j in range(i + 1, order.size()):
			var key := pair_key(order[i], order[j])
			var p: Dictionary = data()["pairs"].get(key, {})
			out.append({"key": key, "a": order[i], "b": order[j], "name": p.get("name", key),
				"text": p.get("text", ""), "effects": p.get("effects", [])})
	return out


## Wert eines Effekts aus seinem Attribut-Paar: base + (a + b) / div.
static func effect(c: Dictionary, effect_id: String) -> int:
	var e: Dictionary = data()["effects"].get(effect_id, {})
	if e.is_empty():
		return 0
	var parts: PackedStringArray = str(e["pair"]).split("+")
	var sum := value(c, parts[0]) + value(c, parts[1])
	return int(e.get("base", 0)) + sum / maxi(1, int(e.get("div", 1)))


## Faehigkeit des Begleiters (aus tribes.json), {} = keiner.
static func companion_ability(companion) -> Dictionary:
	if not companion is Dictionary or companion.is_empty():
		return {}
	return GameData.species(str(companion.get("species", ""))).get("companion", {})


## Bewegung: Attribut-Wert x 1,5 (gerundet).
static func move_points(c: Dictionary) -> int:
	return maxi(1, (effect(c, "move") * 3 + 1) / 2)


static func carry_limit(c: Dictionary, companion = {}) -> int:
	return effect(c, "carry") + int(companion_ability(companion).get("carry", 0))


## Sicht: (Attribut-Wert + Begleiter) x 2.
static func sight_range(c: Dictionary, companion = {}) -> int:
	return maxi(1, 2 * (effect(c, "sight") + int(companion_ability(companion).get("sight", 0))))


## Faktor fuer Beziehungs-Gewinne (Geschenke, Auftraege): 1.0 bei CHA+WIL = 8.
static func diplomacy_factor(c: Dictionary) -> float:
	return clampf(0.6 + effect(c, "diplomacy") * 0.05, 0.6, 2.0)
