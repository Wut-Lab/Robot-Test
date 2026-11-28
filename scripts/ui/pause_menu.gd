class_name PauseMenu
extends Node
## Pause menu that doubles as the inventory: inventory and crafting on the left, pause buttons on the
## right. Every slot names itself on hover (PC) and in the detail strip when picked (both).
## Also handles the gameplay hotkeys (Tab/I/C menu, B battery, H repair, F scan).

var root: Control
var grid: GridContainer      # inventory slots
var cgrid: GridContainer     # recipes
var cap_lbl: Label
var base_lbl: Label
var name_lbl: Label
var desc_lbl: Label
var cost_box: HBoxContainer
var act_btn: Button
var qb_btn: Button
var save_btn: Button
var sel := ""                # selected item or recipe id
var sel_recipe := false

@onready var w: World = get_parent()


func build(parent: CanvasLayer) -> void:
	var ui: UiKit = w.ui
	var s := UiKit.screen(parent, 0.45); root = s[0]
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 18); s[1].add_child(row)
	# left: inventory and crafting
	var left := PanelContainer.new(); left.add_theme_stylebox_override("panel", UiKit.panel_style()); row.add_child(left)
	var lv := VBoxContainer.new(); lv.add_theme_constant_override("separation", 8); left.add_child(lv)
	var ih := HBoxContainer.new(); lv.add_child(ih); UiKit.title("INVENTORY", ih)
	cap_lbl = Label.new(); cap_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; cap_lbl.modulate.a = 0.75; ih.add_child(cap_lbl)
	grid = GridContainer.new(); grid.columns = 8; grid.add_theme_constant_override("h_separation", 6); grid.add_theme_constant_override("v_separation", 6); lv.add_child(grid)
	for i in Inventory.SLOTS: grid.add_child(ui.slot())
	base_lbl = Label.new(); base_lbl.add_theme_font_size_override("font_size", 15); base_lbl.modulate.a = 0.8; lv.add_child(base_lbl)
	UiKit.title("CRAFTING", lv)
	cgrid = GridContainer.new(); cgrid.columns = 8; cgrid.add_theme_constant_override("h_separation", 6); lv.add_child(cgrid)
	for id in Crafting.RECIPES:
		var sl := ui.slot(); cgrid.add_child(sl); sl.get_node("I").id = id; sl.set_meta("id", id); sl.pressed.connect(_select.bind(id, true))
	# detail strip for whatever is selected
	var det := PanelContainer.new(); det.add_theme_stylebox_override("panel", UiKit.style(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.1), 10, 12)); det.custom_minimum_size.y = 108; lv.add_child(det)
	var dh := HBoxContainer.new(); dh.add_theme_constant_override("separation", 14); det.add_child(dh)
	var dv := VBoxContainer.new(); dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; dh.add_child(dv)
	name_lbl = Label.new(); name_lbl.add_theme_font_size_override("font_size", 20); dv.add_child(name_lbl)
	desc_lbl = Label.new(); desc_lbl.add_theme_font_size_override("font_size", 15); desc_lbl.modulate.a = 0.75; desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; desc_lbl.custom_minimum_size.x = 340; dv.add_child(desc_lbl)
	cost_box = HBoxContainer.new(); cost_box.add_theme_constant_override("separation", 10); dv.add_child(cost_box)
	var bv := VBoxContainer.new(); bv.alignment = BoxContainer.ALIGNMENT_CENTER; dh.add_child(bv)
	act_btn = ui.button("Craft", bv, Vector2(170, 44)); act_btn.pressed.connect(_act)
	qb_btn = ui.button("Add to Quick Bar", bv, Vector2(170, 44)); qb_btn.add_theme_font_size_override("font_size", 15)
	qb_btn.pressed.connect(func(): w.qbar.toggle_add(sel); refresh())
	# right: pause buttons
	var right := PanelContainer.new(); right.add_theme_stylebox_override("panel", UiKit.panel_style()); row.add_child(right)
	var rv := VBoxContainer.new(); rv.add_theme_constant_override("separation", 12); rv.custom_minimum_size.x = 220; right.add_child(rv)
	UiKit.title("PAUSED", rv, 28).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not w.touch:
		var hint := Label.new(); hint.text = "Tab to resume"; hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.add_theme_font_size_override("font_size", 14); hint.modulate.a = 0.6; rv.add_child(hint)
	UiKit.primary(ui.button("Resume", rv)); rv.get_child(-1).pressed.connect(close)
	save_btn = ui.button("Save Game", rv); save_btn.pressed.connect(_save)
	ui.button("Options", rv).pressed.connect(func(): w.options.open())
	ui.button("How to Play", rv).pressed.connect(func(): w.howto.open())
	var q := ui.button("Save & Quit to Title", rv); q.add_theme_font_size_override("font_size", 17)
	q.pressed.connect(func(): w.save.write(); SaveSystem.slot = -1; get_tree().reload_current_scene())
	root.hide()


func is_open() -> bool: return root.visible
func toggle() -> void:
	if root.visible: close()
	else: open()


## Pauses the game (and saves it).
func open() -> void:
	if w.state != "playing": return
	w.state = "menu"; root.show(); refresh(); w.fx.sfx("open", null, -10); w.save.write()
	w.player.firing = false; w.player.collecting = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if root.visible: w.fx.sfx("close", null, -10)
	root.hide()
	if w.options.is_open(): w.options.close()
	if w.howto.is_open(): w.howto.close()
	w.state = "playing"; w.free_t = -1.0  # grace while the browser re-locks the mouse
	if not w.touch: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Saves, and says so on the button for a moment.
func _save() -> void:
	w.save.write(); save_btn.text = "Saved!"; save_btn.disabled = true
	get_tree().create_timer(1.2).timeout.connect(func(): save_btn.text = "Save Game"; save_btn.disabled = false)


func _select(id: String, recipe: bool) -> void:
	sel = id; sel_recipe = recipe; refresh()


## The detail strip's main button: Craft, Use or Place.
func _act() -> void:
	if sel == "": return
	var cr: Crafting = w.craft
	if sel_recipe: cr.craft(sel)
	elif sel in Inventory.USABLE: w.inventory.use(sel)
	elif Crafting.RECIPES.has(sel) and Crafting.RECIPES[sel].has("scene"): cr.start_place(sel); return
	refresh()


func refresh() -> void:
	if not root.visible: return
	var cr: Crafting = w.craft
	var inv: Inventory = w.inventory
	var slots: Array = inv.slots()
	for i in grid.get_child_count():
		var b: Button = grid.get_child(i); var ic: ItemIcon = b.get_node("I")
		for c in b.pressed.get_connections(): b.pressed.disconnect(c.callable)
		if i < slots.size():
			ic.id = slots[i][0]; b.get_node("N").text = str(slots[i][1]); b.pressed.connect(_select.bind(slots[i][0], false))
			b.tooltip_text = "%s  x%d" % [Crafting.RECIPES[slots[i][0]].name if Crafting.RECIPES.has(slots[i][0]) else inv.label(slots[i][0]), slots[i][1]]
			b.modulate = Color(1.25, 1.15, 0.9) if slots[i][0] == sel and not sel_recipe else Color.WHITE
		else:
			ic.id = ""; b.get_node("N").text = ""; b.modulate = Color.WHITE; b.tooltip_text = ""
		ic.queue_redraw()
	cap_lbl.text = "Carrying %d / %d slots" % [slots.size(), Inventory.SLOTS]
	var parts := []
	for k in inv.stored:
		if k != "core" or inv.stored[k] > 0: parts.append("%s %d" % [inv.label(k), inv.stored[k]])
	base_lbl.text = "Stored at base:  " + "   ".join(parts)
	for b in cgrid.get_children():
		var id: String = b.get_meta("id")
		b.modulate = Color(1.25, 1.15, 0.9) if id == sel and sel_recipe else (Color.WHITE if cr.affordable(id) else Color(1, 1, 1, 0.45))
		b.get_node("N").text = ""
		var r0: Dictionary = Crafting.RECIPES[id]; var costs := []
		for k in r0.cost: costs.append("%s %d" % [k.capitalize(), r0.cost[k]])
		b.tooltip_text = "%s\n%s%s" % [r0.name, ", ".join(costs), "" if cr.affordable(id) else "  (not enough)"]
		b.get_node("I").queue_redraw()
	for c in cost_box.get_children(): c.queue_free()
	if sel == "" or (not sel_recipe and inv.count(sel) <= 0):
		sel = ""; name_lbl.text = ("Tap" if w.touch else "Click") + " an item or a recipe to see what it does"
		desc_lbl.text = "Bright recipes can be crafted now. Crafting uses what is stored at base first, then what you carry."
		act_btn.hide(); qb_btn.hide(); return
	var r: Dictionary = Crafting.RECIPES.get(sel, {})
	name_lbl.text = r.get("name", inv.label(sel)) + ("" if sel_recipe else "  x%d" % inv.count(sel))
	desc_lbl.text = r.get("desc", "The Scrap Dragon's furnace heart. Rare: keep it safe for something special." if sel == "core" else "Raw resource. Land on the pad to store it at base.")
	act_btn.show(); act_btn.disabled = false
	qb_btn.visible = not sel_recipe and cr.kit.has(sel)
	qb_btn.text = "Remove from Quick Bar" if w.qbar.has(sel) else "Add to Quick Bar"
	if sel_recipe:
		act_btn.text = "Craft"; act_btn.disabled = not cr.affordable(sel)
		for k in r.cost:
			var l := Label.new(); l.add_theme_font_size_override("font_size", 16)
			l.text = "%s %d/%d" % [k.capitalize(), cr.have(k), r.cost[k]]
			l.add_theme_color_override("font_color", Inventory.COLORS[k] if cr.have(k) >= r.cost[k] else Color(1, 0.4, 0.35)); cost_box.add_child(l)
	elif sel in Inventory.USABLE: act_btn.text = "Use"
	elif r.has("scene"): act_btn.text = "Place"
	else: act_btn.hide()


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo): return
	var playing := w.state == "playing"
	if e.keycode in [KEY_TAB, KEY_I, KEY_C] and (playing or w.state == "menu"):
		if w.craft.placing != "": w.craft.cancel()
		toggle(); get_viewport().set_input_as_handled()
	elif e.keycode == KEY_ESCAPE and w.state == "menu" and not OS.has_feature("web") and not w.options.is_open() and not w.howto.is_open():
		close(); get_viewport().set_input_as_handled()
	elif e.keycode == KEY_B and playing: w.inventory.use_battery()
	elif e.keycode == KEY_H and playing: w.inventory.use_repair()
	elif e.keycode == KEY_F and playing: w.scanner.scan()
