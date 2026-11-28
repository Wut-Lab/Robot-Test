class_name TitleScreen
extends Node
## Main menu over the live world: Play (choose one of the save slots), How to Play and Options.
## Picking a slot reloads the scene with that slot; boot() then starts play or shows the title.

const HOW_TO := "Gather resources and keep your drone charged. Mine trees, rocks and scrap piles (the only source of copper) with the collector beam. Pop the 5 balloons for starter supplies and shoot enemies for loot: scavenger drones drop scrap, Walking Turrets drop ore and Rock Rollers drop stone. Any of them may drop a Battery Pack or a Repair Kit. Craft Repair Kits to mend your hull, or land on your Charging Port (home, marked by a light beacon) to recharge, slowly repair and store what you carry. Build a new Charging Port to move home. Beware the Scrap Dragon: now and then it sweeps past. Leave it be and it flies off; shoot it and it fights, but it carries a rare Dragon Core. Nights are dark and bring more machines, plus swarms of Spark Moths that cling on and drain your battery: shoot them off. Your drone has a headlight and the port a lamp. If your drone is lost, it is rebuilt at the Charging Port; half of what it carried waits in a crate where it crashed for 5 minutes.\n\n"

var root: Control
var help: PanelContainer
var slots_pan: PanelContainer
var slot_rows := []  # [load button, delete button] per slot

@onready var w: World = get_parent()


func build(parent: CanvasLayer) -> void:
	var ui: UiKit = w.ui
	var s := UiKit.screen(parent, 0.5); root = s[0]
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 18); s[1].add_child(row)
	var pan := PanelContainer.new(); pan.add_theme_stylebox_override("panel", UiKit.panel_style(14, 28)); row.add_child(pan)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 14); v.custom_minimum_size.x = 300; pan.add_child(v)
	var t := UiKit.title("DRONE CRAFT", v, 48); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_outline_color", Color(0.4, 0.2, 0.05)); t.add_theme_constant_override("outline_size", 8)
	var sub := Label.new(); sub.text = "Gather. Build. Survive."; sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; sub.modulate.a = 0.75; v.add_child(sub)
	var gap := Control.new(); gap.custom_minimum_size.y = 6; v.add_child(gap)
	ui.button("Play", v, Vector2(300, 56)).pressed.connect(func(): slots_pan.visible = not slots_pan.visible; help.hide(); refresh_slots())
	ui.button("How to Play", v, Vector2(300, 56)).pressed.connect(func(): help.visible = not help.visible; slots_pan.hide())
	ui.button("Options", v, Vector2(300, 56)).pressed.connect(func(): w.options.open())
	# how to play
	help = PanelContainer.new(); help.add_theme_stylebox_override("panel", UiKit.panel_style(14, 24)); row.add_child(help)
	var hv := VBoxContainer.new(); hv.add_theme_constant_override("separation", 10); hv.custom_minimum_size.x = 380; help.add_child(hv)
	UiKit.title("HOW TO PLAY", hv)
	var h := Label.new(); h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; h.add_theme_font_size_override("font_size", 16); hv.add_child(h)
	h.text = HOW_TO + UiKit.controls_text(w.touch)
	# save slots
	slots_pan = PanelContainer.new(); slots_pan.add_theme_stylebox_override("panel", UiKit.panel_style(14, 24)); row.add_child(slots_pan)
	var sv := VBoxContainer.new(); sv.add_theme_constant_override("separation", 10); slots_pan.add_child(sv)
	UiKit.title("CHOOSE A SAVE", sv)
	for i in SaveSystem.SLOTS:
		var r := HBoxContainer.new(); r.add_theme_constant_override("separation", 8); sv.add_child(r)
		var b := ui.button("", r, Vector2(470, 50)); b.add_theme_font_size_override("font_size", 15); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func(): SaveSystem.slot = i; get_tree().reload_current_scene())
		var x := ui.button("Delete", r, Vector2(96, 50)); x.add_theme_font_size_override("font_size", 15)
		x.pressed.connect(func():
			if x.text == "Delete": x.text = "Sure?"; return
			SaveSystem.erase(i); refresh_slots())
		slot_rows.append([b, x])
	help.hide(); slots_pan.hide(); root.hide()


func refresh_slots() -> void:
	for i in slot_rows.size():
		slot_rows[i][0].text = SaveSystem.summary(i)
		slot_rows[i][1].text = "Delete"; slot_rows[i][1].visible = not SaveSystem.peek(i).is_empty()


## Called once the world is built: shows the title screen, or starts the chosen slot.
func boot() -> void:
	if SaveSystem.slot < 0:
		w.state = "start"; root.show(); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	var fresh := SaveSystem.peek(SaveSystem.slot).is_empty()
	var msg := ("New world in slot %d" if fresh else "Slot %d loaded") % (SaveSystem.slot + 1)
	w.save.write()  # a new world is saved straight away, so there is always a save to return to
	if w.touch:
		play(); w.hud.toast(msg, 3.0)
	else:  # the browser only locks the mouse after a click, so ask for one
		w.state = "start"; w.hud.banner.text = msg + "\n\nClick to continue"; w.hud.banner.show(); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func play() -> void:
	root.hide(); w.state = "playing"; w.free_t = -1.0
	w.player.firing = false; w.player.cooldown = 0.3
	if not w.touch: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
