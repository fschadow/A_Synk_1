class_name TileInfo
extends RefCounted
## Text fuer das Feld-Info-Fenster: Gelaende, Schrittkosten, Rohstoffe mit
## Vorrat und Nachwachsen, Stamm, Lager und Figuren auf einem Feld.
## Reine Logik (testbar), die Anzeige macht TileInfoPanel.

const KIND_NAMES := {
	"tree_blossom": "Blütenbaum", "tree_apple": "Apfelbaum", "tree_autumn": "Herbstbaum",
	"tree_bare": "Kahler Baum", "stone": "Steinhaufen", "puddle": "Pfütze", "ore": "Erzader",
	"crystal": "Kristall", "herbs": "Kräuter", "reeds": "Schilf",
}


static func object_name(state: GameState, kind: String) -> String:
	if ResourceConfig.is_tree(kind) and state.season() >= 0:
		return "Baum"  # mit Jahreszeiten sehen alle Baeume gleich aus
	if Terrain.is_water(kind):
		return "Fischgrund (%s)" % Terrain.NAMES.get(kind, kind)
	return KIND_NAMES.get(kind, kind)


## Was ein Objekt gerade hergibt: "2/3 · +1 in 2 Runden", "gefällt" …
static func stock_text(state: GameState, id: String, kind: String) -> String:
	var full := ResourceConfig.stock(kind)
	if state.is_gone(id):
		var r: Dictionary = state.resources.get(id, {})
		if r.get("regrow", false):
			var left := ResourceConfig.FOREST_REGROW_ROUNDS - (state.round_number - int(r["since"]))
			return "gefällt – wächst in %d %s nach" % [left, "Runde" if left == 1 else "Runden"]
		return "weg – wächst nicht nach"
	var now := state.resource_amount(id, kind)
	var text := "%d/%d" % [now, full]
	if now < full and ResourceConfig.regrows(kind) and state.resources.has(id):
		var since := int(state.resources[id]["since"])
		var left := ResourceConfig.REGROW_ROUNDS - ((state.round_number - since) % ResourceConfig.REGROW_ROUNDS)
		text += " · +1 in %d %s" % [left, "Runde" if left == 1 else "Runden"]
	elif now == 0:
		text += " · leer"
	return text


## Was man hier bekommt ("Äste / Laub / Obst (selten: Kräuter, Seltenes)" …) mit der passenden Faehigkeit.
static func yield_text(state: GameState, kind: String) -> String:
	for action in [ResourceConfig.ACT_COLLECT, ResourceConfig.ACT_MINE, ResourceConfig.ACT_FISH]:
		if ResourceConfig.action_fits(action, kind):
			var y := ResourceConfig.yields(action, kind, state.season())
			var names := []
			for item in y:
				names.append(ResourceConfig.ITEM_NAMES[item])
			var verb: String = {ResourceConfig.ACT_COLLECT: "Sammeln", ResourceConfig.ACT_MINE: "Abbauen",
				ResourceConfig.ACT_FISH: "Fischen"}[action]
			# Baeume geben zufaellig eine Sorte; dazu seltene Zufallsfunde
			var text := "%s: %s" % [verb, " / ".join(names)]
			var finds := []
			for item in ResourceConfig.bonus_drops(action, kind):
				finds.append(ResourceConfig.ITEM_NAMES[item])
			if not finds.is_empty():
				text += " (selten: %s)" % ", ".join(finds)
			return text
	return ""


## Mehrzeiliger Text fuer ein Feld aus Sicht des Spielers viewer (-1 = alles).
static func describe(state: GameState, map: HexMap, objects: WorldObjects, cell: Vector2i, viewer: int) -> String:
	if not map.is_walkable(cell):
		return "Außerhalb der Karte"
	if viewer >= 0 and not state.is_explored(viewer, cell):
		return "Unerkundet"
	var kind := map.kind_at(cell)
	var lines := []
	var cost := GameRules.step_cost(state, map, cell)
	var title: String = Terrain.NAMES.get(kind, kind)
	if Terrain.is_frozen(kind, state.season(), state.winter_level()):
		title += " (zugefroren)"
	lines.append("%s · %s" % [title, "%d %s" % [cost, "Schritt" if cost == 1 else "Schritte"] if cost > 0 else "nicht begehbar"])
	for id in objects.ids_at(cell):
		var k := objects.kind(id)
		if Sites.is_site(k):
			var who := viewer if viewer >= 0 else state.current_player
			if not Sites.is_known(state, who, id, k):
				continue
			var line := Sites.site_name(k)
			if state.sites.has(id):
				var finder := ""
				for p in state.players:
					if p["id"] == state.sites[id]:
						finder = p["name"]
				line += " · schon untersucht von %s" % finder
			else:
				line += " · noch nicht untersucht (%d Schritte)" % Sites.step_cost(state, who)
			lines.append(line)
			continue
		if Villages.is_village(k):
			var a := Villages.animal(k)
			var rel := Diplomacy.relation(state, viewer if viewer >= 0 else state.current_player, id, k)
			lines.append("%s (%s) · %s" % [a["tribe"], a["village"], Diplomacy.level_name(rel)])
			continue
		var line := "%s: %s" % [object_name(state, k), stock_text(state, id, k)]
		var y := yield_text(state, k)
		if y != "" and not state.is_gone(id):
			line += "  (%s)" % y
		lines.append(line)
	for i in state.players.size():
		if state.players[i]["camp"] == cell:
			lines.append("Lager von %s" % state.players[i]["name"])
		if state.players[i]["pos"] == cell:
			lines.append("Hier steht %s" % state.players[i]["name"])
	return "\n".join(lines)
