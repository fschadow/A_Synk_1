class_name CampView
extends Node
## Zeigt das Lager (Zelt) jedes Spielers an seinem Startfeld.
## Aendert den Spielstand nie.

const SHEET := preload("res://assets/tiles/Objekte-Natur.png")
const GROUND_Y := 150.0

var _session: GameSession
var _sprites: Array[Sprite2D] = []


func _ready() -> void:
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.game_started.connect(func(s): rebuild(s))
		_session.move_applied.connect(func(m, s): if m["type"] == GameRules.TYPE_JOIN: rebuild(s))


func rebuild(state: GameState) -> void:
	for s in _sprites:
		s.queue_free()
	_sprites.clear()
	var parent := _session.objects_left.get_parent() as Node2D
	for i in state.players.size():
		var cell: Vector2i = state.players[i]["camp"]
		var sprite := Sprite2D.new()
		sprite.texture = SHEET
		sprite.region_enabled = true
		sprite.region_rect = Rect2(4 * 256, 0, 256, 256)
		sprite.scale = Vector2(0.8, 0.8)
		var center := parent.to_local(_session.terrain.to_global(_session.terrain.map_to_local(cell)))
		sprite.position = center + Vector2(-60, 4)
		sprite.offset = Vector2(0, 128.0 - GROUND_Y)
		sprite.modulate = AgentSpawner.color_for(i).lerp(Color.WHITE, 0.6)
		sprite.name = "Camp_%d" % i
		parent.add_child(sprite)
		_sprites.append(sprite)


func count() -> int:
	return _sprites.size()
