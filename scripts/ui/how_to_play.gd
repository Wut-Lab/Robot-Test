class_name HowToPlay
extends Node
## How to Play: one screen used from the title and the pause menu. Short sections under headings,
## in a scroll box that fits the screen (drag or wheel to scroll), with controls for PC or touch.
## Done (or Esc) closes it.

const SECTIONS := [
	["The goal", "Gather resources, build up your base and keep your drone alive through the days and nights."],
	["Your drone", "BATTERY drains as you fly, shoot and collect. HULL is your health. Land on your Charging Port (home, under the tall light beam) to recharge, slowly repair and store everything you carry."],
	["Gathering", "Point the collector beam at trees (wood), grey rocks (stone), orange ore rocks (ore) and scrap piles (scrap and copper). Pop the 5 balloons for starter supplies. Enemies drop loot too."],
	["Crafting and building", "Open the BAG to see what you carry and what you can craft. Crafting uses what is stored at base first, then what you carry. Walls, floors, roofs, turrets and a new Charging Port can be placed in the world. Put items on the quick bar for one-tap use."],
	["Enemies", "Scavengers (flying, drop scrap), Walking Turrets (drop ore) and Rock Rollers (kick rocks, drop stone). Any of them may drop a Battery Pack or a Repair Kit. Now and then the Scrap Dragon sweeps past: leave it and it flies off, shoot it and it fights, but it carries a rare Dragon Core."],
	["Night", "Nights are dark and busier. Swarms of Spark Moths cling on and drain your battery: shoot them off. Your drone has a headlight and the port a lamp."],
	["If your drone is lost", "It is rebuilt at your Charging Port. Half of what it carried waits in a glowing crate where it crashed, for 5 minutes. Everything stored at base is safe."],
]
const TOUCH_CONTROLS := [["Left thumb", "move"], ["Right thumb", "drag to look and aim"], ["FIRE", "hold to shoot"], ["COLLECT", "hold on trees, rocks and scrap"],
	["Arrows", "fly up / down"], ["BAG", "inventory, crafting and pause"], ["SCAN", "show nearby resources and enemies"], ["Quick bar", "tap an item, then COLLECT uses or places it"], ["Options > Controls", "look speed and auto-fire"]]
const PC_CONTROLS := [["W A S D", "move"], ["Mouse", "look and aim"], ["Left click", "shoot"], ["Hold right click", "collect trees, rocks and scrap"],
	["Space / Shift", "fly up / down"], ["Tab", "inventory, crafting and pause"], ["F", "scan for resources and enemies"], ["1 - 6", "pick a quick bar item (right click uses or places it)"],
	["B / H", "use a Battery Pack / Repair Kit"], ["R or wheel", "rotate a piece while placing"], ["Options > Controls", "look speed"]]

var root: Control
var scroll: ScrollContainer

@onready var w: World = get_parent()


func build(parent: CanvasLayer) -> void:
	var s := UiKit.screen(parent, 0.6); root = s[0]
	var pan := PanelContainer.new(); pan.add_theme_stylebox_override("panel", UiKit.style(Color(UiKit.PANEL, 1.0), UiKit.ACCENT, 14, 20)); s[1].add_child(pan)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 12); pan.add_child(v)
	var head := HBoxContainer.new(); v.add_child(head)
	var t := UiKit.title("HOW TO PLAY", head, 26); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.ui.button("Done", head, Vector2(130, 46)).pressed.connect(close)
	scroll = ScrollContainer.new(); scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; v.add_child(scroll)
	var body := VBoxContainer.new(); body.add_theme_constant_override("separation", 14); body.custom_minimum_size.x = 600
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(body)
	for sec in SECTIONS: _section(body, sec[0], sec[1])
	UiKit.title("Controls" if not w.touch else "Touch controls", body, 20)
	var g := GridContainer.new(); g.columns = 2; g.add_theme_constant_override("h_separation", 18); g.add_theme_constant_override("v_separation", 6); body.add_child(g)
	for c in (TOUCH_CONTROLS if w.touch else PC_CONTROLS):
		var k := Label.new(); k.text = c[0]; k.add_theme_font_size_override("font_size", 17); k.add_theme_color_override("font_color", Color(1, 0.85, 0.6)); g.add_child(k)
		var d := Label.new(); d.text = c[1]; d.add_theme_font_size_override("font_size", 17); d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL; d.custom_minimum_size.x = 380; g.add_child(d)
	root.hide()
	get_viewport().size_changed.connect(_fit); _fit()


func _section(p: Control, head: String, text: String) -> void:
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 2); p.add_child(box)
	UiKit.title(head, box, 20)
	var l := Label.new(); l.text = text; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.add_theme_font_size_override("font_size", 17)
	l.custom_minimum_size.x = 600; l.modulate.a = 0.9; box.add_child(l)


## The scroll box takes whatever height the screen has to spare.
func _fit() -> void:
	scroll.custom_minimum_size = Vector2(620, maxf(200.0, get_viewport().get_visible_rect().size.y - 150.0))


func open() -> void: _fit(); scroll.scroll_vertical = 0; root.show()
func close() -> void: root.hide()
func is_open() -> bool: return root.visible


func _unhandled_input(e: InputEvent) -> void:
	if root.visible and e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		close(); get_viewport().set_input_as_handled()
