class_name QuickBar
extends Node
## Quick bar at the top of the screen. Pick a slot (1-6, or tap it); COLLECT / right click then uses
## or places that item.

const N := 6
var ids := ["", "", "", "", "", ""]
var sel := -1
var box: HBoxContainer
var slots := []
@onready var w: World = get_parent()

func build(cl: CanvasLayer) -> void:
	box = HBoxContainer.new(); box.add_theme_constant_override("separation", 6)
	box.set_anchors_preset(Control.PRESET_CENTER_TOP); box.grow_horizontal = Control.GROW_DIRECTION_BOTH; box.position.y = 8
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(box)
	for i in N:
		var p := Panel.new(); p.custom_minimum_size = Vector2(54, 54); p.pivot_offset = Vector2(27, 27); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := ItemIcon.new(); ic.size = Vector2(54, 54); ic.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_child(ic)
		var k := Label.new(); k.text = str(i + 1); k.position = Vector2(4, 0); k.add_theme_font_size_override("font_size", 12); k.modulate.a = 0.6; p.add_child(k)
		var n := Label.new(); n.position = Vector2(4, 32); n.size = Vector2(46, 20); n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.add_theme_font_size_override("font_size", 14); n.add_theme_color_override("font_outline_color", Color.BLACK); n.add_theme_constant_override("outline_size", 5); p.add_child(n)
		box.add_child(p); slots.append([p, ic, n])
		_style(i)

func _style(i: int):
	var on := i == sel
	var s := StyleBoxFlat.new(); s.set_corner_radius_all(8); s.set_border_width_all(3 if on else 2)
	s.bg_color = Color(0.1, 0.08, 0.06, 0.75); s.border_color = Color(1, 0.8, 0.35) if on else Color(1, 1, 1, 0.18)
	slots[i][0].add_theme_stylebox_override("panel", s)
	slots[i][0].create_tween().tween_property(slots[i][0], "scale", Vector2.ONE * (1.12 if on else 1.0), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func has(id: String) -> bool: return id in ids
func held() -> String: return ids[sel] if sel >= 0 else ""

func toggle_add(id: String):
	if has(id):
		var i := ids.find(id); ids[i] = ""
		if i == sel: _set_sel(-1)
		return
	var e := ids.find("")
	if e < 0: w.hud.deny("Quick bar is full"); return
	ids[e] = id

func select(i: int):
	if i == sel or ids[i] == "": _set_sel(-1); return
	_set_sel(i)
	var id: String = ids[i]
	if w.inventory.count(id) > 0 and Crafting.RECIPES[id].has("scene"): w.craft.start_place(id)

func _set_sel(i: int):
	var old := sel; sel = i
	if w.craft.placing != "" and (i < 0 or ids[i] != w.craft.placing): w.craft.cancel()
	if old >= 0: _style(old)
	if i >= 0: _style(i); w.ui.click.play()

# COLLECT pressed while holding something: true if it was used up here
func use() -> bool:
	var id := held()
	if id in Inventory.USABLE: w.inventory.use(id); return true
	if w.craft.placing != "": w.craft.place(); return true
	return false

func tap(pos: Vector2) -> bool:
	if not box.visible: return false
	for i in N:
		if slots[i][0].get_global_rect().grow(4).has_point(pos): select(i); return true
	return false

func _process(_d):
	box.visible = w.state == "playing" or (w.state == "menu" and not w.touch)  # on phones the bag covers the top of the screen
	var id := held()
	# put the item away when it runs out, or when its placement was cancelled
	if id != "" and (w.inventory.count(id) <= 0 or (Crafting.RECIPES[id].has("scene") and w.craft.placing != id)): _set_sel(-1)
	for i in N:
		var ic = slots[i][1]
		if ic.id != ids[i]: ic.id = ids[i]; ic.queue_redraw()
		var c: int = w.inventory.count(ids[i]) if ids[i] != "" else 0
		slots[i][2].text = str(c) if ids[i] != "" else ""
		ic.modulate.a = 1.0 if c > 0 else 0.35

func _unhandled_input(e):
	if e is InputEventKey and e.pressed and not e.echo and w.state == "playing" and e.keycode >= KEY_1 and e.keycode <= KEY_6:
		select(e.keycode - KEY_1)
