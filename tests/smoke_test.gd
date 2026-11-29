extends SceneTree
# Headless smoke test: plays through every feature and prints CHECK lines, then "FAILS n".
# Run from the project folder (see docs/architecture.md):
#   godot --headless --import
#   xvfb-run -a godot --rendering-driver opengl3 -s tests/smoke_test.gd
# Uses save slot 5 (erased afterwards) and restores user://settings.json.
const Save = preload("res://scripts/systems/save_system.gd")
var w; var step := 0; var t0 := 0; var fails := 0; var notes := {}
var turret: Node3D
func ok(name: String, cond: bool, extra = ""):
	print(("CHECK ok   " if cond else "CHECK FAIL ") + name + ("  " + str(extra) if str(extra) != "" else ""))
	if not cond: fails += 1
func load_world(slot: int):
	if w: w.free()
	Save.slot = slot
	w = load("res://scenes/main.tscn").instantiate(); root.add_child(w); current_scene = w
func _init():
	var sf := "user://settings.json"
	if FileAccess.file_exists(sf): notes.settings = FileAccess.get_file_as_string(sf)
	Save.erase(4); load_world(-1)
func el() -> int: return Time.get_ticks_msec() - t0
func next(): step += 1; t0 = Time.get_ticks_msec()
func _process(_d):
	if w == null or not is_instance_valid(w):
		w = current_scene  # the Game Over button reloads the scene
		if w == null or not w.is_node_ready(): return false
	w.free_t = 0.0
	var p = w.get_node_or_null("Player")
	if t0 > 0 and el() > 60000: print("CHECK FAIL step %d stuck" % step); quit(); return false
	match step:
		0:  # title screen
			if el() < 300: return false
			ok("title shown", w.title.root.visible and w.state == "start")
			ok("title offers Continue only when there is a save", w.title.cont_btn.visible == (Save.latest() >= 0) and w.title.new_btn.visible)
			w.howto.open(); ok("How to Play opens as its own screen", w.howto.is_open())
			w.howto.close(); ok("How to Play closes", not w.howto.is_open())
			w.title.show_slots(""); ok("Load Game replaces the main panel", w.title.slots_pan.visible and not w.title.main_pan.visible)
			w.title.show_main(); ok("Back returns to the main panel", w.title.main_pan.visible and not w.title.slots_pan.visible)
			w.title.slots_pan.show(); w.title.refresh_slots()
			ok("slot list", w.title.slot_rows.size() == 5, w.title.slot_rows[4][0].text)
			load_world(4); next()
		1:  # new world banner, click to continue
			if el() < 400: return false
			ok("new world banner", w.hud.banner.visible and "New world" in w.hud.banner.text, w.hud.banner.text.replace("\n", " "))
			var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = true; w._unhandled_input(ev)
			ok("click starts play", w.state == "playing")
			w.enemies.timer = 9999; next()
		2:  # gather: one tree, one rock, one ore rock
			var got := {}
			for b in w.get_tree().get_nodes_in_group("res"):
				var k: String = b.get_meta("give").keys()[0]
				if b.has_meta("scan_as"): continue  # scrap piles are tested later
				if got.has(k): continue
				got[k] = true; p.global_position = b.global_position + Vector3(0, 3, 3)
				for i in 200: w.collect(b, 0.2, b.global_position)
			ok("gathered wood/stone/ore", w.inventory.carried.wood > 0 and w.inventory.carried.stone > 0, w.inventory.carried)
			ok("taken recorded", w.taken.size() >= 2, w.taken.size())
			next()
		3:  # craft every recipe
			for k in w.inventory.stored: w.inventory.stored[k] = 50
			for id in w.craft.RECIPES: w.craft.craft(id)
			var all := true
			for id in w.craft.RECIPES: all = all and w.craft.kit[id] == 1
			ok("crafted every recipe", all, w.craft.kit)
			# place each piece by aiming at the ground ahead
			p.global_position = w.pad_pos + Vector3(0, 3, 16); p.look_yaw = 0.0; p.look_pitch = -0.6
			next()
		4:
			if el() < 300: return false
			var kinds := ["wall", "pillar", "floor", "roof", "turret", "port"]
			var i: int = notes.get("pi", 0)
			if i >= kinds.size():
				var n: int = w.get_tree().get_nodes_in_group("built").size()
				ok("placed every piece (old port replaced)", n == kinds.size(), n)
				var drops := 0
				for m in w.get_tree().get_nodes_in_group("pickup"): if m.has_meta("life"): drops += 1
				ok("old port drops half its parts, on a timer", drops == 5, drops)
				ok("home moved to the new port", Vector2(w.pad_pos.x, w.pad_pos.z).length() > 3.0, w.pad_pos)
				var ports := 0
				for b in w.get_tree().get_nodes_in_group("built"): if b.get_meta("kind") == "port" and not b.is_queued_for_deletion(): ports += 1
				ok("only one charging port", ports == 1, ports)
				next(); return false
			if w.craft.placing == "": w.craft.start_place(kinds[i]); p.look_yaw += 0.5; notes.pi_t = Time.get_ticks_msec(); return false
			if Time.get_ticks_msec() - notes.pi_t < 250: return false
			w.craft.rotate_piece(); w.craft.place()
			if w.craft.placing != "":
				var cam: Camera3D = w.get_viewport().get_camera_3d(); var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * 30); q.exclude = [p.get_rid()]
				var hit: Dictionary = w.get_world_3d().direct_space_state.intersect_ray(q)
				print("  could not place ", kinds[i], " valid=", w.craft.valid, " ghost=", w.craft.ghost.global_position, " hit=", hit.get("collider"), " groups=", hit.get("collider").get_groups() if hit else [])
				w.craft.cancel()
			notes.pi = i + 1
		5:  # quick bar + consumables
			w.qbar.ids = ["battery", "repair", "", "", "", ""]
			w.qbar.select(0); p.battery = 50; ok("qbar battery use", w.qbar.use() and p.battery == 70, p.battery)
			w.qbar.select(1); p.hull = 50; ok("qbar repair use", w.qbar.use() and p.hull == 70, p.hull)
			p.battery = 100; w.scanner.cooldown = 0; w.scanner.scan(); ok("scan costs battery", p.battery == 96)
			# scrap piles
			ok("scrap piles at the start", w.piles.count() >= 3, w.piles.count())
			var pile: Node3D = null
			for b in w.get_tree().get_nodes_in_group("res"): if b.get_meta("scan_as", "") == "pile": pile = b; break
			for m in w.get_tree().get_nodes_in_group("pickup") + w.get_tree().get_nodes_in_group("enemy"):  # earlier loot, and enemies the turrets could kill
				m.remove_from_group("pickup"); m.remove_from_group("enemy"); m.queue_free()
			w.enemies.timer = 9999.0
			for k in w.inventory.carried: w.inventory.carried[k] = 0
			var give: Dictionary = pile.get_meta("give").duplicate(); var before: int = w.piles.count()
			for i in 300: w.collect(pile, 0.2, pile.global_position)
			ok("mining a pile gives its scrap, stone, wood and copper", w.inventory.carried.scrap == give.scrap and w.inventory.carried.copper == give.copper and w.inventory.carried.wood == give.wood, w.inventory.carried)
			ok("a mined pile is gone", w.piles.count() == before - 1)
			notes.piles_before = before; w.piles.timer = 0.01  # the next pile is due now
			next()
		6:  # fight: one of each enemy near the turret
			for b in w.get_tree().get_nodes_in_group("built"): if b.get_meta("kind") == "turret": turret = b
			ok("turret built", turret != null)
			ok("a new pile appears over time", w.piles.count() == notes.piles_before, w.piles.count())
			var c: Vector3 = turret.global_position if turret else p.global_position
			for k in ["scav", "crab", "beetle"]:
				var a := randf() * TAU; var at := c + Vector3(cos(a), 0, sin(a)) * 14
				at.y = w.terrain.height(at.x, at.z) + (6.0 if k == "scav" else 0.0); w.enemies.spawn(at, k)
			p.global_position = c + Vector3(0, 30, 0); p.hull = 100
			notes.bul = 0; next()
		7:
			p.hull = 100
			for n in w.get_children():
				if n is Projectile and not n.has_meta("seen"): n.set_meta("seen", 1); notes.bul += 1
			var left: int = w.get_tree().get_nodes_in_group("enemy").size()
			if left > 0 and el() < 25000: return false
			ok("fights happen (shots fired)", notes.bul > 5, "enemies left %d after %ds, bullets %d" % [left, el() / 1000, notes.bul])
			for e in w.get_tree().get_nodes_in_group("enemy"): e.hurt(99)
			next()
		8:
			if el() < 800: return false
			var n: int = w.get_tree().get_nodes_in_group("pickup").size()
			ok("loot dropped", n >= 3, n)
			for m in w.get_tree().get_nodes_in_group("pickup"): m.global_position = p.global_position
			next()
		9:
			if el() < 500: return false
			ok("loot collected", w.get_tree().get_nodes_in_group("pickup").size() == 0)
			# pause menu, options, graphics presets
			w.menu.open(); ok("pause menu", w.state == "menu" and w.menu.is_open())
			w.options.open()
			for g in 4: w.options.gfx_btns[g].pressed.emit(); ok("gfx preset %d applied" % g, w.gfx_cur == w.options.gfx_opts())
			w.options.gfx_btns[1].pressed.emit(); w.options.gfx_sl[1].value = 40
			ok("moving a slider switches to Custom", w.options.settings.gfx == 3 and w.options.settings.custom.grass == 40 and w.options.settings.custom.shadow == OptionsMenu.PRESETS[1].shadow)
			w.options.close(); ok("options saved automatically", w.options.saved.gfx == 3 and w.options.saved.custom.grass == 40 and "\"grass\":40" in FileAccess.get_file_as_string(OptionsMenu.SETTINGS))
			w.menu.close(); ok("menu closes", w.state == "playing")
			next()
		10:  # save / load round trip
			notes.inv = w.inventory.carried.duplicate(); notes.bank = w.inventory.stored.duplicate(); notes.kit = w.craft.kit.duplicate()
			notes.built = w.get_tree().get_nodes_in_group("built").size(); notes.taken = w.taken.size()
			notes.piles = w.piles.count(); notes.pad = w.pad_pos
			w.enemies.spawn(p.global_position + Vector3(10, 0, 0), "crab")
			w.loot.drop(p.global_position + Vector3(30, 0, 0), "ore", 1, false); notes.loot = w.loot.snapshot().size()
			w.save.write(); load_world(4); next()
		11:
			if el() < 400: return false
			ok("load: inv/bank/kit", w.inventory.carried == notes.inv and w.inventory.stored == notes.bank and w.craft.kit == notes.kit)
			ok("load: built", w.get_tree().get_nodes_in_group("built").size() == notes.built)
			ok("load: taken", w.taken.size() == notes.taken)
			ok("load: scrap piles", w.piles.count() == notes.piles, notes.piles)
			ok("load: home port", w.pad_pos.is_equal_approx(notes.pad), w.pad_pos)
			ok("load: loot on the ground", w.loot.snapshot().size() == notes.loot, notes.loot)
			var kinds := []; for e in w.get_tree().get_nodes_in_group("enemy"): kinds.append(e.kind)
			ok("load: enemy kinds", "crab" in kinds, kinds)
			w.title.play(); w.enemies.timer = 9999
			for e in w.get_tree().get_nodes_in_group("enemy"): e.queue_free()
			step = 20; t0 = Time.get_ticks_msec()
		20:  # the Scrap Dragon's flyby
			if el() < 200: return false
			p.hull = 100.0; notes.seen = {}; notes.push = 0.0
			var dr: ScrapDragon = w.enemies.spawn_dragon(); dr.s = -45.0; notes.dr = dr
			ok("dragon spawns on a flyby", dr.mode == "pass" and dr.hp == ScrapDragon.MAX_HP)
			next()
		21:
			var dr = notes.dr
			if is_instance_valid(dr):
				for k in ["roared", "blasted", "gusted"]: if dr.get(k): notes.seen[k] = true
				if w.hud.alert_on: notes.seen.alert = true
				notes.push = maxf(notes.push, p.push.length())
				return false
			ok("flyby: roar + warning, scrap blast, wing beat", notes.seen.size() == 4, notes.seen.keys())
			ok("wing beat shoves the drone", notes.push > 5.0, notes.push)
			ok("left alone, it flies off", w.enemies.get_tree().get_nodes_in_group("enemy").filter(func(e): return e.kind == "dragon").is_empty())
			var d2: ScrapDragon = w.enemies.spawn_dragon(); d2.s = -30.0; d2.global_position = d2._pass_point(); notes.dr = d2
			d2.hurt(1.0)
			ok("shooting it starts a fight", d2.mode == "fight" and d2.hp == ScrapDragon.MAX_HP - 1.0)
			next()
		22:
			if el() < 2500: return false
			var dr = notes.dr
			ok("boss bar while it fights", w.hud.boss_bar.visible and is_instance_valid(dr) and dr.mode == "fight", dr.mode if is_instance_valid(dr) else "gone")
			w.save.write(true)
			var sv: Dictionary = Save.peek(4)
			ok("a flyby isn't saved, its timer is", sv.has("dragon_t") and sv.enemies.filter(func(e): return e[4] == "dragon").is_empty())
			for m in w.get_tree().get_nodes_in_group("pickup"): m.queue_free()
			p.global_position += Vector3.UP * 30.0  # out of magnet range while the loot lands
			dr.hurt(999.0)
			next()
		23:
			if el() < 1500: return false
			var ids := {}
			for m in w.get_tree().get_nodes_in_group("pickup"): ids[m.get_meta("id")] = ids.get(m.get_meta("id"), 0) + 1
			ok("dragon loot: 6-10 scrap, 3-5 copper, 3-5 ore, battery, repair kit, Dragon Core",
				ids.get("scrap", 0) >= 6 and ids.get("copper", 0) >= 3 and ids.get("ore", 0) >= 3 and ids.get("battery", 0) == 1 and ids.get("repair", 0) == 1 and ids.get("core", 0) == 1, ids)
			ok("boss bar gone", not w.hud.boss_bar.visible)
			p.global_position -= Vector3.UP * 30.0
			step = 12; t0 = Time.get_ticks_msec()
		12:  # game over and respawn at the port
			for k in w.inventory.carried: w.inventory.carried[k] = 0
			w.inventory.carried.wood = 7; w.inventory.carried.ore = 1
			notes.stored = w.inventory.stored.duplicate(); notes.kit = w.craft.kit.duplicate()
			p.global_position = w.pad_pos + Vector3(40, 10, 0)
			p.damage(999); ok("game over", w.state == "over")
			next()
		13:
			if el() < 3300: return false
			ok("respawn button shown", w.gameover.btn.visible)
			w.gameover.btn.pressed.emit(); next()
		14:
			if el() < 2200: return false
			var inv = w.inventory
			ok("respawned at the port, full hull and battery", p.visible and p.global_position.distance_to(w.pad_pos) < 3.0 and p.hull == p.max_hull and p.battery == p.max_battery, p.global_position - w.pad_pos)
			var got := {}  # the pad banks what's left straight away
			for k in inv.carried: got[k] = inv.carried[k] + inv.stored[k] - notes.stored[k]
			ok("lost half of each carried material, kept the stores", got.wood == 4 and got.ore == 1 and got.values().reduce(func(a, b): return a + b) == 5, got)
			ok("kept crafted items", w.craft.kit == notes.kit)
			ok("respawn banner", w.state == "start" and w.hud.banner.visible and "Dropped: 3 Wood" in w.hud.banner.text, w.hud.banner.text.replace("\n", " "))
			var hp: float = p.hull; p.damage(10); ok("respawn shield", p.hull == hp)
			var crates = w.get_tree().get_nodes_in_group("pickup").filter(func(m): return m.has_meta("contents"))
			ok("lost-cargo crate where it crashed", crates.size() == 1 and crates[0].get_meta("contents") == {"wood": 3} and Vector2(crates[0].position.x - w.pad_pos.x, crates[0].position.z - w.pad_pos.z).length() > 30, crates.map(func(m): return m.get_meta("contents")))
			var snap = w.loot.snapshot().filter(func(l): return l.size() > 5)
			ok("crate is saved", snap.size() == 1 and snap[0][5] == {"wood": 3})
			w.state = "playing"; w.hud.banner.hide(); inv.deposit()
			p.global_position = crates[0].global_position + Vector3.UP * 0.8; next()
		15:
			if el() < 500: return false
			var dn = w.daynight; dn.t = 0.5; dn.update(0.0); ok("noon is day", not dn.night and dn.dark == 0.0 and not p.headlight.visible)
			w.music.update(0.0, true); ok("birdsong by day", w.music.ambience.playing and w.music.ambience.volume_db > -20.0, w.music.ambience.volume_db)
			var missing := []
			for k in ["clank", "skitter", "roll", "thruster", "flutter", "dawn", "dusk", "pick_wood", "pick_stone", "pick_ore", "pick_scrap", "pick_copper", "pick_core", "pick_item"]:
				if not ResourceLoader.exists("res://assets/audio/%s.wav" % k): missing.append(k)
			ok("new sounds all present", missing.is_empty(), missing)
			dn.t = 0.0; dn.update(0.0); ok("midnight: night, lamps on", dn.night and dn.dark == 1.0 and p.headlight.visible and w.base.lamp.visible, dn.clock())
			w.music.update(0.0, true); var pl = w.music.players
			ok("night music takes over", pl.size() == 4 and pl[2].playing and pl[2].volume_db > -10.0 and pl[0].volume_db < -40.0, pl.map(func(a): return snappedf(a.volume_db, 0.1)))
			w.save.write(); ok("day time saved", is_equal_approx(float(Save.peek(4).get("day_t", -1.0)), 0.0))
			ok("crate picked up", w.inventory.carried.wood == 3 and w.get_tree().get_nodes_in_group("pickup").filter(func(m): return m.has_meta("contents") and not m.is_queued_for_deletion()).is_empty(), w.inventory.carried)
			# Spark Moths: a night swarm that clings on and drains the battery, then burns out at dawn
			p.global_position = w.pad_pos + Vector3(30, 6, 0); p.battery = 80.0
			notes.moths = w.enemies.spawn_moths()
			ok("moths flutter audibly", notes.moths.size() > 0 and notes.moths[0].find_children("*", "AudioStreamPlayer3D", false, false).size() == 1)
			ok("moth swarm of 2-3 at night", notes.moths.size() >= 2 and notes.moths.size() <= 3 and notes.moths.all(func(m): return m.kind == "moth"), notes.moths.size())
			for m in notes.moths: m.global_position = p.global_position + Vector3(randf_range(-2, 2), 1, -4)
			next()
		16:
			if el() < 1500: return false
			var ms = notes.moths.filter(func(m): return is_instance_valid(m))
			ok("moths cling and drain battery, not hull", ms.any(func(m): return m.mode == "cling") and p.battery < 79.0 and p.hull == p.max_hull, [p.battery, ms.map(func(m): return m.mode)])
			p.global_position += Vector3(0, 40, 0)  # out of magnet range, so the drop stays on the ground
			var n0 = w.get_tree().get_nodes_in_group("pickup").size(); ms[0].hurt(1.0)
			var drops = w.get_tree().get_nodes_in_group("pickup").slice(n0).map(func(m): return m.get_meta("id"))
			ok("one shot kills a moth: 1 scrap, maybe copper", not is_instance_valid(ms[0]) or ms[0].dead and drops.count("scrap") == 1 and drops.size() <= 2, drops)
			w.daynight.t = 0.5; w.daynight.update(0.0); next()
		17:
			if el() < 300: return false
			ok("moths burn out at dawn", w.get_tree().get_nodes_in_group("enemy").filter(func(e): return e.kind == "moth" and not e.is_queued_for_deletion()).is_empty())
			print("FAILS ", fails)
			Save.erase(4)
			if notes.has("settings"): var f := FileAccess.open("user://settings.json", FileAccess.WRITE); f.store_string(notes.settings); f.close()
			quit(1 if fails else 0)
	return false
