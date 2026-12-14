class_name Sfx
extends RefCounted
## Kurze Soundeffekte von ueberall: Sfx.play("click"). Die Dateien liegen in
## res://assets/sounds/<name>.wav (erzeugt von tools/gen_sounds.py). Fehlt eine
## Datei, passiert einfach nichts. Abschaltbar in den Einstellungen.
## Die Abspieler haengen an der Wurzel des Baums und ueberleben Szenenwechsel.

const DIR := "res://assets/sounds/"
const POOL := 6
const SETTING := "sfx_on"

## Lautstaerke je Effekt (dB), Rest 0 dB.
const VOLUME := {"step": -14.0, "click": -10.0, "menu_open": -10.0, "error": -6.0}

static var _streams := {}
static var _players: Array = []
static var _next := 0
static var _on := -1
## Zuletzt gespielter Effekt (fuer Tests).
static var last := ""


static func enabled() -> bool:
	if _on < 0:
		_on = 1 if bool(Net.load_setting(SETTING, true)) else 0
	return _on == 1


static func set_enabled(on: bool) -> void:
	_on = 1 if on else 0
	Net.save_setting(SETTING, on)


static func play(sound: String, pitch_jitter := 0.06) -> void:
	last = sound
	if not enabled():
		return
	var stream := _stream(sound)
	if stream == null:
		return
	var p := _player()
	if p == null:
		return
	p.stream = stream
	p.volume_db = VOLUME.get(sound, 0.0)
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	if p.is_inside_tree():
		p.play()
	else:
		# Neu angelegt: haengt erst am Ende des Frames im Baum.
		p.ready.connect(p.play, CONNECT_ONE_SHOT)


## Passender Effekt zu einem Spielzug ("" = keiner).
static func for_move(move: Dictionary) -> String:
	match str(move.get("type", "")):
		GameRules.TYPE_HARVEST:
			match str(move.get("action", "")):
				ResourceConfig.ACT_FELL:
					return "chop"
				ResourceConfig.ACT_MINE:
					return "mine"
				ResourceConfig.ACT_FISH:
					return "fish"
			return "collect"
		GameRules.TYPE_GIFT, GameRules.TYPE_TRADE, GameRules.TYPE_STORE, GameRules.TYPE_PICKUP, \
				GameRules.TYPE_ACCEPT, GameRules.TYPE_QUEST:
			return "coins"
	return ""


static func _stream(sound: String) -> AudioStream:
	if not _streams.has(sound):
		var path := DIR + sound + ".wav"
		_streams[sound] = load(path) if ResourceLoader.exists(path) else null
	return _streams[sound]


static func _player() -> AudioStreamPlayer:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	_players = _players.filter(func(p): return is_instance_valid(p))
	if _players.size() < POOL:
		for q in _players:
			if q.is_inside_tree() and not q.playing:
				return q
		var p := AudioStreamPlayer.new()
		tree.root.add_child.call_deferred(p)
		_players.append(p)
		return p
	_next = (_next + 1) % _players.size()
	return _players[_next]
