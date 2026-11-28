class_name Hud
extends CanvasLayer
## Heads-up display: battery and hull bars, the inventory readout, the centre message line (toasts),
## the "click to continue" banner, the crosshair and the red hit flash.
## It is also the canvas the menus and quick bar draw on.

var message: Label        # centre-top line for toasts and warnings
var inv_lbl: Label        # resources and kit, top right
var bat_bar: ProgressBar
var hull_bar: ProgressBar
var banner: Label         # centre panel, e.g. "Slot 1 loaded / Click to continue"
var crosshair: Label
var flash: ColorRect
var toast_t := 0.0
var alert_on := false     # the message line is a red warning
var boss_bar: ProgressBar  # the Scrap Dragon's health while it fights
var clock: Label          # time of day, under the bars

@onready var w: World = get_parent()


func _ready() -> void:
	message = Label.new(); message.add_theme_font_size_override("font_size", 24)
	message.add_theme_color_override("font_outline_color", Color.BLACK); message.add_theme_constant_override("outline_size", 6)
	message.set_anchors_preset(Control.PRESET_CENTER_TOP); message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; message.position.y = 76; add_child(message)
	inv_lbl = message.duplicate(); inv_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT); inv_lbl.add_theme_font_size_override("font_size", 20)
	inv_lbl.grow_horizontal = Control.GROW_DIRECTION_BEGIN; inv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	inv_lbl.offset_right = -20; inv_lbl.offset_top = 12; add_child(inv_lbl)
	bat_bar = _bar(14, Color(0.3, 0.85, 1.0)); hull_bar = _bar(48, Color(0.95, 0.45, 0.3))
	boss_bar = _bar(0, Color(0.95, 0.35, 0.1)); boss_bar.size = Vector2(380, 24); boss_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar.offset_left = -190; boss_bar.offset_right = 190; boss_bar.offset_top = 72; boss_bar.offset_bottom = 96
	boss_bar.get_node("L").text = "SCRAP DRAGON"; boss_bar.hide()
	clock = message.duplicate(); clock.set_anchors_preset(Control.PRESET_TOP_LEFT); clock.grow_horizontal = Control.GROW_DIRECTION_END
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; clock.position = Vector2(22, 80); clock.add_theme_font_size_override("font_size", 18); add_child(clock)
	banner = message.duplicate(); banner.set_anchors_preset(Control.PRESET_CENTER); banner.position = Vector2.ZERO
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner.grow_vertical = Control.GROW_DIRECTION_BOTH; banner.add_theme_font_size_override("font_size", 24)
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0, 0, 0, 0.55); bg.set_corner_radius_all(12); bg.set_content_margin_all(24)
	banner.add_theme_stylebox_override("normal", bg); add_child(banner); banner.hide()


## Adds the hit flash and crosshair. Called after the menus are built so these draw on top.
func add_overlays() -> void:
	flash = ColorRect.new(); flash.color = Color(1, 0.1, 0.05, 0); flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(flash)
	crosshair = Label.new(); crosshair.text = "+"; crosshair.set_anchors_preset(Control.PRESET_CENTER); crosshair.add_theme_font_size_override("font_size", 32)
	crosshair.grow_horizontal = Control.GROW_DIRECTION_BOTH; crosshair.grow_vertical = Control.GROW_DIRECTION_BOTH
	crosshair.add_theme_color_override("font_outline_color", Color.BLACK); crosshair.add_theme_constant_override("outline_size", 4); add_child(crosshair)


func _bar(y: float, col: Color) -> ProgressBar:
	var b := ProgressBar.new(); b.show_percentage = false; b.position = Vector2(20, y); b.size = Vector2(230, 28)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0, 0, 0, 0.5); bg.set_corner_radius_all(6)
	var fg := StyleBoxFlat.new(); fg.bg_color = col; fg.set_corner_radius_all(6)
	b.add_theme_stylebox_override("background", bg); b.add_theme_stylebox_override("fill", fg)
	var l := Label.new(); l.name = "L"; l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.BLACK); l.add_theme_constant_override("outline_size", 5)
	b.add_child(l); add_child(b); return b


## Shows a message for a few seconds.
func toast(t: String, secs := 2.5) -> void:
	message.text = t; toast_t = secs; alert_on = false


## A big flashing red warning.
func alert(t: String, secs := 3.0) -> void:
	toast(t, secs); alert_on = true


## A toast for "can't do that", with a buzz.
func deny(t: String, secs := 1.5) -> void:
	toast(t, secs); w.fx.sfx("deny", null, -10)


func hit_flash() -> void:
	flash.color.a = 0.35; create_tween().tween_property(flash, "color:a", 0.0, 0.4)


func _process(d: float) -> void:
	var p: Player = w.player
	var playing := w.state == "playing"
	crosshair.visible = playing; inv_lbl.visible = playing; clock.visible = playing
	bat_bar.visible = playing or w.state == "menu"; hull_bar.visible = bat_bar.visible  # not over the title screen
	clock.text = w.daynight.clock() + ("  NIGHT" if w.daynight.night else "")
	clock.modulate = Color(0.7, 0.8, 1) if w.daynight.night else Color(1, 0.95, 0.8)
	var bf: float = p.battery / p.max_battery
	bat_bar.value = bf * 100; hull_bar.value = p.hull / p.max_hull * 100
	bat_bar.get_node("L").text = "%s %d%%" % ["CHARGING" if p.charging else "BATTERY", roundi(bf * 100)]  # plain text: the web font has no ⚡
	hull_bar.get_node("L").text = "HULL %d%%" % roundi(p.hull / p.max_hull * 100)
	bat_bar.modulate.a = 1.0 if bf > 0.2 or p.charging else 0.5 + 0.5 * absf(sin(Time.get_ticks_msec() * 0.008))
	# the message line falls back to placement help and battery warnings once a toast has expired
	var dr = w.enemies.dragon
	boss_bar.visible = playing and is_instance_valid(dr) and dr.mode == "fight"
	if boss_bar.visible: boss_bar.value = dr.hp / ScrapDragon.MAX_HP * 100
	message.position.y = 104 if boss_bar.visible else 76
	toast_t -= d
	if toast_t <= 0: alert_on = false
	message.add_theme_font_size_override("font_size", 40 if alert_on else 24)
	message.modulate = Color(1, 0.3, 0.2) if alert_on and fmod(toast_t, 0.4) > 0.12 else (Color(1, 0.6, 0.5) if alert_on else Color.WHITE)
	if toast_t <= 0:
		var cr: Crafting = w.craft
		message.text = ""
		if cr.placing != "":
			message.text = "%s %d°: %s" % [cr.RECIPES[cr.placing].name, roundi(rad_to_deg(cr.rot)) % 360,
				"PLACE to build • ROTATE to turn • tap the slot to put away" if w.touch else "click to place • R / wheel rotate • Tab to put away"]
		if playing and bf <= 0: message.text = "Battery empty! Limp back to the pad"
		elif playing and bf < 0.2 and cr.placing == "": message.text = "Battery low, return to the pad"
	inv_lbl.text = w.inventory.readout()
