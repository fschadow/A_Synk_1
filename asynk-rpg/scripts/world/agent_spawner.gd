class_name AgentSpawner
extends Node
## Sorgt dafuer, dass es fuer jeden Spieler im GameState eine Figur gibt
## (bis zu 20 im LAN-Spiel). Die Szene enthaelt zwei Figuren; weitere werden
## als Kopie der ersten erzeugt und bekommen eine eigene Ringfarbe.

## Ringfarben der Spieler, Index = Spielernummer.
const COLORS: Array[Color] = [
	Color(0.25, 0.55, 1.0, 0.85), Color(0.95, 0.3, 0.25, 0.85), Color(0.3, 0.8, 0.35, 0.85),
	Color(0.95, 0.85, 0.2, 0.85), Color(0.65, 0.35, 0.9, 0.85), Color(1.0, 0.55, 0.15, 0.85),
	Color(0.2, 0.85, 0.85, 0.85), Color(0.95, 0.45, 0.75, 0.85), Color(0.95, 0.95, 0.95, 0.85),
	Color(0.15, 0.15, 0.15, 0.85), Color(0.55, 0.35, 0.2, 0.85), Color(0.65, 0.95, 0.2, 0.85),
	Color(0.15, 0.2, 0.6, 0.85), Color(0.1, 0.55, 0.5, 0.85), Color(0.55, 0.1, 0.2, 0.85),
	Color(0.5, 0.5, 0.1, 0.85), Color(0.75, 0.7, 1.0, 0.85), Color(1.0, 0.65, 0.55, 0.85),
	Color(0.55, 0.55, 0.55, 0.85), Color(0.85, 0.65, 0.1, 0.85),
]

## Vorlage fuer neue Figuren (die erste Figur der Szene).
@export var template: Node2D

## Fertige Figuren-Texturen je Aussehen (Tierart + Farben), damit nicht jede
## Figur neu gezeichnet wird.
static var _figure_cache := {}


static func color_for(index: int) -> Color:
	return COLORS[index % COLORS.size()]


func _ready() -> void:
	var session := get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if session:
		session.game_started.connect(_on_game_started)
		session.move_applied.connect(_on_move_applied)


## Neuer Spieler steigt ein bzw. Begleiter kommt/geht: Figuren auffrischen.
func _on_move_applied(move: Dictionary, state: GameState) -> void:
	if move["type"] in [GameRules.TYPE_JOIN, GameRules.TYPE_RECRUIT, GameRules.TYPE_DISMISS]:
		_on_game_started(state)


func _on_game_started(state: GameState) -> void:
	if template == null:
		return
	var existing := {}
	for agent in get_tree().get_nodes_in_group("hex_agents"):
		existing[agent.player_index] = agent
	for i in state.players.size():
		if existing.has(i):
			existing[i].get_parent().visible = true
			apply_look(existing[i].get_parent(), state.players[i].get("char", {}))
			apply_companion(existing[i].get_parent(), state.players[i].get("companion", {}))
			continue
		var body: Node2D = template.duplicate()
		body.unique_name_in_owner = false
		body.name = "Player%d" % (i + 1)
		var agent = body.get_node("HexAgent")
		agent.player_index = i
		agent.marker_color = color_for(i)
		template.get_parent().add_child(body)
		apply_look(body, state.players[i].get("char", {}))
		apply_companion(body, state.players[i].get("companion", {}))
		agent._on_game_started(state)


## Begleiter als kleinere Figur neben dem Spieler (oder entfernen).
static func apply_companion(body: Node2D, companion: Dictionary) -> void:
	var old := body.get_node_or_null("Companion")
	if companion.is_empty():
		if old:
			old.queue_free()
		return
	var sprite: Sprite2D = old if old else Sprite2D.new()
	sprite.name = "Companion"
	sprite.texture = figure_texture(Attributes.default_char(str(companion.get("species", "fuchs"))))
	sprite.scale = Vector2(0.6, 0.6)
	sprite.position = Vector2(52, 6)
	sprite.offset = Vector2(0, -50)
	if old == null:
		body.add_child(sprite)


## Figur im Aussehen des Charakters (Tierart, Fell, Kleidung) zeigen.
static func apply_look(body: Node2D, character: Dictionary) -> void:
	var sprite := body.get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null or character.is_empty():
		return
	sprite.texture = figure_texture(character, false)
	# Grafik 128x128, Fuesse bei y = 120: so stehen sie auf dem Ring.
	sprite.offset = Vector2(0, -50)
	# Pupillen extra, damit sie dem Cursor / der letzten Beruehrung folgen.
	var eyes := sprite.get_node_or_null("Eyes") as FigureEyes
	if eyes == null:
		eyes = FigureEyes.new()
		eyes.name = "Eyes"
		sprite.add_child(eyes)
	eyes.setup(str(Attributes.normalize_char(character)["species"]), sprite.offset)


static func figure_texture(character: Dictionary, pupils := true) -> Texture2D:
	var c := Attributes.normalize_char(character)
	var key := "%s|%s|%s|%s" % [c["species"], c["fur"], c["cloth"], pupils]
	if not _figure_cache.has(key):
		var img := AnimalArt.new().figure(c["species"], AnimalArt.look_for_char(c), pupils)
		_figure_cache[key] = ImageTexture.create_from_image(img)
	return _figure_cache[key]
