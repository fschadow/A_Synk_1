class_name TileMenu
extends PanelContainer
## Kleines Kontextmenue an einem Feld (Auswahl-Modus): alle Aktionen, die dort
## moeglich sind, touchgross. Nicht moegliche Aktionen sind ausgegraut (mit
## Sperr-Zeichen) und nennen beim Antippen den Grund. Die Eintraege kommen aus GameRules.actions_at; das Menue
## meldet nur die Wahl (chosen), ausgefuehrt wird in der Welt. Ein normales
## Control (kein Popup-Fenster), damit es mit der UI-Skalierung mitgeht; ein
## Tipp daneben schliesst es (macht die Welt).

signal chosen(entry: Dictionary, cell: Vector2i)
## Ein ausgegrauter Eintrag wurde angetippt: Grund, warum es nicht geht.
signal refused(reason: String)

const BLOCKED_ICON := preload("res://assets/icons/blocked.svg")

var cell := Vector2i.ZERO
var _box: VBoxContainer
var _title: Label
var _scroll: AutoScroll
var _why: Label
var _why_row: HBoxContainer
var _title_icon: TextureRect
var _refused := false
## Bildgroesse der Aktionsbilder in den Knoepfen (Bild-/Beides-Modus).
const PX := 36
const SMALL := 28
const COST_PX := 20
const RED := Color(1.0, 0.45, 0.4)


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = MenuStyle.PANEL_COLOR
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	# Viele Eintraege auf kleinem Bildschirm: scrollbar statt abgeschnitten.
	_scroll = MenuStyle.scroll(self, _box, Vector2(36, 36))
	_title = Label.new()
	_title.add_theme_color_override("font_color", MenuStyle.ACCENT)
	_box.add_child(_title)
	_title_icon = TextureRect.new()
	_title_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_title_icon.custom_minimum_size = Vector2(PX, PX)
	_title_icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_title_icon.visible = false
	_box.add_child(_title_icon)
	# Moduswechsel (Einstellungen): Menue ist nicht mehr passend gebaut, also zu.
	Anzeige.changed.connect(close)


## Menue mit diesen Eintraegen an der Bildschirmposition oeffnen.
## title_icon = Bildname fuer die Titelzeile im Bild-Modus ("" = nur Text).
func open(entries: Array, at_cell: Vector2i, screen_pos: Vector2, title: String = "", title_icon := "") -> void:
	cell = at_cell
	Sfx.play("menu_open")
	_refused = false
	for c in _box.get_children():
		if c != _title and c != _title_icon:
			_box.remove_child(c)
			c.queue_free()
	_title.text = title
	var icon_tex := Icons.tex(title_icon)
	_title_icon.texture = icon_tex
	_title_icon.tooltip_text = title
	_title_icon.mouse_filter = Control.MOUSE_FILTER_PASS
	_title_icon.visible = icon_tex != null and Anzeige.shows_icon()
	_title.visible = title != "" and (Anzeige.shows_text() or not _title_icon.visible)
	if entries.is_empty():
		var l := Label.new()
		l.text = "Hier gibt es nichts zu tun"
		l.modulate = MenuStyle.TEXT_DIM
		if Anzeige.shows_icon():
			var row := Anzeige.label("st_nein", l.text, PX, 18, MenuStyle.TEXT_DIM)
			_box.add_child(row)
			l.free()
		else:
			_box.add_child(l)
	var inv := _inventory()
	for e in entries:
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 20)
		MenuStyle.touch(b)
		b.custom_minimum_size.x = 240
		b.set_meta("id", e["id"])
		b.set_meta("enabled", e["enabled"])
		var content: Control = _content(e, inv) if Anzeige.shows_icon() else null
		if content != null:
			_pictured(b, e, content)
		else:
			b.text = e["text"]
		if e["enabled"]:
			b.pressed.connect(func():
				close()
				chosen.emit(e, cell))
		else:
			# Nicht moeglich: ausgegraut mit Sperr-Zeichen; Antippen nennt den Grund
			# (am PC auch als Tooltip). Das Menue bleibt offen.
			if content == null:
				b.icon = BLOCKED_ICON
				b.expand_icon = false
				b.add_theme_constant_override("icon_max_width", 22)
			b.modulate = Color(1, 1, 1, 0.55)
			b.tooltip_text = e.get("reason", "")
			b.pressed.connect(func(): _refuse(str(e.get("reason", ""))))
		_box.add_child(b)
	_why_row = HBoxContainer.new()
	_why_row.add_theme_constant_override("separation", 6)
	_why_row.visible = false
	_box.add_child(_why_row)
	var why_icon := TextureRect.new()
	why_icon.texture = Icons.tex("st_nein")
	why_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	why_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	why_icon.custom_minimum_size = Vector2(PX, PX)
	why_icon.visible = Anzeige.shows_icon() and why_icon.texture != null
	_why_row.add_child(why_icon)
	_why = Label.new()
	_why.add_theme_font_size_override("font_size", 16)
	_why.modulate = Color(1, 0.75, 0.5)
	_why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_why.custom_minimum_size.x = 240
	_why.visible = false
	_why_row.add_child(_why)
	# Neben dem Finger oeffnen, aber im Fenster bleiben.
	size = Vector2.ZERO
	visible = true
	_scroll.fit_now()
	var sz := get_combined_minimum_size()
	var vp := get_viewport_rect().size
	var pos := screen_pos + Vector2(16, -16)
	pos.x = clampf(pos.x, 8, maxf(8, vp.x - sz.x - 8))
	pos.y = clampf(pos.y, 8, maxf(8, vp.y - sz.y - 8))
	position = pos


func _refuse(reason: String) -> void:
	if reason == "":
		reason = "Geht hier nicht"
	_why.text = reason
	_refused = true
	# Bild-Modus: nur das Verbots-Zeichen (Grund als Tooltip), sonst auch der Text.
	_why.visible = Anzeige.shows_text() or not Anzeige.shows_icon()
	_why_row.tooltip_text = reason
	_why_row.visible = true
	refused.emit(reason)


## Grund der zuletzt angetippten gesperrten Aktion ("" = keiner).
func refusal_text() -> String:
	return _why.text if _why != null and _refused else ""


func close() -> void:
	visible = false


## true, wenn der Bildschirmpunkt auf dem offenen Menue liegt.
func covers(screen_pos: Vector2) -> bool:
	return visible and get_global_rect().has_point(screen_pos)


## Fuer Tests: Eintrag mit dieser id waehlen (als waere er angetippt worden).
func choose(id: String) -> bool:
	for b in _box.get_children():
		if b is Button and b.get_meta("enabled", false) and b.get_meta("id", "") == id:
			b.pressed.emit()
			return true
	return false


# --- Bild-Modus: Eintraege als Bildknoepfe ---

## Inventar des Betrachters (leer, wenn es keinen Spielstand gibt).
func _inventory() -> Dictionary:
	var st := _state()
	if st == null:
		return {}
	var who := Net.viewer(st)
	if who < 0 or who >= st.players.size():
		return {}
	return st.players[who].get("inv", {})


## Bildinhalt (Aktionsbild, Objekt, Kosten) fuer einen Eintrag; null = kein Bild
## bekannt (dann bleibt es beim Text).
func _content(e: Dictionary, inv: Dictionary) -> Control:
	var action := str(e.get("action", ""))
	var target := str(e.get("target", ""))
	var item := str(e.get("item", ""))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	var lead := ""
	match action:
		ResourceConfig.ACT_WALK:
			lead = "feet"
			var turns := _turns_in(str(e.get("text", "")))
			if turns > 1:
				row.add_child(_picture("feet", PX))
				row.add_child(Anzeige.count("st_mond", turns, "Runden", COST_PX + 4, 18, Color.WHITE))
				lead = ""
		"build":
			lead = Icons.action("build")
			var b := Icons.building(target)
			if Icons.has(b):
				row.add_child(_picture(lead, SMALL))
				row.add_child(_picture(b, PX))
				row.add_child(_cost_row(Buildings.info(target).get("cost", {}), inv))
				lead = ""
		"craft":
			lead = Icons.action("craft")
			var obj := ""
			var cost := {}
			match item:
				"vehicle":
					obj = Icons.vehicle(target)
					cost = Vehicles.info(target).get("cost", {})
				"gear":
					obj = Icons.craft(target)
					cost = Equipment.info(target).get("cost", {})
				_:
					obj = Icons.craft(target)
					cost = Crafting.info(target).get("cost", {})
			if Icons.has(obj):
				row.add_child(_picture(lead, SMALL))
				row.add_child(_picture(obj, PX))
				row.add_child(_cost_row(cost, inv))
				lead = ""
		"attack":
			lead = Icons.action("attack")
			var st := _state()
			if st != null and st.gegner.has(target):
				var ic := Icons.enemy(str(st.gegner[target].get("kind", "")))
				if Icons.has(ic):
					row.add_child(_picture(lead, PX))
					row.add_child(_picture(ic, PX))
					lead = ""
		GameRules.ACT_INVESTIGATE:
			lead = "akt_untersuchen"
			var site := _kind_of(target)
			if site != "" and Icons.has(Icons.place(site)):
				row.add_child(_picture(lead, SMALL))
				row.add_child(_picture(Icons.place(site), PX))
				lead = ""
		"village":
			lead = "ui_dorf"
		"project":
			var pid := str(e.get("project", ""))
			if Icons.has(Icons.project(pid)):
				row.add_child(_picture(Icons.action("build"), SMALL))
				row.add_child(_picture(Icons.project(pid), PX))
				if item != "":
					row.add_child(_cost_row({item: int(e.get("amount", 1))}, inv))
			else:
				lead = "ui_dorf"
		"vorrat":
			lead = Icons.action("store")
			if item != "":
				row.add_child(_picture(lead, SMALL))
				row.add_child(_cost_row({item: int(e.get("amount", 1))}, inv))
				lead = ""
		"store":
			lead = "ui_lager"
		"info":
			lead = "ui_info"
		ResourceConfig.ACT_COLLECT, ResourceConfig.ACT_FELL, ResourceConfig.ACT_MINE, ResourceConfig.ACT_FISH:
			lead = Icons.action(action)
			var items: Array = []
			if item != "":
				items = [item]
			elif action == ResourceConfig.ACT_FELL:
				items = [ResourceConfig.HOLZ]
			elif action == ResourceConfig.ACT_COLLECT:
				var kind := _kind_of(target)
				var st2 := _state()
				if kind != "" and st2 != null:
					items = GameRules.collect_items(st2, kind)
			if not items.is_empty():
				row.add_child(_picture(lead, PX))
				for it in items:
					row.add_child(_picture(Icons.item(it), SMALL))
				lead = ""
	if lead != "":
		if not Icons.has(lead):
			row.free()
			return null
		row.add_child(_picture(lead, PX))
	if row.get_child_count() == 0:
		row.free()
		return null
	if not bool(e.get("enabled", true)):
		row.add_child(_picture("st_schloss", SMALL))
	if Anzeige.shows_text():
		var l := Label.new()
		l.text = str(e.get("text", ""))
		l.add_theme_font_size_override("font_size", 20)
		row.add_child(l)
	return row


## Bild fuer den Knopf: Inhalt einsetzen, Mindestgroesse daraus (>= Touch-Mass).
func _pictured(b: Button, e: Dictionary, content: Control) -> void:
	b.text = ""
	b.tooltip_text = str(e.get("text", ""))
	_ignore_mouse(content)
	b.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 12
	content.offset_right = -12
	content.offset_top = 4
	content.offset_bottom = -4
	var m := content.get_combined_minimum_size()
	b.custom_minimum_size = Vector2(maxf(m.x + 28.0, 120.0), maxf(m.y + 10.0, MenuStyle.TOUCH_MIN + 4.0))


func _picture(icon: String, px: int) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = Icons.tex(icon)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(px, px)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return tr


## Kosten als Bildreihen je Rohstoff; fehlende Rohstoffe rot getoent.
func _cost_row(cost: Dictionary, inv: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for it in cost:
		var n := int(cost[it])
		var lack := int(inv.get(it, 0)) < n
		row.add_child(Anzeige.count(Icons.item(it), n, ResourceConfig.ITEM_NAMES.get(it, it), COST_PX, 16,
			RED if lack else Color.WHITE, RED if lack else Color.WHITE))
	return row


func _ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)


func _session() -> GameSession:
	return get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession if is_inside_tree() else null


func _state() -> GameState:
	var ses := _session()
	return ses.state if ses != null else null


## Art des Feldobjekts mit dieser Id ("" = unbekannt).
func _kind_of(id: String) -> String:
	var ses := _session()
	if ses == null or ses.objects == null or id == "":
		return ""
	return ses.objects.kind(id)


## Rundenzahl aus "Hinlaufen (3 Runden)" (1, wenn keine Angabe).
func _turns_in(text: String) -> int:
	var i := text.find("(")
	if i < 0:
		return 1
	return maxi(1, int(text.substr(i + 1)))
