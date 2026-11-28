class_name FogView
extends Node
## Nebel des Krieges: deckt alle Felder ab, die der betrachtende Spieler noch
## nicht erkundet hat (GameState.explored). Betrachter: im Hotseat der Spieler,
## der dran ist; im LAN der eigene Spieler. Aendert den Spielstand nie.

const FOG_COLOR := Color(0.07, 0.08, 0.11, 0.94)

var _session: GameSession
var _layer: TileMapLayer
var _viewer := -2


func _ready() -> void:
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session == null:
		return
	_layer = TileMapLayer.new()
	_layer.name = "Fog"
	_layer.z_index = 50
	_layer.tile_set = _make_tileset(_session.terrain.tile_set)
	_session.terrain.get_parent().add_child.call_deferred(_layer)
	_session.game_started.connect(func(s): refresh(s, true))
	_session.turn_started.connect(func(_p, s): refresh(s, true))
	_session.move_applied.connect(_on_move)


func _on_move(move: Dictionary, state: GameState) -> void:
	if int(move.get("player", -1)) == viewer(state) or move["type"] == GameRules.TYPE_JOIN:
		refresh(state, false)


## Wessen Sicht wird gezeigt? -1 = alles sichtbar.
func viewer(state: GameState) -> int:
	if Net.is_networked():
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


func refresh(state: GameState, full: bool) -> void:
	if _layer == null:
		return
	var v := viewer(state)
	if full or v != _viewer:
		_layer.clear()
		_viewer = v
		if v >= 0:
			for c in _session.map.cells():
				if not state.is_explored(v, c):
					_layer.set_cell(c, 0, Vector2i.ZERO)
	elif v >= 0:
		for c in _layer.get_used_cells():
			if state.is_explored(v, c):
				_layer.erase_cell(c)
	# Fremde Figuren im Nebel nicht zeigen
	for agent in get_tree().get_nodes_in_group("hex_agents"):
		var i: int = agent.player_index
		if i < state.players.size():
			agent.get_parent().visible = v < 0 or i == v or state.is_explored(v, state.players[i]["pos"])


## TileSet wie das Gelaende, mit einer einzigen weichen Nebel-Kachel.
static func _make_tileset(terrain_set: TileSet) -> TileSet:
	var ts := TileSet.new()
	ts.tile_shape = terrain_set.tile_shape
	ts.tile_layout = terrain_set.tile_layout
	ts.tile_offset_axis = terrain_set.tile_offset_axis
	ts.tile_size = terrain_set.tile_size
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.04
	for y in 256:
		for x in 256:
			# Abstand zum Hexrand (wie in tools/gen_water_tiles.gd), weich ausgefranst
			var dx := absf(x - 128.0)
			var dy := absf(y - 129.0)
			var d := maxf(dy - 64.0, (dx + dy - 128.0) * 0.7071)
			var edge := 18.0 * (0.6 + 0.4 * noise.get_noise_2d(x, y))
			var a := clampf(1.0 - d / maxf(edge, 1.0), 0.0, 1.0)
			if a > 0.0:
				var c := FOG_COLOR
				c.a *= a
				c = c.lightened(0.04 * noise.get_noise_2d(x * 2.0, y * 2.0))
				img.set_pixel(x, y, c)
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.texture_region_size = Vector2i(256, 256)
	src.create_tile(Vector2i.ZERO)
	ts.add_source(src, 0)
	return ts
