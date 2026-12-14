extends Node2D
## Anzeige einer Spielfigur. Bewegt sich nur, wenn die GameSession einen Zug
## dieses Spielers meldet, und entscheidet selbst nichts. Spielt nach dem
## Laufen kurze Aktions-Animationen (Sammeln, Faellen, Abbauen, Fischen …)
## und zeigt, was gesammelt wurde, als aufsteigende Schrift ueber dem Kopf.
## Alles hier ist reine Anzeige und aendert den Spielstand nie.

@export var tileMap: TileMapLayer
## Versatz der Figur zur Feldmitte. Die Figur steht mit den Fuessen auf ihrem
## Ursprung, damit die Y-Sortierung mit Baeumen/Steinen stimmt.
@export var offSet := Vector2(0, -6)
## Welcher Spieler (Index im GameState) diese Figur ist.
@export var player_index := 0
## Dauer fuer einen Schritt von Feld zu Feld (Sekunden).
@export var step_time := 0.6
## Farbe des Rings unter der Figur, damit man die Spieler unterscheiden kann.
@export var marker_color := Color(0.25, 0.55, 1.0, 0.85)
@export var marker_offset := Vector2(6, 0)

const FIND_SOUND := "res://assets/sounds/find_special.wav"
const SPECIAL_COLOR := Color(1.0, 0.85, 0.25)

## true, solange die Figur laeuft oder eine Aktion vorspielt.
var isMoving := false
## Warteschlange: {"path": [Vector2i, ...]} oder {"move": Zug, "species": String}
var _queue: Array = []
## Zuletzt gezeigte Sammel-Schrift (fuer Tests).
var last_float_text := ""
var _find_player: AudioStreamPlayer


func _ready() -> void:
	add_to_group("hex_agents")
	var session := get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if session == null:
		push_warning("HexAgent: keine GameSession in der Szene")
		return
	session.game_started.connect(_on_game_started)
	session.move_applied.connect(_on_move_applied)


func _draw() -> void:
	draw_set_transform(marker_offset, 0, Vector2(1, 0.45))
	draw_circle(Vector2.ZERO, 28, marker_color)
	draw_arc(Vector2.ZERO, 28, 0, TAU, 32, marker_color.darkened(0.4), 4)
	draw_set_transform(Vector2.ZERO)


func cell_to_position(cell: Vector2i) -> Vector2:
	return tileMap.to_global(tileMap.map_to_local(cell)) + offSet


func _on_game_started(state: GameState) -> void:
	if player_index >= state.players.size():
		get_parent().visible = false
		return
	_queue.clear()
	get_parent().global_position = cell_to_position(state.players[player_index]["pos"])


func _on_move_applied(move: Dictionary, state: GameState) -> void:
	if int(move.get("player", -1)) != player_index:
		return
	if move["type"] == GameRules.TYPE_MOVE:
		_queue.append({"path": GameRules.path_cells(move)})
	elif move["type"] in ANIMATED:
		var species := "fuchs"
		if player_index < state.players.size():
			species = str(state.players[player_index].get("char", {}).get("species", "fuchs"))
		_queue.append({"move": move.duplicate(true), "species": species,
			"mine": Net.controls(player_index)})
	else:
		return
	if not isMoving:
		_animate()


## Zuege mit eigener kleinen Animation.
const ANIMATED := [GameRules.TYPE_HARVEST, GameRules.TYPE_INVESTIGATE, GameRules.TYPE_GIFT,
	GameRules.TYPE_TRADE, GameRules.TYPE_QUEST, GameRules.TYPE_STORE, GameRules.TYPE_RECRUIT,
	GameRules.TYPE_PICKUP]


func _animate() -> void:
	isMoving = true
	while not _queue.is_empty():
		var item: Dictionary = _queue.pop_front()
		if item.has("path"):
			await _walk(item["path"])
		else:
			await _play_action(item)
	isMoving = false


## Ein Tween fuer den ganzen Weg: keine Pause an jedem Feld (Ruckler).
func _walk(cells: Array) -> void:
	if cells.is_empty():
		return
	var tween := create_tween()
	for cell in cells:
		tween.tween_property(get_parent(), "global_position", cell_to_position(cell), step_time)
		tween.tween_callback(_step_sound)
	await tween.finished


## Schritt-Ton nur fuer sichtbare Figuren (nicht im Nebel/ausgeblendet).
func _step_sound() -> void:
	if get_parent().visible and get_parent().is_visible_in_tree():
		Sfx.play("step", 0.12)


func _sprite() -> Sprite2D:
	return get_parent().get_node_or_null("Sprite2D") as Sprite2D


## Kurze Aktions-Animation, wo passend tierspezifisch. Die Figur (Sprite) wird
## danach wieder in die Grundhaltung gesetzt.
func _play_action(item: Dictionary) -> void:
	var move: Dictionary = item["move"]
	var species: String = item["species"]
	var sprite := _sprite()
	if sprite == null or not get_parent().visible:
		_show_gain(move, item.get("mine", false))
		return
	var base_pos := sprite.position
	var base_scale := sprite.scale
	var sound := Sfx.for_move(move)
	if sound != "":
		Sfx.play(sound)
	var t := create_tween()
	match move["type"]:
		GameRules.TYPE_HARVEST:
			_harvest_tween(t, sprite, str(move.get("action", "")), species, base_pos, base_scale)
		GameRules.TYPE_INVESTIGATE:
			# Umschauen: links, rechts, links
			for i in 3:
				t.tween_property(sprite, "scale:x", -base_scale.x if i % 2 == 0 else base_scale.x, 0.12)
				t.tween_interval(0.18)
			t.tween_property(sprite, "scale:x", base_scale.x, 0.1)
		_:
			# Geben/Handeln/Auftrag/Lager: kleine Verbeugung + Huepfer
			t.tween_property(sprite, "rotation", 0.25, 0.15)
			t.tween_property(sprite, "rotation", 0.0, 0.15)
			_hop(t, sprite, base_pos, 8.0, 0.12)
	# Ertrag schon waehrend der Animation zeigen
	var shown := false
	if move["type"] == GameRules.TYPE_HARVEST:
		get_tree().create_timer(0.25).timeout.connect(func(): _show_gain(move, item.get("mine", false)))
		shown = true
	await t.finished
	sprite.position = base_pos
	sprite.scale = base_scale
	sprite.rotation = 0.0
	if not shown:
		_show_gain(move, item.get("mine", false))


func _hop(t: Tween, sprite: Sprite2D, base_pos: Vector2, height: float, time: float) -> void:
	t.tween_property(sprite, "position:y", base_pos.y - height, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_property(sprite, "position:y", base_pos.y, time).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _squash(t: Tween, sprite: Sprite2D, base_scale: Vector2, amount: float, time: float) -> void:
	t.tween_property(sprite, "scale", Vector2(base_scale.x * (1.0 + amount), base_scale.y * (1.0 - amount)), time)
	t.tween_property(sprite, "scale", base_scale, time)


func _harvest_tween(t: Tween, sprite: Sprite2D, action: String, species: String, base_pos: Vector2,
		base_scale: Vector2) -> void:
	match action:
		ResourceConfig.ACT_COLLECT:
			match species:
				"hase":
					for i in 3:
						_hop(t, sprite, base_pos, 14.0, 0.1)
				"igel":
					# einrollen und einmal drehen
					t.tween_property(sprite, "scale", base_scale * 0.8, 0.1)
					t.tween_property(sprite, "rotation", TAU, 0.45)
					t.tween_property(sprite, "scale", base_scale, 0.1)
				"eule", "rabe":
					for i in 3:
						t.tween_property(sprite, "scale:x", base_scale.x * 1.25, 0.08)
						t.tween_property(sprite, "scale:x", base_scale.x, 0.08)
					_hop(t, sprite, base_pos, 6.0, 0.1)
				_:
					# buecken und aufheben
					for i in 2:
						t.tween_property(sprite, "rotation", 0.3, 0.12)
						t.tween_property(sprite, "rotation", 0.0, 0.12)
					_hop(t, sprite, base_pos, 5.0, 0.08)
		ResourceConfig.ACT_FELL:
			# Hacken; der Biber nagt schnell und klein
			var n := 6 if species == "biber" else 3
			var amp := 0.12 if species == "biber" else 0.35
			var time := 0.06 if species == "biber" else 0.12
			for i in n:
				t.tween_property(sprite, "rotation", -amp, time)
				t.tween_property(sprite, "rotation", amp * 0.6, time * 0.7)
			t.tween_property(sprite, "rotation", 0.0, 0.1)
		ResourceConfig.ACT_MINE:
			# Klopfen; der Dachs/Baer schwer, sonst normal
			var heavy := species == "dachs" or species == "baer"
			for i in 3:
				_squash(t, sprite, base_scale, 0.18 if heavy else 0.1, 0.09)
				t.tween_interval(0.05)
		ResourceConfig.ACT_FISH:
			# Angel auswerfen (vorlehnen), warten, hochziehen; Fuchs/Baer springen zu
			if species == "fuchs" or species == "baer":
				t.tween_property(sprite, "rotation", 0.45, 0.2)
				_hop(t, sprite, base_pos, 10.0, 0.12)
				t.tween_property(sprite, "rotation", 0.0, 0.15)
			else:
				t.tween_property(sprite, "rotation", 0.3, 0.25)
				t.tween_interval(0.3)
				t.tween_property(sprite, "rotation", -0.15, 0.12)
				t.tween_property(sprite, "rotation", 0.0, 0.12)
		_:
			_hop(t, sprite, base_pos, 8.0, 0.12)


## Was gesammelt wurde, einmal als aufsteigende Schrift ueber dem Kopf.
## Besondere Funde (Seltenes, Erz, Kraeuter) deutlich hervorgehoben + Konfetti.
func _show_gain(move: Dictionary, mine: bool) -> void:
	var got: Dictionary = move.get("got", {})
	if got.is_empty() or not get_parent().visible:
		return
	var parts: Array = []
	var special := false
	for item in got:
		if int(got[item]) <= 0:
			continue
		parts.append("+%d %s" % [int(got[item]), ResourceConfig.ITEM_NAMES.get(item, item)])
		special = special or ResourceConfig.is_special(item)
	if parts.is_empty():
		return
	last_float_text = "  ".join(parts)
	var label := Label.new()
	label.text = last_float_text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 30 if special else 20)
	label.add_theme_color_override("font_color", SPECIAL_COLOR if special else Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color(0.25, 0.1, 0.0) if special else Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 8 if special else 5)
	label.z_index = 100
	label.reset_size()
	var head := Vector2(6, -125)
	label.position = head - Vector2(label.size.x / 2.0, 0)
	get_parent().add_child(label)
	var t := label.create_tween().set_parallel()
	t.tween_property(label, "position:y", label.position.y - 60.0, 1.6 if special else 1.2).set_ease(Tween.EASE_OUT)
	t.tween_property(label, "modulate:a", 0.0, 0.5).set_delay(1.1 if special else 0.7)
	if special:
		label.scale = Vector2(0.6, 0.6)
		label.pivot_offset = label.size / 2.0
		t.tween_property(label, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_confetti(head + Vector2(0, 20))
		if mine:
			_play_find_sound()
	t.chain().tween_callback(label.queue_free)


func _confetti(at: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.position = at
	p.z_index = 99
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 36
	p.lifetime = 1.0
	p.direction = Vector2.UP
	p.spread = 70.0
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 220.0
	p.gravity = Vector2(0, 380)
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 5.0
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	grad.colors = PackedColorArray([Color(1, 0.3, 0.3), Color(1, 0.85, 0.2), Color(0.3, 0.9, 0.4),
		Color(0.35, 0.6, 1.0), Color(0.85, 0.4, 1.0)])
	p.color_initial_ramp = grad
	get_parent().add_child(p)
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.3).timeout.connect(p.queue_free)


func _play_find_sound() -> void:
	if not ResourceLoader.exists(FIND_SOUND):
		return
	if _find_player == null:
		_find_player = AudioStreamPlayer.new()
		_find_player.stream = load(FIND_SOUND)
		_find_player.volume_db = -6.0
		add_child(_find_player)
	_find_player.play()
