class_name UiKit
extends Node
## Shared look and feel for every menu: panel styles, titles, buttons, sliders and inventory slots.
## Buttons grow on hover and squash on press with a soft tick and a short vibration.

const SLOT := 60
const ACCENT := Color(0.85, 0.5, 0.2)
const PANEL := Color(0.1, 0.08, 0.06, 0.94)
const TITLE := Color(1, 0.82, 0.55)

var click: AudioStreamPlayer


func _ready() -> void:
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


static func style(col: Color, border: Color, r := 12, pad := 16) -> StyleBoxFlat:
	var b := StyleBoxFlat.new(); b.bg_color = col; b.border_color = border; b.set_border_width_all(2)
	b.set_corner_radius_all(r); b.set_content_margin_all(pad); return b


static func panel_style(r := 12, pad := 16) -> StyleBoxFlat: return style(PANEL, ACCENT, r, pad)


static func title(t: String, p: Control, sz := 22) -> Label:
	var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", sz); l.add_theme_color_override("font_color", TITLE)
	p.add_child(l); return l


## A full-screen layer with a dimmed backdrop and a centred container; returns [root, centre].
static func screen(parent: Node, dim_alpha: float) -> Array:
	var root := Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); parent.add_child(root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, dim_alpha); dim.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(dim)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(cc)
	return [root, cc]


## The controls summary shown in How to Play.
static func controls_text(touch: bool) -> String:
	if touch:
		return "Left thumb: move\nRight thumb: drag to aim\nHold FIRE to shoot\nHold COLLECT on trees and rocks\nBAG: inventory, crafting and pause\nSCAN: scan pulse\nArrow buttons: fly up / down\nTap a quick bar slot, then COLLECT uses or places it"
	return "WASD: move     Mouse: aim\nLeft click: fire\nHold right click: collect trees and rocks\nTab / I / C: inventory, crafting and pause\n1-6: quick bar (right click uses / places)\nB: use a battery     H: use a repair kit\nF: scan pulse     R: rotate a piece\nSpace / Shift: fly up / down"


func button(t: String, p: Control, sz := Vector2(220, 52)) -> Button:
	var b := Button.new(); b.text = t; b.custom_minimum_size = sz; b.add_theme_font_size_override("font_size", 20); b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", style(Color(ACCENT, 0.25), Color(ACCENT, 0.7), 10, 8))
	b.add_theme_stylebox_override("hover", style(Color(ACCENT, 0.45), Color(1, 0.75, 0.4), 10, 8))
	b.add_theme_stylebox_override("pressed", style(Color(ACCENT, 0.65), Color(1, 0.85, 0.5), 10, 8))
	b.add_theme_stylebox_override("disabled", style(Color(0.3, 0.3, 0.3, 0.2), Color(1, 1, 1, 0.1), 10, 8))
	p.add_child(b); juice(b); return b


## An inventory slot button holding an ItemIcon "I" and a count label "N".
func slot() -> Button:
	var b := Button.new(); b.custom_minimum_size = Vector2(SLOT, SLOT); b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", style(Color(0, 0, 0, 0.35), Color(1, 1, 1, 0.12), 8, 0))
	b.add_theme_stylebox_override("hover", style(Color(1, 1, 1, 0.08), Color(1, 0.8, 0.5, 0.6), 8, 0))
	b.add_theme_stylebox_override("pressed", style(Color(1, 1, 1, 0.12), Color(1, 0.8, 0.5, 0.9), 8, 0))
	b.add_theme_stylebox_override("disabled", style(Color(0, 0, 0, 0.25), Color(1, 1, 1, 0.06), 8, 0))
	var ic := ItemIcon.new(); ic.name = "I"; ic.size = Vector2(SLOT, SLOT); ic.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(ic)
	var n := Label.new(); n.name = "N"; n.add_theme_font_size_override("font_size", 15); n.add_theme_color_override("font_outline_color", Color.BLACK)
	n.add_theme_constant_override("outline_size", 5); n.position = Vector2(4, SLOT - 22); n.size = Vector2(SLOT - 8, 20); n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; b.add_child(n)
	juice(b); return b


static func slider(lo: float, hi: float, st: float) -> HSlider:
	var sl := HSlider.new(); sl.min_value = lo; sl.max_value = hi; sl.step = st; sl.custom_minimum_size = Vector2(260, 32)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.add_theme_stylebox_override("slider", style(Color(0, 0, 0, 0.4), Color(1, 1, 1, 0.15), 6, 4))
	sl.add_theme_stylebox_override("grabber_area", style(Color(ACCENT, 0.8), ACCENT, 6, 4))
	sl.add_theme_stylebox_override("grabber_area_highlight", style(Color(1, 0.6, 0.25, 0.9), Color(1, 0.7, 0.3), 6, 4))
	return sl


## Hover grows a touch, press squashes with a tick and a short buzz, release springs back.
func juice(b: Button) -> void:
	b.resized.connect(func(): b.pivot_offset = b.size / 2)
	b.mouse_entered.connect(func(): _tween(b, 1.0 if b.disabled else 1.06, 0.12))
	b.mouse_exited.connect(func(): _tween(b, 1.0, 0.12))
	b.button_down.connect(func(): _tween(b, 0.92, 0.06); click.pitch_scale = randf_range(0.95, 1.08); click.play(); buzz())
	b.button_up.connect(func(): _tween(b, 1.06 if b.is_hovered() else 1.0, 0.25, Tween.TRANS_BACK))


func _tween(b: Control, s: float, t: float, tr := Tween.TRANS_QUAD) -> void:
	var tw := b.create_tween(); tw.tween_property(b, "scale", Vector2.ONE * s, t).set_trans(tr).set_ease(Tween.EASE_OUT)


## A short vibration on phones and gamepads.
static func buzz() -> void:
	if OS.has_feature("web"): JavaScriptBridge.eval("navigator.vibrate && navigator.vibrate(12)")
	else: Input.vibrate_handheld(12)
	for j in Input.get_connected_joypads(): Input.start_joy_vibration(j, 0.15, 0.0, 0.06)
