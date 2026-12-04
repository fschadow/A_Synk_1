extends Node
## Autoload "UiScale": macht Knoepfe, Leisten und Dialoge auf jedem Geraet
## ungefaehr gleich gross (in Millimetern), statt sie nur mit der Fenstergroesse
## zu strecken. Alle UIs sind in Basis-Pixeln gebaut (Basisfenster 1280x720);
## hier wird ausgerechnet, wie viele echte Pixel ein Basis-Pixel bekommt, und
## das ueber content_scale_factor eingestellt.
##
## - Handy (Android): 1 Basis-Pixel = 1/160 Zoll (wie Android-"dp")
## - PC: 1 Basis-Pixel = 1/96 Zoll (Windows-Standard, folgt der Windows-Skalierung)
## - Browser: 1 Basis-Pixel = 1 CSS-Pixel (der Browser rechnet schon passend)
## Damit Menues noch passen, sieht man immer mindestens MIN_SHORT x MIN_LONG
## Basis-Pixel; auf sehr kleinen Bildschirmen wird also etwas kleiner skaliert.
## Dazu kommt die eigene Stufe des Spielers (50–150 %, in settings.cfg).

## Die Karte soll nicht mitwachsen: Kameras multiplizieren ihren Zoom mit
## world_factor() und bei Aenderung mit new_world / old_world.
signal changed(old_world: float, new_world: float)

const SETTINGS := "user://settings.cfg"
## Bereich und Raster der eigenen Stufe (Schieberegler in den Einstellungen).
const MIN_USER := 0.5
const MAX_USER := 1.5
const STEP_USER := 0.05
## Mindestens sichtbare Basis-Pixel (kurze / lange Bildschirmseite).
const MIN_SHORT := 540.0
const MIN_LONG := 800.0

## Echte Pixel pro Basis-Pixel (zuletzt angewendet).
var scale := 1.0
## Stufe des Spielers (1.0 = 100 %).
var user_factor := 1.0
var _world := 1.0


func _ready() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	user_factor = clampf(float(cfg.get_value("ui", "scale", 1.0)), MIN_USER, MAX_USER)
	get_tree().root.size_changed.connect(apply)
	apply()


## Rein rechnerisch (testbar): echte Pixel pro Basis-Pixel.
## platform: "android"/"ios", "web" oder anderes (PC).
static func compute(window: Vector2, dpi: float, platform: String, user: float = 1.0) -> float:
	if dpi <= 0.0:
		dpi = 96.0
	var phys: float
	match platform:
		"android", "ios":
			phys = dpi / 160.0
		_:
			phys = dpi / 96.0  # PC: Windows-DPI; Browser: devicePixelRatio * 96
	var short_side := minf(window.x, window.y)
	var long_side := maxf(window.x, window.y)
	var fit := minf(short_side / MIN_SHORT, long_side / MIN_LONG)
	return maxf(0.25, minf(phys, fit) * user)


static func platform_name() -> String:
	if OS.has_feature("web"):
		return "web"
	if OS.has_feature("android"):
		return "android"
	if OS.has_feature("ios"):
		return "ios"
	return "pc"


## Neu ausrechnen und anwenden (bei Start, Fenstergroesse, neuer Stufe).
func apply() -> void:
	var root := get_tree().root
	var win := Vector2(root.size)
	if win.x <= 0.0 or win.y <= 0.0 or DisplayServer.get_name() == "headless":
		return
	var dpi := float(DisplayServer.screen_get_dpi())
	var wanted := compute(win, dpi, platform_name(), user_factor)
	# canvas_items + expand streckt schon selbst um min(Fenster / Basis);
	# content_scale_factor macht daraus den gewuenschten Wert.
	var base := Vector2(root.content_scale_size)
	var auto := 1.0
	if base.x > 0.0 and base.y > 0.0:
		auto = minf(win.x / base.x, win.y / base.y)
	root.content_scale_factor = wanted / auto
	scale = wanted
	# Ohne Ausgleich waere die Karte um content_scale_factor groesser als
	# frueher (Strecken nur nach Fenstergroesse).
	var world := auto / wanted
	if not is_equal_approx(world, _world):
		var old := _world
		_world = world
		changed.emit(old, world)


## Faktor fuer den Kamera-Zoom, damit die Karte wie ohne UI-Skalierung aussieht.
func world_factor() -> float:
	return _world


func set_user_factor(f: float) -> void:
	user_factor = clampf(snappedf(f, STEP_USER), MIN_USER, MAX_USER)
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("ui", "scale", user_factor)
	cfg.save(SETTINGS)
	apply()


## Naechste Stufe (dir = +1 groesser, -1 kleiner), je STEP_USER.
func step(dir: int) -> void:
	set_user_factor(user_factor + dir * STEP_USER)
