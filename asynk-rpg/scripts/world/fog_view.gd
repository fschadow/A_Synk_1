class_name FogView
extends Node
## Nebel des Krieges fuer den betrachtenden Spieler (im Hotseat der Spieler,
## der dran ist; im LAN der eigene Spieler). Aendert den Spielstand nie.
## - nie erkundet: undurchsichtig; nur die ersten 2 Felder hinter dem
##   erkundeten Gebiet scheinen durch (man ahnt das Gelaende)
## - erkundet, aber gerade nicht in Sicht (Sight): grauer Schleier,
##   fremde Figuren dort unsichtbar
## - in Sicht: frei

const FOG_COLOR := Color(0.07, 0.08, 0.11, 1.0)
const VEIL_COLOR := Color(0.42, 0.43, 0.47, 0.5)
## Kacheln im Nebel-TileSet
const T_FOG := 0
const T_EDGE1 := 1   # 1 Feld hinter dem Erkundeten
const T_EDGE2 := 2   # 2 Felder dahinter
const T_VEIL := 3
const TILE_ALPHA := [1.0, 0.5, 0.75, 1.0]

var _session: GameSession
var _layer: TileMapLayer
## Was gerade auf der Nebel-Ebene liegt ({Vector2i: Kachel}) und Zwischenspeicher
## der erkundeten Felder, damit ein Zug nur die geaenderten Felder neu setzt.
var _shown := {}
var _seen_sig := []
var _seen_cache := {}


func _ready() -> void:
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session == null:
		return
	_layer = TileMapLayer.new()
	_layer.name = "Fog"
	_layer.z_index = 50
	_layer.tile_set = _make_tileset(_session.terrain.tile_set)
	_session.terrain.get_parent().add_child.call_deferred(_layer)
	_session.game_started.connect(func(s):
		_seen_sig = []
		refresh(s))
	_session.turn_started.connect(func(_p, s): refresh(s))
	_session.move_applied.connect(func(_m, s): refresh(s))


## Wessen Sicht wird gezeigt? -1 = alles sichtbar.
func viewer(state: GameState) -> int:
	if Net.has_remote_players():
		if Net.controls(state.current_player):
			return state.current_player
		for i in state.players.size():
			if Net.controls(i):
				return i
		return -1
	return state.current_player


func is_fogged(state: GameState, cell: Vector2i) -> bool:
	var v := viewer(state)
	return v >= 0 and not state.is_explored(v, cell)


func refresh(state: GameState, _full: bool = true) -> void:
	if _layer == null:
		return
	var v := viewer(state)
	# Gewuenschte Kachel je Feld ausrechnen und nur Aenderungen an die Ebene
	# geben. Frueher wurde die ganze Ebene bei jedem Zug geleert und neu
	# gefuellt (tausende Felder) – das gab beim Losgehen einen Ruckler.
	var want := {}
	var vis := {}
	if v >= 0:
		vis = state.visible_now(v)
		var seen := _explored_set(state, v)
		# Abstand der unerkundeten Felder zum Erkundeten (nur 1 und 2 zaehlen).
		var edge := {}
		for c in seen:
			if not vis.has(c):
				want[c] = T_VEIL
			for n in HexCoord.neighbors(c):
				if not seen.has(n):
					edge[n] = 1
		for c in edge.keys():
			for n in HexCoord.neighbors(c):
				if not edge.has(n) and not seen.has(n):
					edge[n] = 2
		for c in _session.map.cells():
			if not seen.has(c):
				want[c] = [T_FOG, T_EDGE1, T_EDGE2][edge.get(c, 0)]
	if _shown.is_empty() and _layer.get_used_cells().size() > 0:
		_layer.clear()
	for c in _shown:
		if not want.has(c):
			_layer.erase_cell(c)
	for c in want:
		if _shown.get(c, -1) != want[c]:
			_layer.set_cell(c, want[c], Vector2i.ZERO)
	_shown = want
	# Fremde Figuren nur zeigen, wenn man sie gerade sieht.
	for agent in get_tree().get_nodes_in_group("hex_agents"):
		var i: int = agent.player_index
		if i < state.players.size():
			agent.get_parent().visible = v < 0 or i == v or vis.has(state.players[i]["pos"])


## Erkundete Felder des Betrachters (mit Team) als {Vector2i: true}. Wird nur
## neu aufgebaut, wenn sich etwas geaendert hat (Groessen der Listen).
func _explored_set(state: GameState, v: int) -> Dictionary:
	var sig := [v]
	for j in state.group(v):
		sig.append(state.players[j]["id"])
		sig.append(state.explored.get(state.players[j]["id"], {}).size())
	if sig == _seen_sig:
		return _seen_cache
	var out := {}
	for j in state.group(v):
		for key in state.explored.get(state.players[j]["id"], {}):
			var parts: PackedStringArray = str(key).split(",")
			if parts.size() == 2:
				out[Vector2i(int(parts[0]), int(parts[1]))] = true
	_seen_sig = sig
	_seen_cache = out
	return out


## TileSet wie das Gelaende, mit je einer Kachel pro Nebel-Stufe (eigene
## Quelle je Kachel, Quellen-ID = T_*). Feste Kanten, damit zwischen
## Nebelfeldern keine Luecken durchscheinen.
static func _make_tileset(terrain_set: TileSet) -> TileSet:
	var ts := TileSet.new()
	ts.tile_shape = terrain_set.tile_shape
	ts.tile_layout = terrain_set.tile_layout
	ts.tile_offset_axis = terrain_set.tile_offset_axis
	ts.tile_size = terrain_set.tile_size
	var noise := FastNoiseLite.new()
	noise.frequency = 0.04
	for t in 4:
		var base: Color = VEIL_COLOR if t == T_VEIL else FOG_COLOR
		base.a *= TILE_ALPHA[t]
		var bleed := 2.0 if t == T_FOG else 0.0
		var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		for y in 256:
			for x in 256:
				# Abstand zum Hexrand (wie in tools/gen_water_tiles.gd)
				var dx := absf(x - 128.0)
				var dy := absf(y - 129.0)
				var d := maxf(dy - 64.0, (dx + dy - 128.0) * 0.7071)
				if d <= bleed:
					img.set_pixel(x, y, base.lightened(0.04 * noise.get_noise_2d(x * 2.0, y * 2.0)))
		var src := TileSetAtlasSource.new()
		src.texture = ImageTexture.create_from_image(img)
		src.texture_region_size = Vector2i(256, 256)
		src.create_tile(Vector2i.ZERO)
		ts.add_source(src, t)
	return ts
