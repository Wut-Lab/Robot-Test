class_name OptionsMenu
extends Node
## Options (from the title screen and the pause menu): Sound and Graphics tabs.
## Settings are kept in user://settings.json. Each tab has its own Save button; anything not saved
## goes back to the last saved settings when the player leaves with Back.

const SETTINGS := "user://settings.json"
const SOUND_KEYS := ["volume", "music", "sfx", "mute"]
const GFX_KEYS := ["gfx", "custom"]
const GFX_NAMES := ["Low", "Medium", "High", "Custom"]
const GFX_INFO := ["Low: no shadows, light grass, no dust. Best for phones and older computers.",
	"Medium: shadows nearby, more grass and flowers, floating dust.",
	"High: long soft shadows, full grass and flowers, smoother edges (anti-aliasing).",
	"Custom: set each option yourself with the sliders below."]
const PRESETS := [{"shadow": 0, "grass": 30, "aa": 0, "dust": 0}, {"shadow": 2, "grass": 60, "aa": 0, "dust": 1},
	{"shadow": 3, "grass": 100, "aa": 1, "dust": 1}]
# slider key, name, min, max, step, value names (empty = show %)
const GFX_SLIDERS := [["shadow", "Shadows", 0, 3, 1, ["Off", "Low", "Medium", "High"]], ["grass", "Grass", 10, 100, 10, []],
	["aa", "Smooth edges", 0, 2, 1, ["Off", "2x", "4x"]], ["dust", "Dust", 0, 1, 1, ["Off", "On"]]]
const BUS_KEYS := ["volume", "music", "sfx"]          # bus 0 Master, 1 Music, 2 Effects
const BUS_NAMES := ["All Sounds", "Music", "Effects"]

var settings := {"volume": 80.0, "music": 80.0, "sfx": 80.0, "mute": false, "gfx": 0,  # graphics start on Low; 3 = Custom
	"custom": {"shadow": 2, "grass": 60, "aa": 0, "dust": 1}}
var saved := {}  # what is on disk
var root: Control
var tabs := []; var pages := []
var vol_lbls := []; var vol_sl := []
var mute_btn: Button
var gfx_btns := []; var gfx_lbl: Label
var gfx_sl := []; var gfx_sl_lbls := []
var save_btns := []  # [button, keys it saves]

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
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 16); v.custom_minimum_size = Vector2(520, 330); pan.add_child(v)
	UiKit.title("OPTIONS", v, 28).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var th := HBoxContainer.new(); th.add_theme_constant_override("separation", 10); th.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_child(th)
	for i in 2:
		var b := ui.button(["Sound", "Graphics"][i], th, Vector2(160, 46)); b.pressed.connect(_tab.bind(i)); tabs.append(b)
	_sound_page(v, ui)
	_graphics_page(v, ui)
	var gap := Control.new(); gap.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.add_child(gap)
	var back := ui.button("Back", v, Vector2(200, 50)); back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; back.pressed.connect(close)
	root.hide(); _tab(0); _apply_sound(); _apply_gfx()


func _sound_page(v: Control, ui: UiKit) -> void:
	var sp := VBoxContainer.new(); sp.add_theme_constant_override("separation", 14); v.add_child(sp); pages.append(sp)
	for k in BUS_KEYS:  # one row each: name and % on the left, slider on the right
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); sp.add_child(row)
		var lb := Label.new(); lb.add_theme_font_size_override("font_size", 18); lb.custom_minimum_size.x = 170; row.add_child(lb); vol_lbls.append(lb)
		var sl := UiKit.slider(0, 100, 5); sl.value = settings[k]
		sl.value_changed.connect(func(x): _on_volume(k, x))
		row.add_child(sl); vol_sl.append(sl)
	mute_btn = ui.button("", sp, Vector2(220, 50)); mute_btn.pressed.connect(func(): settings.mute = not settings.mute; _apply_sound())
	_save_row(sp, SOUND_KEYS, ui)


func _graphics_page(v: Control, ui: UiKit) -> void:
	var gp := VBoxContainer.new(); gp.add_theme_constant_override("separation", 14); v.add_child(gp); pages.append(gp)
	var gl := Label.new(); gl.text = "Graphics quality"; gl.add_theme_font_size_override("font_size", 18); gp.add_child(gl)
	var gh := HBoxContainer.new(); gh.add_theme_constant_override("separation", 10); gp.add_child(gh)
	for i in GFX_NAMES.size():
		var b := ui.button(GFX_NAMES[i], gh, Vector2(118, 50)); b.pressed.connect(func(): settings.gfx = i; _apply_gfx()); gfx_btns.append(b)
	gfx_lbl = Label.new(); gfx_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; gfx_lbl.custom_minimum_size.x = 480; gfx_lbl.modulate.a = 0.8; gp.add_child(gfx_lbl)
	for o in GFX_SLIDERS:
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); gp.add_child(row)
		var lb := Label.new(); lb.add_theme_font_size_override("font_size", 18); lb.custom_minimum_size.x = 210; row.add_child(lb); gfx_sl_lbls.append(lb)
		var sl := UiKit.slider(o[2], o[3], o[4]); row.add_child(sl); gfx_sl.append(sl)
		sl.value_changed.connect(func(x): settings.custom[o[0]] = int(x); _apply_gfx(); ui.click.play())
	_save_row(gp, GFX_KEYS, ui)


func _on_volume(k: String, x: float) -> void:
	settings[k] = x; _apply_sound()
	if k != "music": w.ui.click.play()  # a tick to hear the level (music is already playing)


func open() -> void: root.show(); _tab(0)
func is_open() -> bool: return root.visible


## Leaves Options; unsaved changes go back to the last saved settings.
func close() -> void:
	settings = saved.duplicate(true); _apply_sound(); _apply_gfx(); root.hide()


## The graphics options in effect: the chosen preset, or the custom slider values.
func gfx_opts() -> Dictionary: return settings.custom if settings.gfx == 3 else PRESETS[settings.gfx]


## A Save button under a page; it lights up while that page has unsaved changes.
func _save_row(p: Control, keys: Array, ui: UiKit) -> void:
	var b := ui.button("Saved", p, Vector2(200, 50)); b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; save_btns.append([b, keys])
	b.pressed.connect(func():
		for k in keys: saved[k] = settings[k].duplicate(true) if settings[k] is Dictionary else settings[k]
		_write(); _refresh_save_buttons())


func _refresh_save_buttons() -> void:
	for e in save_btns:
		var changed := false
		for k in e[1]: changed = changed or settings[k] != saved[k]
		e[0].disabled = not changed; e[0].text = "Save changes" if changed else "Saved"
		e[0].modulate = Color(1.3, 1.15, 0.85) if changed else Color(1, 1, 1, 0.5)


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
	mute_btn.text = "Sound: Off" if settings.mute else "Sound: On"
	_refresh_save_buttons()


func _apply_gfx() -> void:
	var g: int = settings.gfx; var c := gfx_opts()
	for i in gfx_btns.size(): gfx_btns[i].modulate = Color(1.3, 1.15, 0.85) if i == g else Color(1, 1, 1, 0.7)
	gfx_lbl.text = GFX_INFO[g]
	for i in GFX_SLIDERS.size():  # sliders follow the preset and gray out unless Custom is picked
		var o: Array = GFX_SLIDERS[i]; var v: int = c[o[0]]
		gfx_sl[i].set_value_no_signal(v); gfx_sl[i].editable = g == 3
		gfx_sl[i].modulate.a = 1.0 if g == 3 else 0.35; gfx_sl_lbls[i].modulate.a = 1.0 if g == 3 else 0.5
		gfx_sl_lbls[i].text = "%s  %s" % [o[1], o[5][v] if o[5] else "%d%%" % v]
	w.set_graphics(c); _refresh_save_buttons()


func _write() -> void:
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(saved)); f.close()
