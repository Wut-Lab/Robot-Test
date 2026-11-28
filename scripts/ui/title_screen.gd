class_name TitleScreen
extends Node
## Main menu over the live world. With saves: Continue (the most recent), New Game (the first free
## slot), Load Game (the save list), How to Play and Options. With none: just Play. Starting a slot
## reloads the scene with it; boot() then starts play or shows the title.

var root: Control
var main_pan: PanelContainer   # title, Continue / New Game / Load Game / How to Play / Options
var slots_pan: PanelContainer  # the save list (Load Game); replaces the main panel while open
var slots_head: Label
var slots_note: Label
var slot_rows := []  # [load button, delete button] per slot
var slots_scroll: ScrollContainer
var cont_btn: Button
var new_btn: Button
var load_btn: Button

@onready var w: World = get_parent()


func build(parent: CanvasLayer) -> void:
	var ui: UiKit = w.ui
	var s := UiKit.screen(parent, 0.5); root = s[0]
	var row := HBoxContainer.new(); s[1].add_child(row)
	# ---- main panel ----
	main_pan = PanelContainer.new(); main_pan.add_theme_stylebox_override("panel", UiKit.panel_style(14, 22)); row.add_child(main_pan)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 10); v.custom_minimum_size.x = 320; main_pan.add_child(v)
	var t := UiKit.title("DRONE CRAFT", v, 44); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_outline_color", Color(0.4, 0.2, 0.05)); t.add_theme_constant_override("outline_size", 8)
	var sub := Label.new(); sub.text = "Gather. Build. Survive."; sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; sub.modulate.a = 0.75; v.add_child(sub)
	cont_btn = ui.button("Continue", v, Vector2(320, 66)); cont_btn.pressed.connect(func(): start(SaveSystem.latest()))
	UiKit.primary(cont_btn)
	new_btn = ui.button("New Game", v, Vector2(320, 50)); new_btn.pressed.connect(_new_game)
	load_btn = ui.button("Load Game", v, Vector2(320, 50)); load_btn.pressed.connect(func(): show_slots(""))
	ui.button("How to Play", v, Vector2(320, 50)).pressed.connect(func(): w.howto.open())
	ui.button("Options", v, Vector2(320, 50)).pressed.connect(func(): w.options.open())
	# ---- save list ----
	slots_pan = PanelContainer.new(); slots_pan.add_theme_stylebox_override("panel", UiKit.panel_style(14, 22)); row.add_child(slots_pan)
	var sv := VBoxContainer.new(); sv.add_theme_constant_override("separation", 10); slots_pan.add_child(sv)
	var sh := HBoxContainer.new(); sv.add_child(sh)
	slots_head = UiKit.title("LOAD GAME", sh, 26); slots_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ui.button("Back", sh, Vector2(120, 46)).pressed.connect(show_main)
	slots_note = Label.new(); slots_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; slots_note.custom_minimum_size.x = 520
	slots_note.add_theme_font_size_override("font_size", 16); slots_note.modulate = Color(1, 0.85, 0.6); sv.add_child(slots_note)
	slots_scroll = ScrollContainer.new(); slots_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; sv.add_child(slots_scroll)
	var list := VBoxContainer.new(); list.add_theme_constant_override("separation", 8); slots_scroll.add_child(list)
	for i in SaveSystem.SLOTS:
		var r := HBoxContainer.new(); r.add_theme_constant_override("separation", 8); list.add_child(r)
		var b := ui.button("", r, Vector2(420, 62)); b.add_theme_font_size_override("font_size", 17); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func(): start(i))
		var x := ui.button("Delete", r, Vector2(110, 62)); x.add_theme_font_size_override("font_size", 16)
		x.pressed.connect(func():
			if x.text == "Delete":  # ask once; the question goes away by itself after a few seconds
				x.text = "Delete?"; x.modulate = Color(1.4, 0.6, 0.5)
				get_tree().create_timer(3.0).timeout.connect(func(): if is_instance_valid(x) and x.text == "Delete?": x.text = "Delete"; x.modulate = Color.WHITE)
				return
			SaveSystem.erase(i); refresh_slots(); refresh_main())
		slot_rows.append([b, x])
	slots_pan.hide(); root.hide()


## The main panel, with the buttons that make sense for the saves there are.
func show_main() -> void:
	slots_pan.hide(); main_pan.show(); refresh_main()


func refresh_main() -> void:
	var last := SaveSystem.latest()
	cont_btn.visible = last >= 0
	if last >= 0:
		var d := SaveSystem.peek(last)
		cont_btn.text = "Continue\nSlot %d, %d min played" % [last + 1, int(float(d.get("time", 0)) / 60)]
	new_btn.text = "New Game" if last >= 0 else "Play"
	if last < 0: UiKit.primary(new_btn)
	else: UiKit.primary(new_btn, false)
	load_btn.visible = last >= 0


## The save list in place of the main panel. note explains why it opened (e.g. all slots full).
func show_slots(note: String) -> void:
	main_pan.hide(); slots_pan.show(); refresh_slots()
	slots_note.text = note; slots_note.visible = note != ""
	# the list scrolls if the screen is too short for all the slots (phones)
	var room := get_viewport().get_visible_rect().size.y - (190.0 if note != "" else 140.0)
	slots_scroll.custom_minimum_size = Vector2(540, minf(SaveSystem.SLOTS * 78.0, maxf(150.0, room)))


func refresh_slots() -> void:
	for i in slot_rows.size():
		slot_rows[i][0].text = SaveSystem.summary(i)
		slot_rows[i][1].text = "Delete"; slot_rows[i][1].modulate = Color.WHITE; slot_rows[i][1].visible = not SaveSystem.peek(i).is_empty()


func _new_game() -> void:
	var i := SaveSystem.first_empty()
	if i < 0: show_slots("All %d save slots are in use. Delete one to make room for a new world, or pick one to keep playing." % SaveSystem.SLOTS); return
	start(i)


func start(i: int) -> void:
	SaveSystem.slot = i; get_tree().reload_current_scene()


func _process(_d: float) -> void:
	# one screen at a time: the title panel steps aside while How to Play or Options is open
	if root.visible: main_pan.modulate.a = 0.0 if (w.options.is_open() or w.howto.is_open()) else 1.0


func _unhandled_input(e: InputEvent) -> void:
	if root.visible and slots_pan.visible and e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE and not w.options.is_open() and not w.howto.is_open():
		show_main(); get_viewport().set_input_as_handled()


## Called once the world is built: shows the title screen, or starts the chosen slot.
func boot() -> void:
	if SaveSystem.slot < 0:
		w.state = "start"; root.show(); show_main(); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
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
