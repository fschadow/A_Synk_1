class_name WeatherView
extends Node
## Zeigt das Wetter der aktuellen Runde: Farbstimmung ueber der Welt, Regen
## und Schnee als Partikel, Nebel als Schleier. Aendert den Spielstand nie.

const TINT := {
	"": Color.WHITE, Weather.SUN: Color.WHITE, Weather.RAIN: Color(0.82, 0.86, 0.95),
	Weather.STORM: Color(0.66, 0.7, 0.8), Weather.SNOW: Color(0.94, 0.96, 1.0),
	Weather.BLIZZARD: Color(0.84, 0.87, 0.95), Weather.FOG: Color(0.9, 0.9, 0.93),
	Weather.DROUGHT: Color(1.0, 0.95, 0.82),
}

var current := ""
var _session: GameSession
var _modulate: CanvasModulate
var _layer: CanvasLayer
var _rain: CPUParticles2D
var _snow: CPUParticles2D
var _fog: ColorRect


func _ready() -> void:
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	_modulate = CanvasModulate.new()
	add_child(_modulate)
	_layer = CanvasLayer.new()
	_layer.layer = 1
	add_child(_layer)
	_fog = ColorRect.new()
	_fog.color = Color(0.92, 0.94, 0.96, 0.22)
	_fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_fog)
	_rain = _particles(_streak(), 260, 0.9, Vector2(-80, 900), Color(0.75, 0.85, 1.0, 0.7))
	_snow = _particles(_flake(), 180, 4.0, Vector2(-20, 90), Color(1, 1, 1, 0.9))
	_snow.spread = 25.0
	_apply("")
	if _session:
		_session.game_started.connect(func(s): _apply(s.weather()))
		_session.turn_started.connect(func(_p, s): _apply(s.weather()))


func _particles(tex: Texture2D, amount: int, lifetime: float, velocity: Vector2, color: Color) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = tex
	p.amount = amount
	p.lifetime = lifetime
	p.preprocess = lifetime
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.direction = velocity.normalized()
	p.spread = 4.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = velocity.length() * 0.8
	p.initial_velocity_max = velocity.length() * 1.1
	p.color = color
	p.emitting = false
	_layer.add_child(p)
	return p


func _process(_delta: float) -> void:
	# Partikel ueber den ganzen Bildschirm verteilen (auch nach Groessenaenderung)
	var size := get_viewport().get_visible_rect().size
	for p in [_rain, _snow]:
		p.position = Vector2(size.x * 0.5, -20)
		p.emission_rect_extents = Vector2(size.x * 0.6, 10)


func _apply(weather: String) -> void:
	current = weather
	_modulate.color = TINT.get(weather, Color.WHITE)
	_rain.emitting = weather == Weather.RAIN or weather == Weather.STORM
	_rain.amount = 420 if weather == Weather.STORM else 260
	_snow.emitting = weather == Weather.SNOW or weather == Weather.BLIZZARD
	_snow.initial_velocity_min = 260.0 if weather == Weather.BLIZZARD else 70.0
	_snow.initial_velocity_max = 340.0 if weather == Weather.BLIZZARD else 110.0
	_fog.visible = weather == Weather.FOG or weather == Weather.BLIZZARD


static func _streak() -> Texture2D:
	var img := Image.create(3, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 3:
			img.set_pixel(x, y, Color(1, 1, 1, (1.0 if x == 1 else 0.4) * y / 16.0))
	return ImageTexture.create_from_image(img)


static func _flake() -> Texture2D:
	var img := Image.create(6, 6, false, Image.FORMAT_RGBA8)
	for y in 6:
		for x in 6:
			var d := Vector2(x - 2.5, y - 2.5).length()
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d / 3.0, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)
