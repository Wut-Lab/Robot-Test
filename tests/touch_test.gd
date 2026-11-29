extends SceneTree
# Phone controls test: runs the game in touch mode (--touch) and drives it with screen touches and
# drags, the way a phone does, then checks what each control did. Prints CHECK lines and "FAILS n".
#   xvfb-run -a godot --rendering-driver opengl3 -s tests/touch_test.gd -- --touch
# Uses save slot 5 (erased afterwards).
const Save = preload("res://scripts/systems/save_system.gd")
var w: World
var p: Player
var fails := 0


func ok(name: String, cond: bool, extra = "") -> void:
	print(("CHECK ok   " if cond else "CHECK FAIL ") + name + ("  " + str(extra) if str(extra) != "" else ""))
	if not cond: fails += 1


func _initialize() -> void:
	Save.erase(4); Save.slot = 4
	w = load("res://scenes/main.tscn").instantiate(); root.add_child(w); current_scene = w
	_run()


func wait(sec: float) -> void: await create_timer(sec).timeout


func center(c: Control) -> Vector2: return root.get_final_transform() * c.get_global_rect().get_center()  # canvas -> window (touch UI is scaled)


func touch(i: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new(); e.index = i; e.position = pos; e.pressed = down
	Input.parse_input_event(e)


func drag(i: int, from: Vector2, to: Vector2, steps := 8) -> void:
	for k in steps:
		var e := InputEventScreenDrag.new(); e.index = i
		var a := from.lerp(to, float(k) / steps); var b := from.lerp(to, float(k + 1) / steps)
		e.position = b; e.relative = b - a; e.velocity = (b - a) * 60
		Input.parse_input_event(e); await process_frame


func tap(pos: Vector2) -> void:
	touch(9, pos, true); await wait(0.1); touch(9, pos, false); await wait(0.15)


func hold(c: Control, i: int, secs: float) -> void:
	touch(i, center(c), true); await wait(secs); touch(i, center(c), false); await wait(0.1)


func _run() -> void:
	await wait(0.6)
	p = w.player
	var vs := w.get_viewport().get_visible_rect().size
	ok("touch mode on", w.touch)
	ok("starts playing without a click", w.state == "playing" and not w.hud.banner.visible, w.state)
	await wait(0.2)
	var btns := {"FIRE": p.fire_btn, "COLLECT": p.collect_btn, "BAG": p.craft_btn, "SCAN": p.scan_btn, "UP": p.up_btn, "DOWN": p.down_btn}
	var all_in := true
	for k in btns:
		var r: Rect2 = btns[k].get_global_rect()
		if not Rect2(Vector2.ZERO, vs).encloses(r): all_in = false; print("  off screen: ", k, " ", r)
	ok("all touch buttons built and on screen", all_in, vs)
	w.enemies.timer = 9999
	p.global_position = w.pad_pos + Vector3(0, 6, 12)
	await wait(0.3)

	# left thumb: the stick appears where you touch and moves the drone
	var start := p.global_position
	var s0 := root.get_final_transform() * Vector2(vs.x * 0.2, vs.y * 0.7)  # canvas -> window
	touch(0, s0, true); await process_frame
	ok("stick appears under the thumb", p.stick_base.visible and p.stick_id == 0)
	await drag(0, s0, s0 + Vector2(0, -60))
	await wait(1.2)
	var moved := Vector2(p.global_position.x - start.x, p.global_position.z - start.z).length()
	ok("stick moves the drone", moved > 2.0, "%.1f m" % moved)
	touch(0, s0 + Vector2(0, -60), false); await wait(0.1)
	ok("stick hides and stops on release", not p.stick_base.visible and p.stick_vec == Vector2.ZERO)

	# right thumb: drag to aim
	var yaw0 := p.look_yaw; var pitch0 := p.look_pitch
	var a0 := root.get_final_transform() * Vector2(vs.x * 0.6, vs.y * 0.4)  # canvas -> window
	touch(1, a0, true); await drag(1, a0, a0 + Vector2(-120, 40)); touch(1, a0 + Vector2(-120, 40), false); await wait(0.1)
	ok("right-side drag turns the camera", absf(p.look_yaw - yaw0) > 0.1 and absf(p.look_pitch - pitch0) > 0.02, "yaw %.2f pitch %.2f" % [p.look_yaw - yaw0, p.look_pitch - pitch0])

	# up / down
	var y0 := p.global_position.y
	await hold(p.up_btn, 2, 1.0)
	var y1 := p.global_position.y
	ok("▲ climbs", y1 - y0 > 2.0, "%.1f m" % (y1 - y0))
	await hold(p.down_btn, 2, 1.0)
	ok("▼ descends", y1 - p.global_position.y > 2.0, "%.1f m" % (y1 - p.global_position.y))

	# FIRE, and aiming while holding FIRE, and moving at the same time (multi-touch)
	var shots := 0
	var b0 := p.battery
	touch(3, center(p.fire_btn), true); touch(0, s0, true)
	await drag(0, s0, s0 + Vector2(40, 0))
	var yaw1 := p.look_yaw
	await drag(3, center(p.fire_btn), center(p.fire_btn) + Vector2(-160, 0))
	await wait(0.8)
	for n in w.get_children(): if n is Projectile: shots += 1
	ok("FIRE shoots while held", p.firing and shots > 0 and p.battery < b0, "%d shots in flight" % shots)
	ok("dragging FIRE also aims", absf(p.look_yaw - yaw1) > 0.05)
	ok("stick works at the same time (multi-touch)", p.stick_vec != Vector2.ZERO)
	touch(3, center(p.fire_btn), false); touch(0, s0, false); await wait(0.1)
	ok("FIRE stops on release", not p.firing)

	# COLLECT: hold aims the collector beam
	touch(4, center(p.collect_btn), true); await wait(0.3)
	ok("COLLECT turns the beam on", p.collecting and p.beam.visible)
	touch(4, center(p.collect_btn), false); await wait(0.1)
	ok("COLLECT off on release", not p.collecting and not p.beam.visible)

	# SCAN
	p.battery = 100; w.scanner.cooldown = 0
	await tap(center(p.scan_btn))
	ok("SCAN fires a pulse", w.scanner.cooldown > 0 and p.battery < 100)

	# BAG opens the menu; its buttons work by touch
	await tap(center(p.craft_btn))
	ok("BAG opens the menu", w.state == "menu" and w.menu.is_open())
	w.inventory.stored.ore = 10; w.inventory.stored.scrap = 10; w.inventory.stored.wood = 10
	var bat_slot: Control
	for b in w.menu.cgrid.get_children(): if b.get_meta("id") == "battery": bat_slot = b
	await tap(center(bat_slot)); await tap(center(w.menu.act_btn))
	ok("craft by touch in the menu", w.craft.kit.battery == 1, w.craft.kit.battery)
	var resume: Button
	for b in w.menu.root.find_children("*", "Button", true, false): if b.text == "Resume": resume = b
	await tap(center(resume))
	ok("Resume by touch", w.state == "playing" and not w.menu.is_open(), w.state)

	# quick bar: tap a slot, then COLLECT uses the item
	w.qbar.ids[0] = "battery"
	await tap(center(w.qbar.slots[0][0]))
	ok("tap a quick bar slot selects it", w.qbar.held() == "battery")
	await wait(0.1)
	ok("COLLECT relabels to USE", p.collect_lbl.text == "USE", p.collect_lbl.text)
	p.battery = 50
	await tap(center(p.collect_btn))
	ok("COLLECT uses the battery", w.craft.kit.battery == 0 and p.battery >= 69, "battery %.0f" % p.battery)

	# placing a piece: FIRE rotates, COLLECT places
	w.craft.kit.wall = 1; w.qbar.ids[1] = "wall"
	p.global_position = w.pad_pos + Vector3(8, 4, 8); p.look_pitch = -0.7
	await wait(0.3)
	await tap(center(w.qbar.slots[1][0]))
	await wait(0.3)
	ok("quick bar wall starts placing", w.craft.placing == "wall")
	ok("buttons relabel to PLACE / ROTATE", p.collect_lbl.text == "PLACE" and p.fire_lbl.text == "ROTATE", p.collect_lbl.text + "/" + p.fire_lbl.text)
	var r0 := w.craft.rot
	await tap(center(p.fire_btn))
	ok("ROTATE turns the piece", absf(w.craft.rot - r0) > 0.1)
	var built0 := get_nodes_in_group("built").size()
	await tap(center(p.collect_btn))
	ok("PLACE builds it", get_nodes_in_group("built").size() == built0 + 1, "valid=%s" % w.craft.valid)
	await wait(0.2)
	ok("labels return to COLLECT / FIRE", p.collect_lbl.text == "COLLECT" and p.fire_lbl.text == "FIRE", p.collect_lbl.text + "/" + p.fire_lbl.text)

	# losing focus (notification, call, app switch) lets go of everything
	touch(0, s0, true); touch(3, center(p.fire_btn), true); await process_frame
	p._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok("focus loss releases held controls", not p.firing and p.stick_id == -1 and p.stick_vec == Vector2.ZERO)

	# screenshot of the touch HUD for a look
	await wait(0.3)
	root.get_texture().get_image().save_png("user://touch_hud.png")
	print("screenshot ", ProjectSettings.globalize_path("user://touch_hud.png"))
	print("FAILS ", fails)
	Save.erase(4)
	quit(1 if fails else 0)
