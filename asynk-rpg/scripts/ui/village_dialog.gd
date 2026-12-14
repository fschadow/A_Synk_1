class_name VillageDialog
extends Control
## Dialog bei einem Tier-Stamm: Portraet, Beziehung, Beduerfnis der Jahreszeit,
## Auftrag, Geschenke, Handel, Vorraete (Verbuendete) und Begleiter.
## Alles fuer den Spieler, der gerade dran ist; Zuege gehen an die GameSession.

const PORTRAITS := preload("res://assets/npc/Portraits.png")

var _session: GameSession
var _village_id := ""
var _portrait: TextureRect
var _title: Label
var _subtitle: Label
var _greeting: Label
var _relation: Label
var _bar: ProgressBar
var _need: Label
var _quest: Label
var _give: Button
var _gifts: HFlowContainer
var _trades: VBoxContainer
var _pickup: Button
var _companion: Label
var _recruit: Button
var _status: Label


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
		_session.move_rejected.connect(func(r): if visible: _status.text = r)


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
	_relation = _label(col, 16, Color("2d1d14"))
	_bar = ProgressBar.new()
	_bar.min_value = -100
	_bar.max_value = 100
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 12)
	col.add_child(_bar)
	_need = _label(col, 15, Color("7a3a1a"))
	col.add_child(HSeparator.new())
	_quest = _label(col, 15, Color("2d1d14"))
	_give = _button(col, "Auftrag abgeben", func(): _session.request_quest(_village_id))
	col.add_child(HSeparator.new())
	_label(col, 15, Color("5a3b2a")).text = "Geschenk machen (je 1 Stück):"
	_gifts = HFlowContainer.new()
	_gifts.add_theme_constant_override("h_separation", 6)
	_gifts.add_theme_constant_override("v_separation", 6)
	col.add_child(_gifts)
	_label(col, 15, Color("5a3b2a")).text = "Handel (ab „freundlich“):"
	_trades = VBoxContainer.new()
	col.add_child(_trades)
	_pickup = _button(col, "Vorräte abholen", func(): _session.request_tribe(GameRules.TYPE_PICKUP, _village_id))
	col.add_child(HSeparator.new())
	_companion = _label(col, 15, Color("2d1d14"))
	_recruit = _button(col, "Begleiter rekrutieren", _on_recruit)
	_status = _label(col, 15, Color("a0402a"))
	_button(col, "Schließen", close)


func _label(parent: Container, size: int, color: Color) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _button(parent: Container, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 16)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func open(village_id: String) -> void:
	_village_id = village_id
	var kind := _session.objects.kind(village_id)
	var atlas := AtlasTexture.new()
	atlas.atlas = PORTRAITS
	atlas.region = Rect2(Villages.animal_index(kind) * 256, 0, 256, 256)
	_portrait.texture = atlas
	_status.text = ""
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
	_title.text = "%s (%s)" % [a["tribe"], a["people"]]
	_subtitle.text = "%s · Anführung: %s · %s" % [a["village"], a["name"], a["focus"]]
	_greeting.text = "„%s“" % a["greeting"]
	var rel := Diplomacy.relation(state, i, _village_id, kind)
	_relation.text = "Beziehung zu %s: %s (%d)" % [me["name"], Diplomacy.level_name(rel), rel]
	_bar.value = rel
	var want := Diplomacy.need(state, kind)
	if want.is_empty():
		_need.text = "Gerade brauchen sie nichts Besonderes."
	else:
		var got := Diplomacy.need_delivered(state, i, _village_id)
		var parts := []
		for item in want:
			parts.append("%s %d/%d" % [ResourceConfig.ITEM_NAMES[item], mini(int(got.get(item, 0)), want[item]), want[item]])
		var season_name: String = Terrain.SEASON_NAMES[state.season()]
		_need.text = "Im %s brauchen sie: %s%s" % [season_name, ", ".join(parts),
			"  ✓" if Diplomacy.need_fulfilled(state, i, _village_id, kind) else "  (Geschenke davon zählen doppelt)"]
	# Diplomat Stufe 3: schon die naechste Jahreszeit kennen
	var next := Diplomacy.next_need(state, kind)
	if Specs.level(state, i, Specs.DIPLOMAT) >= 3 and not next.is_empty():
		_need.text += "\nIm %s werden sie brauchen: %s" % [Terrain.SEASON_NAMES[(state.season() + 1) % 4],
			Villages.items_text(next)]
	# Auftrag
	var q := Villages.current_quest(state, kind, i)
	if q.is_empty():
		_quest.text = "Danke für deine Hilfe, %s! Mehr Aufträge gibt es bald." % me["name"]
		_give.visible = false
	else:
		_quest.text = "Auftrag: %s\nGesucht: %s · Belohnung: %s (+Beziehung)" % [
			q["text"], Villages.items_text(q["want"]), Villages.items_text(q["reward"])]
		var lost := GameRules.quest_overflow(state, i, q)
		if not lost.is_empty():
			_quest.text += "\n⚠ Zu viel zum Tragen: %s gehen verloren (vorher ins Lager bringen?)" % Villages.items_text(lost)
		_give.visible = true
		var move := GameRules.make_quest(state, _session.objects, _village_id)
		var err := str(move.get("error", ""))
		if err == "":
			err = GameRules.validate(state, _session.map, move, _session.objects)
		if not Net.controls(i):
			err = "nicht dran"
		_give.disabled = err != ""
		_give.tooltip_text = err
	# Geschenke: alles, was der Spieler dabei hat
	for c in _gifts.get_children():
		c.queue_free()
	for item in ResourceConfig.ITEMS:
		if me["inv"][item] <= 0:
			continue
		var points := Diplomacy.gift_points(state, i, _village_id, kind, item, 1)
		var it: String = item
		var b := _button(_gifts, "%s (+%d)" % [ResourceConfig.ITEM_NAMES[item], points],
			func(): _session.request_tribe(GameRules.TYPE_GIFT, _village_id, {"item": it, "amount": 1}))
		b.disabled = _check(GameRules.TYPE_GIFT, {"item": item, "amount": 1}) != ""
		b.icon = MenuStyle.item_texture(item)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 22)
	if _gifts.get_child_count() == 0:
		_label(_gifts, 14, Color("7a5a44")).text = "Du hast nichts dabei."
	# Handel
	for c in _trades.get_children():
		c.queue_free()
	var list := Diplomacy.trades(kind)
	for idx in list.size():
		var t: Dictionary = list[idx]
		var n: int = idx
		var b := _button(_trades, "%s  →  %s" % [Villages.items_text(t["give"]), Villages.items_text(t["get"])],
			func(): _session.request_tribe(GameRules.TYPE_TRADE, _village_id, {"index": n}))
		var err := _check(GameRules.TYPE_TRADE, {"index": idx})
		b.disabled = err != ""
		b.tooltip_text = err
	# Vorraete
	var stock := Diplomacy.pending_stock(state, i, _village_id, kind)
	if rel >= Diplomacy.ALLIED:
		_pickup.visible = true
		_pickup.text = "Vorräte abholen: %s" % Villages.items_text(stock) if not stock.is_empty() else "Vorräte: noch nichts produziert"
		_pickup.disabled = _check(GameRules.TYPE_PICKUP) != ""
	else:
		_pickup.visible = false
	# Begleiter
	var comp := Diplomacy.companion_info(kind)
	if _has_companion_from_here(me):
		_companion.text = "Dein Begleiter %s kommt von hier." % comp.get("name", "")
		_recruit.text = "Begleiter entlassen"
		_recruit.disabled = not Net.controls(i)
	else:
		var warden := Specs.level(state, i, Specs.WARDEN)
		_companion.text = "Begleiter: %s – %s (ab „%s“, %s pro Spieler)" % [comp.get("name", "?"), comp.get("text", ""),
			"befreundet" if warden >= 2 else "vertraut", "zwei" if warden >= 3 else "einer"]
		_recruit.text = "Begleiter rekrutieren"
		var err := _check(GameRules.TYPE_RECRUIT)
		_recruit.disabled = err != ""
		_recruit.tooltip_text = err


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
