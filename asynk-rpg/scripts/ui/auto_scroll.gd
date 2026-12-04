class_name AutoScroll
extends ScrollContainer
## Scrollbereich, der genau so gross wie sein Inhalt ist, aber nie groesser als
## der sichtbare Bildschirm minus `reserve` (Rand, Panel-Abstaende, Knoepfe
## daneben). Passt der Inhalt nicht, erscheint automatisch die Scrollleiste.
## Prueft bei jeder Fenster-/Skalierungsaenderung und wenn der Inhalt waechst.
## max_size begrenzt zusaetzlich (0 = keine Grenze).
##
## Ziehen zum Scrollen (Finger oder Maus): Wer ueber eine Schwelle hinaus zieht,
## scrollt nur; der Knopf, auf dem der Druck begann, loest dann nicht aus. Ein
## kurzes Tippen ohne Bewegung drueckt den Knopf wie gewohnt.

var reserve := Vector2(64, 64)
var max_size := Vector2.ZERO
var _pending := false
## Laufendes Ziehen: Druck begann in diesem Bereich (und er konnte scrollen).
var _press := false
var _dragging := false
var _press_pos := Vector2.ZERO
var _last_pos := Vector2.ZERO


static func wrap(parent: Node, content: Control, reserve_px := Vector2(64, 64), max_px := Vector2.ZERO) -> AutoScroll:
	var s := AutoScroll.new()
	s.reserve = reserve_px
	s.max_size = max_px
	parent.add_child(s)
	s.add_child(content)
	return s


func _init() -> void:
	horizontal_scroll_mode = SCROLL_MODE_AUTO
	vertical_scroll_mode = SCROLL_MODE_AUTO
	child_entered_tree.connect(_on_child)
	# Eingebautes Touch-Scrollen aus: das Ziehen macht _input selbst (sonst doppelt).
	scroll_deadzone = 1 << 20


func _ready() -> void:
	get_viewport().size_changed.connect(refit)
	refit()


func _on_child(c: Node) -> void:
	if c is Control and not (c is ScrollBar):
		c.minimum_size_changed.connect(refit)
		refit()


func content() -> Control:
	for c in get_children():
		if c is Control and not (c is ScrollBar):
			return c
	return null


func refit() -> void:
	if _pending:
		return
	_pending = true
	_fit.call_deferred()


## Groesse jetzt setzen (Tests rufen das direkt auf).
func fit_now() -> void:
	_pending = true
	_fit()


func _fit() -> void:
	_pending = false
	if not is_inside_tree():
		return
	var c := content()
	if c == null:
		return
	var want := c.get_combined_minimum_size()
	var avail := get_viewport_rect().size - reserve
	if max_size.x > 0.0:
		avail.x = minf(avail.x, max_size.x)
	if max_size.y > 0.0:
		avail.y = minf(avail.y, max_size.y)
	avail = avail.max(Vector2(80, 80))
	var bar := get_v_scroll_bar().get_combined_minimum_size().x
	var sz := Vector2(want.x, minf(want.y, avail.y))
	if want.y > avail.y:
		sz.x += bar  # Platz fuer die senkrechte Leiste
	sz.x = minf(sz.x, avail.x)
	custom_minimum_size = sz
	# Inhalt mindestens so breit wie der Bereich (sonst bleibt er links kleben).
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## Wie weit Finger/Maus wandern darf, damit es noch ein Tipp ist (Pixel).
static func tap_slop() -> float:
	return maxf(10.0, DisplayServer.screen_get_dpi() * 0.08)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		_press = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press = get_global_rect().has_point(event.position) and overflows()
			_dragging = false
			_press_pos = event.position
			_last_pos = event.position
		else:
			_press = false
			_dragging = false
	elif event is InputEventMouseMotion and _press and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		if not _dragging and event.position.distance_to(_press_pos) >= tap_slop():
			_dragging = true
			_last_pos = event.position
			_cancel_buttons(content(), _press_pos)
		if _dragging:
			var d: Vector2 = event.position - _last_pos
			_last_pos = event.position
			scroll_vertical -= int(round(d.y))
			scroll_horizontal -= int(round(d.x))


## Gezogen, nicht getippt: den Knopf unter dem Startpunkt "loslassen", damit er
## beim Loslassen nicht ausloest. Kurz deaktivieren setzt in Godot den
## Druckversuch zurueck (Umschalter behalten ihren Zustand).
func _cancel_buttons(node: Node, pos: Vector2) -> void:
	if node == null:
		return
	for c in node.get_children():
		if c is Control and c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			if c is BaseButton and not c.disabled:
				c.disabled = true
				c.disabled = false
			_cancel_buttons(c, pos)


## true, wenn gerade gescrollt werden muss (Inhalt groesser als der Bereich).
func overflows() -> bool:
	var c := content()
	if c == null:
		return false
	var want := c.get_combined_minimum_size()
	return want.y > custom_minimum_size.y + 0.5 or want.x > custom_minimum_size.x + 0.5
