extends Node
# Pause menu that doubles as the inventory: inventory + crafting on the left, pause buttons on the right.
const SLOT := 60
var root: Control
var grid: GridContainer
var cgrid: GridContainer
var cap_lbl: Label
var base_lbl: Label
var name_lbl: Label
var desc_lbl: Label
var cost_box: HBoxContainer
var act_btn: Button
var qb_btn: Button
var help_lbl: Label
var opt_root: Control
var opt_tabs := []
var opt_pages := []
var vol_lbls := []; var vol_sl := []  # All Sounds, Music, Effects
var mute_btn: Button
var gfx_btns := []
var gfx_lbl: Label
const SETTINGS := "user://settings.json"
var settings := {"volume": 80.0, "music": 80.0, "sfx": 80.0, "mute": false, "gfx": 0,  # graphics start on Low; 3 = Custom
	"custom": {"shadow": 2, "grass": 60, "aa": 0, "dust": 1}}
var saved := {}  # what is on disk; Back throws away anything not saved
const SOUND_KEYS := ["volume", "music", "sfx", "mute"]
const GFX_KEYS := ["gfx", "custom"]
const GFX_INFO := ["Low: no shadows, light grass, no dust. Best for phones and older computers.",
	"Medium: shadows nearby, more grass and flowers, floating dust.",
	"High: long soft shadows, full grass and flowers, smoother edges (anti-aliasing).",
	"Custom: set each option yourself with the sliders below."]
const PRESETS := [{"shadow": 0, "grass": 30, "aa": 0, "dust": 0}, {"shadow": 2, "grass": 60, "aa": 0, "dust": 1},
	{"shadow": 3, "grass": 100, "aa": 1, "dust": 1}]
# slider key, name, min, max, step, value names (empty = show %)
const GFX_SLIDERS := [["shadow", "Shadows", 0, 3, 1, ["Off", "Low", "Medium", "High"]], ["grass", "Grass", 10, 100, 10, []],
	["aa", "Smooth edges", 0, 2, 1, ["Off", "2x", "4x"]], ["dust", "Dust", 0, 1, 1, ["Off", "On"]]]
var gfx_sl := []; var gfx_sl_lbls := []
var save_btns := []  # [sound, graphics]
var title_root: Control
var title_help: PanelContainer
var slots_pan: PanelContainer
var slot_rows := []
var sel := ""        # selected item or recipe id
var sel_recipe := false
var click: AudioStreamPlayer
@onready var w = get_parent()

class Icon extends Control:
	# simple drawn icons so every item reads at a glance in a slot
	var id := ""
	func _draw():
		var s := size.x; var c := size / 2
		match id:
			"wood":
				draw_rect(Rect2(s * 0.14, s * 0.34, s * 0.62, s * 0.32), Color(0.62, 0.4, 0.2))
				draw_circle(Vector2(s * 0.76, c.y), s * 0.16, Color(0.9, 0.7, 0.42)); draw_circle(Vector2(s * 0.76, c.y), s * 0.08, Color(0.7, 0.48, 0.25))
			"stone":
				draw_colored_polygon(PackedVector2Array([Vector2(0.2, 0.72), Vector2(0.28, 0.38), Vector2(0.5, 0.24), Vector2(0.76, 0.36), Vector2(0.84, 0.72)]) * Transform2D().scaled(Vector2(s, s)), Color(0.72, 0.72, 0.75))
				draw_colored_polygon(PackedVector2Array([Vector2(0.28, 0.38), Vector2(0.5, 0.24), Vector2(0.6, 0.42), Vector2(0.4, 0.5)]) * Transform2D().scaled(Vector2(s, s)), Color(0.88, 0.88, 0.9))
			"ore":
				for p in [[0.38, 0.0, 1.0], [0.62, 0.08, 0.8]]:
					var x: float = p[0]; var t: float = p[1]; var k: float = p[2]
					draw_colored_polygon(PackedVector2Array([Vector2(x, 0.2 + t), Vector2(x + 0.13 * k, 0.48), Vector2(x, 0.8), Vector2(x - 0.13 * k, 0.48)]) * Transform2D().scaled(Vector2(s, s)), Color(1, 0.62, 0.15) if t == 0.0 else Color(1, 0.78, 0.35))
			"scrap":
				for i in 8: draw_rect(Rect2(c - Vector2(s, s) * 0.06 + Vector2.from_angle(i * TAU / 8) * s * 0.26, Vector2(s, s) * 0.12), Color(0.55, 0.75, 0.9))
				draw_circle(c, s * 0.24, Color(0.55, 0.75, 0.9)); draw_circle(c, s * 0.1, Color(0.15, 0.2, 0.25))
			"wall":
				for i in 4: draw_rect(Rect2(s * (0.18 + i * 0.16), s * 0.22, s * 0.14, s * 0.58), Color(0.72, 0.48, 0.25) if i % 2 == 0 else Color(0.82, 0.58, 0.32))
			"pillar":
				draw_rect(Rect2(s * 0.36, s * 0.24, s * 0.28, s * 0.52), Color(0.7, 0.7, 0.72))
				draw_rect(Rect2(s * 0.28, s * 0.16, s * 0.44, s * 0.1), Color(0.85, 0.85, 0.87)); draw_rect(Rect2(s * 0.28, s * 0.74, s * 0.44, s * 0.1), Color(0.85, 0.85, 0.87))
			"floor":
				for i in 3:
					var y := 0.42 + i * 0.1
					draw_colored_polygon(PackedVector2Array([Vector2(0.3 - i * 0.05, y), Vector2(0.86 - i * 0.05, y), Vector2(0.8 - i * 0.05, y + 0.09), Vector2(0.24 - i * 0.05, y + 0.09)]) * Transform2D().scaled(Vector2(s, s)), Color(0.72, 0.48, 0.25) if i % 2 == 0 else Color(0.82, 0.58, 0.32))
			"roof":
				draw_colored_polygon(PackedVector2Array([Vector2(0.12, 0.7), Vector2(0.5, 0.24), Vector2(0.88, 0.7)]) * Transform2D().scaled(Vector2(s, s)), Color(0.7, 0.42, 0.22))
				draw_rect(Rect2(s * 0.24, s * 0.7, s * 0.52, s * 0.1), Color(0.5, 0.32, 0.18))
			"turret":
				draw_rect(Rect2(s * 0.26, s * 0.62, s * 0.48, s * 0.2), Color(0.5, 0.52, 0.55))
				draw_rect(Rect2(s * 0.5, s * 0.36, s * 0.36, s * 0.1), Color(0.3, 0.32, 0.35))
				draw_circle(Vector2(s * 0.5, s * 0.46), s * 0.18, Color(0.95, 0.75, 0.2))
			"repair":
				# wrench crossed over a green-cross kit
				draw_rect(Rect2(s * 0.18, s * 0.3, s * 0.64, s * 0.5), Color(0.85, 0.88, 0.9)); draw_rect(Rect2(s * 0.4, s * 0.22, s * 0.2, s * 0.1), Color(0.5, 0.55, 0.6))
				draw_rect(Rect2(s * 0.44, s * 0.38, s * 0.12, s * 0.34), Color(0.25, 0.85, 0.4)); draw_rect(Rect2(s * 0.33, s * 0.49, s * 0.34, s * 0.12), Color(0.25, 0.85, 0.4))
				draw_line(Vector2(s * 0.62, s * 0.86), Vector2(s * 0.9, s * 0.5), Color(0.6, 0.62, 0.66), s * 0.08)
				draw_circle(Vector2(s * 0.9, s * 0.48), s * 0.08, Color(0.6, 0.62, 0.66)); draw_circle(Vector2(s * 0.92, s * 0.44), s * 0.035, Color(0.2, 0.22, 0.25))
			"battery":
				draw_rect(Rect2(s * 0.3, s * 0.22, s * 0.4, s * 0.62), Color(0.2, 0.24, 0.28)); draw_rect(Rect2(s * 0.42, s * 0.14, s * 0.16, s * 0.09), Color(0.6, 0.65, 0.7))
				draw_rect(Rect2(s * 0.35, s * 0.46, s * 0.3, s * 0.33), Color(0.3, 0.85, 1.0))
				draw_colored_polygon(PackedVector2Array([Vector2(0.54, 0.28), Vector2(0.4, 0.54), Vector2(0.5, 0.54), Vector2(0.45, 0.74), Vector2(0.6, 0.46), Vector2(0.5, 0.46)]) * Transform2D().scaled(Vector2(s, s)), Color(1, 0.95, 0.4))

func _ready():
	# a short soft "tick" made in code, so there is no extra file to load
	var wav := AudioStreamWAV.new(); wav.mix_rate = 22050; wav.format = AudioStreamWAV.FORMAT_16_BITS
	var data := PackedByteArray(); var n := 900
	data.resize(n * 2)
	for i in n:
		var t := float(i) / 22050.0
		var v := sin(TAU * lerpf(1100.0, 650.0, float(i) / n) * t) * exp(-t * 90.0) * 0.5
		data.encode_s16(i * 2, int(v * 32767))
	wav.data = data
	click = AudioStreamPlayer.new(); click.stream = wav; click.volume_db = -8; click.bus = "Effects"; add_child(click)

func _style(col: Color, border: Color, r := 12, pad := 16) -> StyleBoxFlat:
	var b := StyleBoxFlat.new(); b.bg_color = col; b.border_color = border; b.set_border_width_all(2)
	b.set_corner_radius_all(r); b.set_content_margin_all(pad); return b

func _title(t: String, p: Control, sz := 22) -> Label:
	var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", sz); l.add_theme_color_override("font_color", Color(1, 0.82, 0.55)); p.add_child(l); return l

func ui(cl: CanvasLayer):
	root = Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); cl.add_child(root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.45); dim.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(dim)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(cc)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 18); cc.add_child(row)
	# left: inventory and crafting
	var left := PanelContainer.new(); left.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.06, 0.94), Color(0.85, 0.5, 0.2))); row.add_child(left)
	var lv := VBoxContainer.new(); lv.add_theme_constant_override("separation", 8); left.add_child(lv)
	var ih := HBoxContainer.new(); lv.add_child(ih); _title("INVENTORY", ih)
	cap_lbl = Label.new(); cap_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; cap_lbl.modulate.a = 0.75; ih.add_child(cap_lbl)
	grid = GridContainer.new(); grid.columns = 8; grid.add_theme_constant_override("h_separation", 6); grid.add_theme_constant_override("v_separation", 6); lv.add_child(grid)
	for i in w.SLOTS: grid.add_child(_slot())
	base_lbl = Label.new(); base_lbl.add_theme_font_size_override("font_size", 15); base_lbl.modulate.a = 0.8; lv.add_child(base_lbl)
	_title("CRAFTING", lv)
	cgrid = GridContainer.new(); cgrid.columns = 8; cgrid.add_theme_constant_override("h_separation", 6); lv.add_child(cgrid)
	for id in w.craft.RECIPES:
		var s := _slot(); cgrid.add_child(s); s.get_node("I").id = id; s.set_meta("id", id); s.pressed.connect(_select.bind(id, true))
	# detail strip for whatever is selected
	var det := PanelContainer.new(); det.add_theme_stylebox_override("panel", _style(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.1), 10, 12)); det.custom_minimum_size.y = 108; lv.add_child(det)
	var dh := HBoxContainer.new(); dh.add_theme_constant_override("separation", 14); det.add_child(dh)
	var dv := VBoxContainer.new(); dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; dh.add_child(dv)
	name_lbl = Label.new(); name_lbl.add_theme_font_size_override("font_size", 20); dv.add_child(name_lbl)
	desc_lbl = Label.new(); desc_lbl.add_theme_font_size_override("font_size", 15); desc_lbl.modulate.a = 0.75; desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; desc_lbl.custom_minimum_size.x = 340; dv.add_child(desc_lbl)
	cost_box = HBoxContainer.new(); cost_box.add_theme_constant_override("separation", 10); dv.add_child(cost_box)
	var bv := VBoxContainer.new(); bv.alignment = BoxContainer.ALIGNMENT_CENTER; dh.add_child(bv)
	act_btn = _button("Craft", bv, Vector2(170, 44)); act_btn.pressed.connect(_act)
	qb_btn = _button("Add to Quick Bar", bv, Vector2(170, 44)); qb_btn.add_theme_font_size_override("font_size", 15)
	qb_btn.pressed.connect(func(): w.qbar.toggle_add(sel); refresh())
	# right: pause buttons
	var right := PanelContainer.new(); right.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.06, 0.94), Color(0.85, 0.5, 0.2))); row.add_child(right)
	var rv := VBoxContainer.new(); rv.add_theme_constant_override("separation", 12); rv.custom_minimum_size.x = 220; right.add_child(rv)
	var pt := _title("PAUSED", rv, 28); pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button("Resume", rv).pressed.connect(close)
	_button("Options", rv).pressed.connect(open_options)
	_button("How to Play", rv).pressed.connect(func(): help_lbl.visible = not help_lbl.visible)
	_button("Save Game", rv).pressed.connect(func(): w.save.write(false))
	_button("Main Menu", rv).pressed.connect(func(): w.save.write(); w.Save.slot = -1; get_tree().reload_current_scene())
	help_lbl = Label.new(); help_lbl.add_theme_font_size_override("font_size", 14); help_lbl.modulate.a = 0.8; help_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_lbl.custom_minimum_size.x = 220; help_lbl.hide(); rv.add_child(help_lbl)
	help_lbl.text = "Tap BAG for this menu. Tap a quick bar slot, then COLLECT uses or places it. Hold COLLECT on trees and rocks. Land on the pad to recharge, repair and store resources." if w.touch else "Tab / I / C: this menu\nF: scan pulse\nRight click: collect\n1-6: pick a quick bar item, right click uses / places it\nB: use a battery     H: use a repair kit\nLand on the pad to recharge, repair and store resources."
	root.hide()
	_title_ui(cl)
	_options_ui(cl)

func _slot() -> Button:
	var b := Button.new(); b.custom_minimum_size = Vector2(SLOT, SLOT); b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _style(Color(0, 0, 0, 0.35), Color(1, 1, 1, 0.12), 8, 0))
	b.add_theme_stylebox_override("hover", _style(Color(1, 1, 1, 0.08), Color(1, 0.8, 0.5, 0.6), 8, 0))
	b.add_theme_stylebox_override("pressed", _style(Color(1, 1, 1, 0.12), Color(1, 0.8, 0.5, 0.9), 8, 0))
	b.add_theme_stylebox_override("disabled", _style(Color(0, 0, 0, 0.25), Color(1, 1, 1, 0.06), 8, 0))
	var ic := Icon.new(); ic.name = "I"; ic.size = Vector2(SLOT, SLOT); ic.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(ic)
	var n := Label.new(); n.name = "N"; n.add_theme_font_size_override("font_size", 15); n.add_theme_color_override("font_outline_color", Color.BLACK)
	n.add_theme_constant_override("outline_size", 5); n.position = Vector2(4, SLOT - 22); n.size = Vector2(SLOT - 8, 20); n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; b.add_child(n)
	_juice(b); return b

func _button(t: String, p: Control, sz := Vector2(220, 52)) -> Button:
	var b := Button.new(); b.text = t; b.custom_minimum_size = sz; b.add_theme_font_size_override("font_size", 20); b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _style(Color(0.85, 0.5, 0.2, 0.25), Color(0.85, 0.5, 0.2, 0.7), 10, 8))
	b.add_theme_stylebox_override("hover", _style(Color(0.85, 0.5, 0.2, 0.45), Color(1, 0.75, 0.4), 10, 8))
	b.add_theme_stylebox_override("pressed", _style(Color(0.85, 0.5, 0.2, 0.65), Color(1, 0.85, 0.5), 10, 8))
	b.add_theme_stylebox_override("disabled", _style(Color(0.3, 0.3, 0.3, 0.2), Color(1, 1, 1, 0.1), 10, 8))
	p.add_child(b); _juice(b); return b

# hover grows a touch, press squashes with a tick and a short buzz, release springs back
func _juice(b: Button):
	b.resized.connect(func(): b.pivot_offset = b.size / 2)
	b.mouse_entered.connect(func(): if not b.disabled: _tween(b, 1.06, 0.12))
	b.mouse_exited.connect(func(): _tween(b, 1.0, 0.12))
	b.button_down.connect(func(): _tween(b, 0.92, 0.06); click.pitch_scale = randf_range(0.95, 1.08); click.play(); _buzz())
	b.button_up.connect(func(): _tween(b, 1.06 if b.is_hovered() else 1.0, 0.25, Tween.TRANS_BACK))

func _tween(b: Control, s: float, t: float, tr := Tween.TRANS_QUAD):
	var tw := b.create_tween(); tw.tween_property(b, "scale", Vector2.ONE * s, t).set_trans(tr).set_ease(Tween.EASE_OUT)

func _buzz():
	if OS.has_feature("web"): JavaScriptBridge.eval("navigator.vibrate && navigator.vibrate(12)")
	else: Input.vibrate_handheld(12)
	for j in Input.get_connected_joypads(): Input.start_joy_vibration(j, 0.15, 0.0, 0.06)

# main menu: same panel and button style as the pause menu, over the live world
func _title_ui(cl: CanvasLayer):
	title_root = Control.new(); title_root.set_anchors_preset(Control.PRESET_FULL_RECT); cl.add_child(title_root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.5); dim.set_anchors_preset(Control.PRESET_FULL_RECT); title_root.add_child(dim)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); title_root.add_child(cc)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 18); cc.add_child(row)
	var pan := PanelContainer.new(); pan.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.06, 0.94), Color(0.85, 0.5, 0.2), 14, 28)); row.add_child(pan)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 14); v.custom_minimum_size.x = 300; pan.add_child(v)
	var t := _title("DRONE CRAFT", v, 48); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_outline_color", Color(0.4, 0.2, 0.05)); t.add_theme_constant_override("outline_size", 8)
	var sub := Label.new(); sub.text = "Gather. Build. Survive."; sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; sub.modulate.a = 0.75; v.add_child(sub)
	var gap := Control.new(); gap.custom_minimum_size.y = 6; v.add_child(gap)
	_button("Play", v, Vector2(300, 56)).pressed.connect(func(): slots_pan.visible = not slots_pan.visible; title_help.hide(); _slot_refresh())
	_button("How to Play", v, Vector2(300, 56)).pressed.connect(func(): title_help.visible = not title_help.visible; slots_pan.hide())
	_button("Options", v, Vector2(300, 56)).pressed.connect(open_options)
	title_help = PanelContainer.new(); title_help.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.06, 0.94), Color(0.85, 0.5, 0.2), 14, 24)); row.add_child(title_help)
	var hv := VBoxContainer.new(); hv.add_theme_constant_override("separation", 10); hv.custom_minimum_size.x = 380; title_help.add_child(hv)
	_title("HOW TO PLAY", hv)
	var h := Label.new(); h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; h.add_theme_font_size_override("font_size", 16); hv.add_child(h)
	h.text = "Gather resources and keep your drone charged. Pop the 5 balloons for starter supplies and shoot enemies for loot: scavenger drones drop scrap, Walking Turrets drop ore and Rock Rollers drop stone. Any of them may drop a Battery Pack or a Repair Kit. Craft Repair Kits to mend your hull, or land on the glowing pad to recharge, slowly repair and store what you carry.\n\n"
	if w.touch: h.text += "Left thumb: move\nRight thumb: drag to aim\nHold FIRE to shoot\nHold COLLECT on trees and rocks\nBAG: inventory, crafting and pause\n▲ ▼: fly up / down"
	else: h.text += "WASD: move     Mouse: aim\nLeft click: fire\nHold right click: collect trees and rocks\nTab / I / C: inventory, crafting and pause\n1-6: quick bar     B: use a battery     H: use a repair kit\nSpace / Shift: fly up / down"
	slots_pan = PanelContainer.new(); slots_pan.add_theme_stylebox_override("panel", title_help.get_theme_stylebox("panel")); row.add_child(slots_pan)
	var sv := VBoxContainer.new(); sv.add_theme_constant_override("separation", 10); slots_pan.add_child(sv)
	_title("CHOOSE A SAVE", sv)
	for i in w.Save.SLOTS:
		var r := HBoxContainer.new(); r.add_theme_constant_override("separation", 8); sv.add_child(r)
		var b := _button("", r, Vector2(470, 50)); b.add_theme_font_size_override("font_size", 15); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func(): w.Save.slot = i; get_tree().reload_current_scene())
		var x := _button("Delete", r, Vector2(96, 50)); x.add_theme_font_size_override("font_size", 15)
		x.pressed.connect(func():
			if x.text == "Delete": x.text = "Sure?"; return
			w.Save.erase(i); _slot_refresh())
		slot_rows.append([b, x])
	title_help.hide(); slots_pan.hide(); title_root.hide()

func _slot_refresh():
	for i in slot_rows.size():
		var has: bool = not w.Save.peek(i).is_empty()
		slot_rows[i][0].text = w.Save.summary(i); slot_rows[i][1].text = "Delete"; slot_rows[i][1].visible = has

func boot():
	if w.Save.slot >= 0:
		var msg := "Back to your last save" if w.gameover.returned else ("Slot %d loaded" if w.Save.peek(w.Save.slot).size() else "New world in slot %d") % (w.Save.slot + 1)
		w.save.write()
		if w.touch: play(); w.toast(msg, 3.0)
		else:  # the browser only locks the mouse after a click, so ask for one
			w.state = "start"; w.banner.text = msg + "\n\nClick to continue"; w.banner.show(); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else: w.state = "start"; title_root.show(); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func play():
	title_root.hide(); w.state = "playing"; w.free_t = -1.0
	var p = w.get_node("Player"); p.firing = false; p.cooldown = 0.3
	if not w.touch: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func is_open() -> bool: return root.visible
func toggle(): close() if root.visible else open()

func open():
	if w.state != "playing": return
	w.state = "menu"; root.show(); refresh(); w.sfx("open", null, -10); w.save.write()  # pausing saves
	var p = w.get_node("Player"); p.firing = false; p.collecting = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close():
	if root.visible: w.sfx("close", null, -10)
	root.hide(); if opt_root.visible: close_options()
	w.state = "playing"; w.free_t = -1.0  # grace while the browser re-locks the mouse
	if not w.touch: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---- Options: Sound and Graphics tabs, shared by the main menu and the pause menu ----
func _options_ui(cl: CanvasLayer):
	if FileAccess.file_exists(SETTINGS):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS))
		if d is Dictionary:
			var cu: Dictionary = settings.custom.duplicate(); if d.get("custom") is Dictionary: cu.merge(d.custom, true)
			settings.merge(d, true); settings.custom = cu; settings.gfx = int(settings.gfx)
			for k in cu: cu[k] = int(cu[k])
	saved = settings.duplicate(true)
	opt_root = Control.new(); opt_root.set_anchors_preset(Control.PRESET_FULL_RECT); cl.add_child(opt_root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.35); dim.set_anchors_preset(Control.PRESET_FULL_RECT); opt_root.add_child(dim)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); opt_root.add_child(cc)
	var pan := PanelContainer.new(); pan.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.06, 1.0), Color(0.85, 0.5, 0.2), 14, 24)); cc.add_child(pan)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 16); v.custom_minimum_size = Vector2(520, 330); pan.add_child(v)
	var t := _title("OPTIONS", v, 28); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var tabs := HBoxContainer.new(); tabs.add_theme_constant_override("separation", 10); tabs.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_child(tabs)
	for i in 2:
		var b := _button(["Sound", "Graphics"][i], tabs, Vector2(160, 46)); b.pressed.connect(_opt_tab.bind(i)); opt_tabs.append(b)
	# sound page
	var sp := VBoxContainer.new(); sp.add_theme_constant_override("separation", 14); v.add_child(sp); opt_pages.append(sp)
	for k in ["volume", "music", "sfx"]:  # one row each: name and % on the left, slider on the right
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); sp.add_child(row)
		var lb := Label.new(); lb.add_theme_font_size_override("font_size", 18); lb.custom_minimum_size.x = 170; row.add_child(lb); vol_lbls.append(lb)
		var sl := _slider(0, 100, 5); sl.value = settings[k]
		sl.value_changed.connect(func(x): settings[k] = x; _apply_sound(); if k != "music": click.play())
		row.add_child(sl); vol_sl.append(sl)
	mute_btn = _button("", sp, Vector2(220, 50)); mute_btn.pressed.connect(func(): settings.mute = not settings.mute; _apply_sound())
	_save_row(sp, SOUND_KEYS)
	# graphics page
	var gp := VBoxContainer.new(); gp.add_theme_constant_override("separation", 14); v.add_child(gp); opt_pages.append(gp)
	var gl := Label.new(); gl.text = "Graphics quality"; gl.add_theme_font_size_override("font_size", 18); gp.add_child(gl)
	var gh := HBoxContainer.new(); gh.add_theme_constant_override("separation", 10); gp.add_child(gh)
	for i in 4:
		var b := _button(["Low", "Medium", "High", "Custom"][i], gh, Vector2(118, 50)); b.pressed.connect(func(): settings.gfx = i; _apply_gfx()); gfx_btns.append(b)
	gfx_lbl = Label.new(); gfx_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; gfx_lbl.custom_minimum_size.x = 480; gfx_lbl.modulate.a = 0.8; gp.add_child(gfx_lbl)
	for o in GFX_SLIDERS:
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); gp.add_child(row)
		var lb := Label.new(); lb.add_theme_font_size_override("font_size", 18); lb.custom_minimum_size.x = 210; row.add_child(lb); gfx_sl_lbls.append(lb)
		var sl := _slider(o[2], o[3], o[4]); row.add_child(sl); gfx_sl.append(sl)
		sl.value_changed.connect(func(x): settings.custom[o[0]] = int(x); _apply_gfx(); click.play())
	_save_row(gp, GFX_KEYS)
	var sp2 := Control.new(); sp2.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.add_child(sp2)
	var back := _button("Back", v, Vector2(200, 50)); back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; back.pressed.connect(close_options)
	opt_root.hide(); _opt_tab(0); _apply_sound(); _apply_gfx()

func open_options(): opt_root.show(); _opt_tab(0)
func close_options():  # unsaved changes go back to the last saved settings
	settings = saved.duplicate(true); _apply_sound(); _apply_gfx(); opt_root.hide()

func _slider(lo: float, hi: float, st: float) -> HSlider:
	var sl := HSlider.new(); sl.min_value = lo; sl.max_value = hi; sl.step = st; sl.custom_minimum_size = Vector2(260, 32)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.add_theme_stylebox_override("slider", _style(Color(0, 0, 0, 0.4), Color(1, 1, 1, 0.15), 6, 4))
	sl.add_theme_stylebox_override("grabber_area", _style(Color(0.85, 0.5, 0.2, 0.8), Color(0.85, 0.5, 0.2), 6, 4))
	sl.add_theme_stylebox_override("grabber_area_highlight", _style(Color(1, 0.6, 0.25, 0.9), Color(1, 0.7, 0.3), 6, 4))
	return sl
# a Save button under a page; it lights up while that page has unsaved changes
func _save_row(p: Control, keys: Array):
	var b := _button("Saved", p, Vector2(200, 50)); b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; save_btns.append([b, keys])
	b.pressed.connect(func():
		for k in keys: saved[k] = settings[k].duplicate(true) if settings[k] is Dictionary else settings[k]
		_save_settings(); _dirty())
func _dirty():
	for e in save_btns:
		var ch := false
		for k in e[1]: ch = ch or settings[k] != saved[k]
		e[0].disabled = not ch; e[0].text = "Save changes" if ch else "Saved"
		e[0].modulate = Color(1.3, 1.15, 0.85) if ch else Color(1, 1, 1, 0.5)
func gfx_opts() -> Dictionary: return settings.custom if settings.gfx == 3 else PRESETS[settings.gfx]

func _opt_tab(i: int):
	for k in opt_pages.size():
		opt_pages[k].visible = k == i
		opt_tabs[k].modulate = Color(1.3, 1.15, 0.85) if k == i else Color(1, 1, 1, 0.7)

# bus 0 Master (All Sounds), 1 Music, 2 Effects; both feed Master
static func buses():
	if AudioServer.bus_count >= 3: return
	for n in ["Music", "Effects"]:
		AudioServer.add_bus(); var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, n); AudioServer.set_bus_send(i, "Master")
func _apply_sound():
	buses()
	AudioServer.set_bus_mute(0, settings.mute)
	for i in 3:
		var k: String = ["volume", "music", "sfx"][i]
		AudioServer.set_bus_volume_db(i, linear_to_db(settings[k] / 100.0))
		vol_lbls[i].text = "%s  %d%%" % [["All Sounds", "Music", "Effects"][i], settings[k]]
	mute_btn.text = "Sound: Off" if settings.mute else "Sound: On"
	for i in vol_sl.size(): vol_sl[i].set_value_no_signal(settings[SOUND_KEYS[i]])
	_dirty()

func _apply_gfx():
	var g: int = settings.gfx; var c := gfx_opts()
	for i in 4: gfx_btns[i].modulate = Color(1.3, 1.15, 0.85) if i == g else Color(1, 1, 1, 0.7)
	gfx_lbl.text = GFX_INFO[g]
	for i in GFX_SLIDERS.size():  # sliders follow the preset and gray out unless Custom is picked
		var o: Array = GFX_SLIDERS[i]; var v: int = c[o[0]]
		gfx_sl[i].set_value_no_signal(v); gfx_sl[i].editable = g == 3
		gfx_sl[i].modulate.a = 1.0 if g == 3 else 0.35; gfx_sl_lbls[i].modulate.a = 1.0 if g == 3 else 0.5
		gfx_sl_lbls[i].text = "%s  %s" % [o[1], o[5][v] if o[5] else "%d%%" % v]
	w.set_graphics(c); _dirty()

func _save_settings():
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(saved)); f.close()

func _select(id: String, recipe: bool):
	sel = id; sel_recipe = recipe; refresh()

func _act():
	if sel == "": return
	var cr = w.craft
	if sel_recipe: cr.craft(sel)
	elif sel in w.USABLE: w.use(sel)
	elif cr.RECIPES.has(sel) and cr.RECIPES[sel].has("scene"): cr.start_place(sel); return
	refresh()

func refresh():
	if not root.visible: return
	var cr = w.craft
	var slots: Array = w.slots()
	for i in grid.get_child_count():
		var b: Button = grid.get_child(i); var ic: Icon = b.get_node("I")
		for c in b.pressed.get_connections(): b.pressed.disconnect(c.callable)
		if i < slots.size():
			ic.id = slots[i][0]; b.get_node("N").text = str(slots[i][1]); b.pressed.connect(_select.bind(slots[i][0], false))
			b.modulate = Color(1.25, 1.15, 0.9) if slots[i][0] == sel and not sel_recipe else Color.WHITE
		else: ic.id = ""; b.get_node("N").text = ""; b.modulate = Color.WHITE
		ic.queue_redraw()
	cap_lbl.text = "Carrying %d / %d slots" % [slots.size(), w.SLOTS]
	var parts := []
	for k in w.bank: parts.append("%s %d" % [k.capitalize(), w.bank[k]])
	base_lbl.text = "Stored at base:  " + "   ".join(parts)
	for b in cgrid.get_children():
		var id: String = b.get_meta("id")
		b.modulate = Color(1.25, 1.15, 0.9) if id == sel and sel_recipe else (Color.WHITE if cr.affordable(id) else Color(1, 1, 1, 0.45))
		b.get_node("N").text = ""
		b.get_node("I").queue_redraw()
	for c in cost_box.get_children(): c.queue_free()
	if sel == "" or (not sel_recipe and w.count(sel) <= 0):
		sel = ""; name_lbl.text = "Select an item or a recipe"; desc_lbl.text = "Crafting uses resources stored at base first, then what you carry."; act_btn.hide(); qb_btn.hide(); return
	var r: Dictionary = cr.RECIPES.get(sel, {})
	name_lbl.text = r.get("name", sel.capitalize()) + ("" if sel_recipe else "  x%d" % w.count(sel))
	desc_lbl.text = r.get("desc", "Raw resource. Land on the pad to store it at base.")
	act_btn.show(); act_btn.disabled = false
	qb_btn.visible = not sel_recipe and w.craft.kit.has(sel)
	qb_btn.text = "Remove from Quick Bar" if w.qbar.has(sel) else "Add to Quick Bar"
	if sel_recipe:
		act_btn.text = "Craft"; act_btn.disabled = not cr.affordable(sel)
		for k in r.cost:
			var l := Label.new(); l.add_theme_font_size_override("font_size", 16)
			l.text = "%s %d/%d" % [k.capitalize(), cr.have(k), r.cost[k]]
			l.add_theme_color_override("font_color", w.RES_COL[k] if cr.have(k) >= r.cost[k] else Color(1, 0.4, 0.35)); cost_box.add_child(l)
	elif sel in w.USABLE: act_btn.text = "Use"
	elif r.has("scene"): act_btn.text = "Place"
	else: act_btn.hide()

func _unhandled_input(e):
	if not (e is InputEventKey and e.pressed and not e.echo): return
	if e.keycode in [KEY_TAB, KEY_I, KEY_C] and (w.state == "playing" or w.state == "menu"):
		if w.craft.placing != "": w.craft.cancel()
		toggle(); get_viewport().set_input_as_handled()
	elif e.keycode == KEY_ESCAPE and w.state == "menu" and not OS.has_feature("web"): close(); get_viewport().set_input_as_handled()
	elif e.keycode == KEY_B and w.state == "playing": w.use_battery()
	elif e.keycode == KEY_H and w.state == "playing": w.use_repair()
	elif e.keycode == KEY_F and w.state == "playing": w.scan()
