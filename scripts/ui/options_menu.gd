class_name OptionsMenu
extends Node
## Options (from the title screen and the pause menu): Sound and Graphics tabs.
## Every change applies and is saved to user://settings.json straight away; Done (or Esc) closes.
## Moving a graphics slider switches the quality to Custom, starting from the preset that was on.

const SETTINGS := "user://settings.json"
const GFX_NAMES := ["Low", "Medium", "High", "Custom"]
const GFX_INFO := ["Low: no shadows, light grass, no dust. Best for phones and older computers.",
	"Medium: shadows nearby, more grass and flowers, floating dust.",
	"High: long soft shadows, full grass and flowers, smoother edges.",
	"Custom: your own mix. Move any slider below."]
const PRESETS := [{"shadow": 0, "grass": 30, "aa": 0, "dust": 0}, {"shadow": 2, "grass": 60, "aa": 0, "dust": 1},
	{"shadow": 3, "grass": 100, "aa": 1, "dust": 1}]
# slider key, name, min, max, step, value names (empty = show %)
const GFX_SLIDERS := [["shadow", "Shadows", 0, 3, 1, ["Off", "Low", "Medium", "High"]], ["grass", "Grass", 10, 100, 10, []],
	["aa", "Smooth edges", 0, 2, 1, ["Off", "2x", "4x"]], ["dust", "Dust", 0, 1, 1, ["Off", "On"]]]
const BUS_KEYS := ["volume", "music", "sfx"]          # bus 0 Master, 1 Music, 2 Effects
const BUS_NAMES := ["All Sounds", "Music", "Effects"]

var settings := {"volume": 80.0, "music": 80.0, "sfx": 80.0, "mute": false, "look": 100.0, "autofire": false, "gfx": 0,  # graphics start on Low; 3 = Custom
	"custom": {"shadow": 2, "grass": 60, "aa": 0, "dust": 1}}
var saved := {}  # what is on disk
var root: Control
var tabs := []; var pages := []
var vol_lbls := []; var vol_sl := []
var mute_btn: Button
var gfx_btns := []; var gfx_lbl: Label
var gfx_sl := []; var gfx_sl_lbls := []

@onready var w: World = get_parent()


## Music and Effects buses, both feeding Master. Safe to call more than once.
static func ensure_buses() -> void:
	if AudioServer.bus_count >= 3: return
	for n in ["Music", "Effects"]:
		AudioServer.add_bus(); var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, n); AudioServer.set_bus_send(i, "Master")


func _load() -> void:
	if not FileAccess.file_exists(SETTINGS): return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS))
	if not d is Dictionary: return
	var cu: Dictionary = settings.custom.duplicate()
	if d.get("custom") is Dictionary: cu.merge(d.custom, true)
	settings.merge(d, true); settings.custom = cu
	settings.gfx = clampi(int(settings.gfx), 0, 3)
	for o in GFX_SLIDERS: cu[o[0]] = clampi(int(cu.get(o[0], 0)), o[2], o[3])


func build(parent: CanvasLayer) -> void:
	_load()
	saved = settings.duplicate(true)
	var ui: UiKit = w.ui
	var s := UiKit.screen(parent, 0.35); root = s[0]
	var pan := PanelContainer.new(); pan.add_theme_stylebox_override("panel", UiKit.style(Color(UiKit.PANEL, 1.0), UiKit.ACCENT, 14, 24)); s[1].add_child(pan)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 12); v.custom_minimum_size = Vector2(540, 300); pan.add_child(v)
	var th := HBoxContainer.new(); th.add_theme_constant_override("separation", 10); v.add_child(th)
	UiKit.title("OPTIONS", th, 26).custom_minimum_size.x = 130
	for i in 3:
		var b := ui.button(["Sound", "Graphics", "Controls"][i], th, Vector2(130, 46)); b.pressed.connect(_tab.bind(i)); tabs.append(b)
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; th.add_child(sp)
	UiKit.primary(ui.button("Done", th, Vector2(110, 46))); th.get_child(-1).pressed.connect(close)
	_sound_page(v, ui)
	_graphics_page(v, ui)
	_controls_page(v, ui)
	var note := Label.new(); note.text = "Changes are saved automatically."; note.add_theme_font_size_override("font_size", 14); note.modulate.a = 0.55
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(note)
	root.hide(); _tab(0); _apply_sound(); _apply_gfx(); _apply_controls()


func _sound_page(v: Control, ui: UiKit) -> void:
	var sp := VBoxContainer.new(); sp.add_theme_constant_override("separation", 12); v.add_child(sp); pages.append(sp)
	for k in BUS_KEYS:  # one row each: name and % on the left, slider on the right
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); sp.add_child(row)
		var lb := Label.new(); lb.add_theme_font_size_override("font_size", 18); lb.custom_minimum_size.x = 170; row.add_child(lb); vol_lbls.append(lb)
		var sl := UiKit.slider(0, 100, 5); sl.value = settings[k]
		sl.value_changed.connect(func(x): _on_volume(k, x))
		row.add_child(sl); vol_sl.append(sl)
	mute_btn = ui.button("", sp, Vector2(260, 50)); mute_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mute_btn.pressed.connect(func(): settings.mute = not settings.mute; _apply_sound())


func _graphics_page(v: Control, ui: UiKit) -> void:
	var gp := VBoxContainer.new(); gp.add_theme_constant_override("separation", 8); v.add_child(gp); pages.append(gp)
	var gh := HBoxContainer.new(); gh.add_theme_constant_override("separation", 10); gp.add_child(gh)
	for i in GFX_NAMES.size():
		var b := ui.button(GFX_NAMES[i], gh, Vector2(126, 48)); b.pressed.connect(func(): settings.gfx = i; _apply_gfx()); gfx_btns.append(b)
	gfx_lbl = Label.new(); gfx_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; gfx_lbl.custom_minimum_size.x = 520; gfx_lbl.modulate.a = 0.8
	gfx_lbl.add_theme_font_size_override("font_size", 16); gp.add_child(gfx_lbl)
	for o in GFX_SLIDERS:
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); gp.add_child(row)
		var lb := Label.new(); lb.add_theme_font_size_override("font_size", 18); lb.custom_minimum_size.x = 210; row.add_child(lb); gfx_sl_lbls.append(lb)
		var sl := UiKit.slider(o[2], o[3], o[4]); row.add_child(sl); gfx_sl.append(sl)
		sl.value_changed.connect(func(x): _on_gfx_slider(o[0], int(x)); ui.click.play())


var look_lbl: Label; var look_sl: HSlider; var auto_btn: Button

## Controls: look speed (mouse and touch) and, on phones, auto-fire.
func _controls_page(v: Control, ui: UiKit) -> void:
	var cp := VBoxContainer.new(); cp.add_theme_constant_override("separation", 12); v.add_child(cp); pages.append(cp)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); cp.add_child(row)
	look_lbl = Label.new(); look_lbl.add_theme_font_size_override("font_size", 18); look_lbl.custom_minimum_size.x = 210; row.add_child(look_lbl)
	look_sl = UiKit.slider(25, 200, 5); row.add_child(look_sl)
	look_sl.value_changed.connect(func(x): settings.look = x; _apply_controls())
	auto_btn = ui.button("", cp, Vector2(300, 50)); auto_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	auto_btn.pressed.connect(func(): settings.autofire = not settings.autofire; _apply_controls())
	var n := Label.new(); n.add_theme_font_size_override("font_size", 15); n.modulate.a = 0.7; n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size.x = 520; cp.add_child(n)
	n.text = "Auto-fire shoots by itself while your crosshair is on an enemy." if w.touch else "Auto-fire is for touch screens."
	auto_btn.visible = w.touch


func _apply_controls() -> void:
	look_lbl.text = "Look speed  %d%%" % settings.look; look_sl.set_value_no_signal(settings.look)
	auto_btn.text = "Auto-fire: ON" if settings.autofire else "Auto-fire: OFF"
	auto_btn.modulate = Color(1.3, 1.15, 0.85) if settings.autofire else Color.WHITE
	_autosave()


func _on_volume(k: String, x: float) -> void:
	settings[k] = x; _apply_sound()
	if k != "music": w.ui.click.play()  # a tick to hear the level (music is already playing)


## A slider was moved: switch to Custom (starting from the preset that was on) and change that one value.
func _on_gfx_slider(k: String, x: int) -> void:
	if settings.gfx != 3: settings.custom = gfx_opts().duplicate(); settings.gfx = 3
	settings.custom[k] = x; _apply_gfx()


func open() -> void: root.show(); _tab(0)
func is_open() -> bool: return root.visible
func close() -> void: root.hide()


func _unhandled_input(e: InputEvent) -> void:
	if root.visible and e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		close(); get_viewport().set_input_as_handled()


## The graphics options in effect: the chosen preset, or the custom slider values.
func gfx_opts() -> Dictionary: return settings.custom if settings.gfx == 3 else PRESETS[settings.gfx]


## Saves the settings if anything changed since the last save.
func _autosave() -> void:
	if settings == saved: return
	saved = settings.duplicate(true); _write()


func _tab(i: int) -> void:
	for k in pages.size():
		pages[k].visible = k == i
		tabs[k].modulate = Color(1.3, 1.15, 0.85) if k == i else Color(1, 1, 1, 0.7)


func _apply_sound() -> void:
	ensure_buses()
	AudioServer.set_bus_mute(0, settings.mute)
	for i in BUS_KEYS.size():
		var k: String = BUS_KEYS[i]
		AudioServer.set_bus_volume_db(i, linear_to_db(settings[k] / 100.0))
		vol_lbls[i].text = "%s  %d%%" % [BUS_NAMES[i], settings[k]]
		vol_sl[i].set_value_no_signal(settings[k])
	mute_btn.text = "Unmute All Sound" if settings.mute else "Mute All Sound"
	mute_btn.modulate = Color(1.4, 0.75, 0.6) if settings.mute else Color.WHITE
	for i in vol_sl.size(): vol_sl[i].modulate.a = 0.4 if settings.mute else 1.0
	_autosave()


func _apply_gfx() -> void:
	var g: int = settings.gfx; var c := gfx_opts()
	for i in gfx_btns.size(): gfx_btns[i].modulate = Color(1.3, 1.15, 0.85) if i == g else Color(1, 1, 1, 0.7)
	gfx_lbl.text = GFX_INFO[g]
	for i in GFX_SLIDERS.size():  # sliders always show what is in use; moving one switches to Custom
		var o: Array = GFX_SLIDERS[i]; var v: int = c[o[0]]
		gfx_sl[i].set_value_no_signal(v)
		gfx_sl_lbls[i].text = "%s  %s" % [o[1], o[5][v] if o[5] else "%d%%" % v]
	w.set_graphics(c); _autosave()


func _write() -> void:
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(saved)); f.close()
