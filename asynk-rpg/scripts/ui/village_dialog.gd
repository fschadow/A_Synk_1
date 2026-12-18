class_name VillageDialog
extends Control
## Dialog bei einem Tier-Stamm: Portraet, Beziehung, Beduerfnis der Jahreszeit,
## Auftrag, Geschenke, Handel, Vorraete (Verbuendete) und Begleiter.
## Alles fuer den Spieler, der gerade dran ist; Zuege gehen an die GameSession.

const PORTRAITS := preload("res://assets/npc/Portraits.png")
const Kit := preload("res://scripts/ui/dialog_bild.gd")
## Jahreszeit (0..3) -> Bildname-Teil (Icons.season)
const SEASON_IDS := ["fruehling", "sommer", "herbst", "winter"]

var _session: GameSession
var _village_id := ""
var _portrait: TextureRect
var _title: Label
var _subtitle: Label
var _greeting: Label
var _relation: Label
var _relation_icons: HBoxContainer
var _bar: ProgressBar
var _need: Label
var _need_icons: HFlowContainer
var _quest: Label
var _quest_icons: HFlowContainer
var _give: Button
var _gifts: HFlowContainer
var _trades: VBoxContainer
var _trade_hearts: Control
var _pickup: Button
var _pickup_row: HBoxContainer
var _pickup_items: HBoxContainer
var _companion: Label
var _comp_icons: HBoxContainer
var _recruit: Button
var _close_button: Button
var _status: Label
var _status_row: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 600  # ueber Rohstoffleiste und Aktionsleiste
	visible = false
	_build()
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.move_applied.connect(func(_m, _s): if visible: _refresh())
		_session.turn_started.connect(func(_p, _s): if visible: _refresh())
		_session.move_rejected.connect(func(r): if visible: Kit.say(_status_row, r))


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: close())
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("f3e8d0")
	style.border_color = Color("6b4428")
	style.set_border_width_all(4)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.custom_minimum_size.x = 640
	# Passt der Inhalt nicht auf den Bildschirm, wird er scrollbar.
	MenuStyle.scroll(panel, row, Vector2(60, 60), Vector2(0, 600))
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(150, 150)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_portrait)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	_title = _label(col, 22, Color("5a3b2a"))
	_subtitle = _label(col, 14, Color("7a5a44"))
	_greeting = _label(col, 16, Color("2d1d14"))
	var relation_row := HBoxContainer.new()
	relation_row.add_theme_constant_override("separation", 8)
	col.add_child(relation_row)
	_relation_icons = HBoxContainer.new()
	_relation_icons.add_theme_constant_override("separation", 8)
	relation_row.add_child(_relation_icons)
	_relation = _label(relation_row, 16, Color("2d1d14"))
	_relation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar = ProgressBar.new()
	_bar.min_value = -100
	_bar.max_value = 100
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 12)
	col.add_child(_bar)
	_need_icons = _flow(col)
	_need = _label(col, 15, Color("7a3a1a"))
	col.add_child(HSeparator.new())
	_quest_icons = _flow(col)
	_quest = _label(col, 15, Color("2d1d14"))
	_give = _button(col, "Auftrag abgeben", func(): _session.request_quest(_village_id), "akt_auftrag")
	col.add_child(HSeparator.new())
	col.add_child(Anzeige.label("akt_geschenk", "Geschenk machen (je 1 Stück):", 32, 15, Color("5a3b2a")))
	_gifts = HFlowContainer.new()
	_gifts.add_theme_constant_override("h_separation", 6)
	_gifts.add_theme_constant_override("v_separation", 6)
	col.add_child(_gifts)
	var trade_head := Anzeige.label("akt_handeln", "Handel (ab „freundlich“):", 32, 15, Color("5a3b2a"))
	# Bildmodus: zwei Herzen = ab "freundlich"
	_trade_hearts = Anzeige.pips("st_herz", "st_herz_leer", 2, 4, 20)
	trade_head.add_child(_trade_hearts)
	col.add_child(trade_head)
	_trades = VBoxContainer.new()
	col.add_child(_trades)
	_pickup_row = HBoxContainer.new()
	_pickup_row.add_theme_constant_override("separation", 8)
	col.add_child(_pickup_row)
	_pickup = _button(_pickup_row, "Vorräte abholen", func(): _session.request_tribe(GameRules.TYPE_PICKUP, _village_id), "akt_holen")
	_pickup_items = HBoxContainer.new()
	_pickup_items.add_theme_constant_override("separation", 6)
	_pickup_row.add_child(_pickup_items)
	_comp_sep = HSeparator.new()
	col.add_child(_comp_sep)
	var comp_row := HBoxContainer.new()
	comp_row.add_theme_constant_override("separation", 8)
	col.add_child(comp_row)
	_comp_row = comp_row
	_comp_icons = HBoxContainer.new()
	_comp_icons.add_theme_constant_override("separation", 8)
	comp_row.add_child(_comp_icons)
	_companion = _label(comp_row, 15, Color("2d1d14"))
	_companion.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recruit = _button(col, "Begleiter rekrutieren", _on_recruit, "ui_team")
	_status_row = Kit.status_row(Color("a0402a"), 15)
	_status = Kit.status_label(_status_row)
	col.add_child(_status_row)
	_close_button = _button(col, "Schließen", close, "ui_zurueck")
	_on_mode()
	Anzeige.changed.connect(_on_mode)


## Kindermodus: Begleiter und Beziehungs-Balken aus (Teile hier gemerkt).
var _comp_sep: HSeparator
var _comp_row: HBoxContainer


## Kindermodus: grosse Bildknoepfe (64 px).
func _kid_size(b: Button) -> void:
	if Anzeige.kinder and Anzeige.shows_icon():
		b.custom_minimum_size = Vector2(64, 64)
		b.add_theme_constant_override("icon_max_width", 48)


func _label(parent: Container, size: int, color: Color) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _flow(parent: Container) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 4)
	f.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(f)
	return f


func _button(parent: Container, text: String, action: Callable, icon := "") -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 16)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(action)
	if icon != "":
		Anzeige.apply(b, icon, text, 36)
	parent.add_child(b)
	return b


## Anzeige-Modus gewechselt: feste Teile anpassen, offenen Dialog neu aufbauen.
func _on_mode() -> void:
	var texts := Anzeige.shows_text()
	for l in [_title, _subtitle, _greeting]:
		l.visible = texts
	_trade_hearts.visible = Anzeige.shows_icon()
	for b in [_give, _pickup, _recruit, _close_button]:
		Kit.fit(b)
	Kit.sync(_status_row)
	if visible and _session:
		_refresh()


func open(village_id: String) -> void:
	_village_id = village_id
	var kind := _session.objects.kind(village_id)
	var atlas := AtlasTexture.new()
	atlas.atlas = PORTRAITS
	atlas.region = Rect2(Villages.animal_index(kind) * 256, 0, 256, 256)
	_portrait.texture = atlas
	Kit.say(_status_row, "")
	visible = true
	_refresh()


func close() -> void:
	visible = false


## Fehlergrund eines Stammes-Zugs ("" = geht), ohne ihn auszufuehren.
func _check(type: String, extra := {}) -> String:
	var state := _session.state
	if not Net.controls(state.current_player):
		return "%s ist gerade nicht dran." % state.current()["name"]
	var mv := GameRules.make_tribe_move(state, _session.objects, type, _village_id, extra)
	return GameRules.validate(state, _session.map, mv, _session.objects)


func _refresh() -> void:
	var state := _session.state
	var kind := _session.objects.kind(_village_id)
	var a := Villages.animal(kind)
	var me := state.current()
	var i := state.current_player
	var icons := Anzeige.shows_icon()
	var texts := Anzeige.shows_text()
	_title.text = "%s (%s)" % [a["tribe"], a["people"]]
	_subtitle.text = "%s · Anführung: %s · %s" % [a["village"], a["name"], a["focus"]]
	_greeting.text = "„%s“" % a["greeting"]
	# Bildmodus: Name und Gruss stehen nur als Tooltip am Portraet
	_portrait.tooltip_text = "%s\n%s\n%s" % [_title.text, _subtitle.text, _greeting.text]
	_portrait.mouse_filter = Control.MOUSE_FILTER_PASS
	var rel := Diplomacy.relation(state, i, _village_id, kind)
	_relation.text = "Beziehung zu %s: %s (%d)" % [me["name"], Diplomacy.level_name(rel), rel]
	_relation.visible = texts
	Kit.clear(_relation_icons)
	if icons:
		_relation_icons.add_child(Kit.face_rect(me, 40))
		_relation_icons.add_child(Kit.hearts(rel, 26))
	_relation_icons.tooltip_text = _relation.text
	_bar.value = rel
	var want := Diplomacy.need(state, kind)
	var got := Diplomacy.need_delivered(state, i, _village_id)
	var need_ok := not want.is_empty() and Diplomacy.need_fulfilled(state, i, _village_id, kind)
	if want.is_empty():
		_need.text = "Gerade brauchen sie nichts Besonderes."
	else:
		var parts := []
		for item in want:
			parts.append("%s %d/%d" % [ResourceConfig.ITEM_NAMES[item], mini(int(got.get(item, 0)), want[item]), want[item]])
		var season_name: String = Terrain.SEASON_NAMES[state.season()]
		_need.text = "Im %s brauchen sie: %s%s" % [season_name, ", ".join(parts),
			"  ✓" if need_ok else "  (Geschenke davon zählen doppelt)"]
	# Diplomat Stufe 3: schon die naechste Jahreszeit kennen
	var next := Diplomacy.next_need(state, kind)
	var see_next := Specs.level(state, i, Specs.DIPLOMAT) >= 3 and not next.is_empty()
	if see_next:
		_need.text += "\nIm %s werden sie brauchen: %s" % [Terrain.SEASON_NAMES[(state.season() + 1) % 4],
			Villages.items_text(next)]
	_need.visible = texts
	_need_icons.visible = icons
	_need_icons.tooltip_text = _need.text
	Kit.clear(_need_icons)
	if icons:
		_need_icons.add_child(Kit.rect(Icons.season(SEASON_IDS[state.season()]), 36, Terrain.SEASON_NAMES[state.season()]))
		if want.is_empty():
			_need_icons.add_child(Kit.rect("st_ok", 28, "Gerade brauchen sie nichts Besonderes."))
		else:
			for item in want:
				_need_icons.add_child(Kit.progress(item, mini(int(got.get(item, 0)), int(want[item])), int(want[item]), 24))
			if need_ok:
				_need_icons.add_child(Kit.rect("st_ok", 28, "erfüllt"))
		if see_next:
			_need_icons.add_child(Kit.rect("ui_weiter", 24))
			_need_icons.add_child(Kit.rect(Icons.season(SEASON_IDS[(state.season() + 1) % 4]), 32,
				Terrain.SEASON_NAMES[(state.season() + 1) % 4]))
			_need_icons.add_child(Kit.cost_row(next, null, 22))
	# Auftrag
	var q := Villages.current_quest(state, kind, i)
	Kit.clear(_quest_icons)
	if q.is_empty():
		_quest.text = "Danke für deine Hilfe, %s! Mehr Aufträge gibt es bald." % me["name"]
		_give.visible = false
		if icons:
			_quest_icons.add_child(Kit.rect("st_ok", 32, _quest.text))
	else:
		_quest.text = "Auftrag: %s\nGesucht: %s · Belohnung: %s (+Beziehung)" % [
			q["text"], Villages.items_text(q["want"]), Villages.items_text(q["reward"])]
		var lost := GameRules.quest_overflow(state, i, q)
		if not lost.is_empty():
			_quest.text += "\n⚠ Zu viel zum Tragen: %s gehen verloren (vorher ins Lager bringen?)" % Villages.items_text(lost)
		if icons:
			# gesucht (fehlende Menge rot), dann Belohnung plus Beziehungs-Herz
			_quest_icons.add_child(Kit.cost_row(q["want"], me["inv"], 26))
			_quest_icons.add_child(Kit.rect("ui_weiter", 26))
			_quest_icons.add_child(Kit.cost_row(q["reward"], null, 26))
			_quest_icons.add_child(Kit.rect("st_herz", 26, "+Beziehung"))
			if not lost.is_empty():
				_quest_icons.add_child(Kit.rect("st_voll", 32, "Zu viel zum Tragen"))
				_quest_icons.add_child(Kit.cost_row(lost, null, 22))
		_give.visible = true
		var move := GameRules.make_quest(state, _session.objects, _village_id)
		var err := str(move.get("error", ""))
		if err == "":
			err = GameRules.validate(state, _session.map, move, _session.objects)
		if not Net.controls(i):
			err = "nicht dran"
		_give.disabled = err != ""
		_give.tooltip_text = err if err != "" else str(_give.get_meta("an_text"))
	_quest.visible = texts
	_quest_icons.visible = icons
	_quest_icons.tooltip_text = _quest.text
	# Geschenke: alles, was der Spieler dabei hat
	Kit.clear(_gifts)
	for item in ResourceConfig.ITEMS:
		if me["inv"][item] <= 0:
			continue
		var points := Diplomacy.gift_points(state, i, _village_id, kind, item, 1)
		var it: String = item
		var gift_text := "%s (+%d)" % [ResourceConfig.ITEM_NAMES[item], points]
		var b := _button(_gifts, gift_text if texts else "+%d" % points,
			func(): _session.request_tribe(GameRules.TYPE_GIFT, _village_id, {"item": it, "amount": 1}))
		b.disabled = _check(GameRules.TYPE_GIFT, {"item": item, "amount": 1}) != ""
		b.icon = MenuStyle.item_texture(item)
		b.expand_icon = icons
		b.add_theme_constant_override("icon_max_width", 36 if icons else 22)
		if icons:
			b.tooltip_text = gift_text
			Kit.fit(b)
			_kid_size(b)
	if _gifts.get_child_count() == 0:
		if icons:
			_gifts.add_child(Kit.rect("st_nein", 36, "Du hast nichts dabei."))
		if texts:
			_label(_gifts, 14, Color("7a5a44")).text = "Du hast nichts dabei."
	# Handel
	Kit.clear(_trades)
	var list := Diplomacy.trades(kind)
	for idx in list.size():
		var t: Dictionary = list[idx]
		var n: int = idx
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_trades.add_child(row)
		var trade_text := "%s  →  %s" % [Villages.items_text(t["give"]), Villages.items_text(t["get"])]
		var b := _button(row, trade_text,
			func(): _session.request_tribe(GameRules.TYPE_TRADE, _village_id, {"index": n}),
			"akt_handeln")
		var err := _check(GameRules.TYPE_TRADE, {"index": idx})
		b.disabled = err != ""
		if err != "" or not icons:
			b.tooltip_text = err
		if icons:
			Kit.fit(b)
			_kid_size(b)
			# geben (fehlende Menge rot) -> bekommen
			var flow := HFlowContainer.new()
			flow.add_theme_constant_override("h_separation", 8)
			flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			flow.mouse_filter = Control.MOUSE_FILTER_PASS
			flow.tooltip_text = trade_text
			flow.add_child(Kit.cost_row(t["give"], me["inv"], 24))
			flow.add_child(Kit.rect("ui_weiter", 24))
			flow.add_child(Kit.cost_row(t["get"], null, 24))
			row.add_child(flow)
	# Vorraete
	var stock := Diplomacy.pending_stock(state, i, _village_id, kind)
	Kit.clear(_pickup_items)
	if rel >= Diplomacy.ALLIED:
		_pickup_row.visible = true
		_pickup.visible = true
		Anzeige.retext(_pickup, "Vorräte abholen: %s" % Villages.items_text(stock) if not stock.is_empty() else "Vorräte: noch nichts produziert")
		var perr := _check(GameRules.TYPE_PICKUP)
		_pickup.disabled = perr != ""
		if icons:
			if stock.is_empty():
				_pickup_items.add_child(Kit.rect("st_nein", 32, "noch nichts produziert"))
			else:
				_pickup_items.add_child(Kit.cost_row(stock, null, 24))
				if perr != "":
					_pickup_items.add_child(Kit.rect("st_voll" if perr.begins_with("Das passt") else "st_warnung", 32, perr))
	else:
		_pickup_row.visible = false
	# Begleiter
	var comp := Diplomacy.companion_info(kind)
	Kit.clear(_comp_icons)
	if icons:
		_comp_icons.add_child(Kit.rect_tex(Kit.species_portrait(Villages.species_of(kind)), 40, str(comp.get("name", ""))))
	if _has_companion_from_here(me):
		_companion.text = "Dein Begleiter %s kommt von hier." % comp.get("name", "")
		Anzeige.retext(_recruit, "Begleiter entlassen", "ui_beenden")
		_recruit.disabled = not Net.controls(i)
		if icons:
			_comp_icons.add_child(Kit.rect("st_ok", 28, _companion.text))
	else:
		var warden := Specs.level(state, i, Specs.WARDEN)
		_companion.text = "Begleiter: %s – %s (ab „%s“, %s pro Spieler)" % [comp.get("name", "?"), comp.get("text", ""),
			"befreundet" if warden >= 2 else "vertraut", "zwei" if warden >= 3 else "einer"]
		Anzeige.retext(_recruit, "Begleiter rekrutieren", "ui_team")
		var err := _check(GameRules.TYPE_RECRUIT)
		_recruit.disabled = err != ""
		if err != "":
			_recruit.tooltip_text = err
		if icons:
			# so viele Herzen braucht es: "freundlich" = 2, "vertraut" = 3
			var need_hearts := Anzeige.pips("st_herz", "st_herz_leer", 2 if warden >= 2 else 3, 4, 24)
			need_hearts.tooltip_text = _companion.text
			_comp_icons.add_child(need_hearts)
	_companion.visible = texts
	_comp_icons.tooltip_text = _companion.text
	# Kindermodus: Begleiter rekrutieren und Beziehungs-Details weg (Herzen bleiben).
	var kids := Anzeige.kinder
	_comp_sep.visible = not kids
	_comp_row.visible = not kids
	_recruit.visible = not kids
	_bar.visible = not kids
	if kids:
		_relation.visible = false
	for b in [_give, _pickup, _close_button]:
		if kids:
			_kid_size(b)
		elif b.custom_minimum_size == Vector2(64, 64):
			Kit.fit(b)


func _has_companion_from_here(me: Dictionary) -> bool:
	for c in Specs.companions(me):
		if c.get("village", "") == _village_id:
			return true
	return false


func _on_recruit() -> void:
	if _has_companion_from_here(_session.state.current()):
		_session.request_dismiss(_village_id)
	else:
		_session.request_tribe(GameRules.TYPE_RECRUIT, _village_id)
