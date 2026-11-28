extends Node3D
const TargetScene := preload("res://target.glb")
var n := FastNoiseLite.new()
var ridge := FastNoiseLite.new()  # mountain ridges
var mask := FastNoiseLite.new()   # where mountains rise
const CAP := 58.0  # highest the drone may fly
const HIGH := [26.0, 38.0]  # the high-altitude theme fades in between these heights
var mus := []  # [main theme, high-altitude theme]
var high := 0.0
var rng := RandomNumberGenerator.new()
var state := "start"
var touch := DisplayServer.is_touchscreen_available()
var free_t := 0.0
var inv := {"wood": 0, "stone": 0, "ore": 0, "scrap": 0}   # carried by the drone
var bank := {"wood": 0, "stone": 0, "ore": 0, "scrap": 0}  # stored at the pad
const RES_COL := {"wood": Color(0.85, 0.6, 0.3), "stone": Color(0.8, 0.8, 0.82), "ore": Color(1, 0.6, 0.15), "scrap": Color(0.6, 0.85, 1)}
var pad_pos := Vector3.ZERO
var hud: Label
var toast_t := 0.0
var inv_lbl: Label
var bat_bar: ProgressBar
var hull_bar: ProgressBar
var banner: Label
var craft: Node
var menu: Node
var qbar: Node
const Save = preload("res://save.gd")
var save: Node
var gameover: Node
var seeds := []
var taken := []  # ids of trees and rocks already collected
var play_time := 0.0
var scan_t := 0.0
var clouds: MultiMeshInstance3D
var dust: CPUParticles3D
var scatter := []  # grass and flower MultiMeshes
const SLOTS := 16
var crosshair: Label
var flash: ColorRect
var enemy_t := 30.0  # first scavenger shows up after 30 s
const ENEMIES := {  # kind: [script, model, model scale, spawn weight]
	"scav": ["res://enemy.gd", preload("res://enemy.glb"), 1.3, 2],
	"crab": ["res://crab.gd", preload("res://crab.glb"), 1.3, 1],
	"beetle": ["res://beetle.gd", preload("res://beetle.glb"), 1.3, 1]}
const BoulderScene := preload("res://boulder.glb")
const Enemy := preload("res://enemy.gd")
func height(x: float, z: float) -> float:
	# gentle hills, flat near the start, with random mountain ranges further out
	var d := Vector2(x, z).length()
	var hills: float = n.get_noise_2d(x, z) * 6.0 * clamp(d / 25.0, 0, 1)
	var r: float = 1.0 - abs(ridge.get_noise_2d(x, z))
	var m := clampf(mask.get_noise_2d(x, z) * 1.8 + 0.2, 0, 1)
	return hills + r * r * 46.0 * m * smoothstep(38.0, 80.0, d)
func _enter_tree(): preload("res://menu.gd").buses()  # Music and Effects buses exist before any child starts a sound
func _ready():
	rng.randomize()
	save = Save.new(); save.name = "Save"; add_child(save)
	var data := Save.peek(Save.slot)
	seeds = data.get("seeds", [rng.randi(), rng.randi(), rng.randi(), rng.randi()])
	n.seed = int(seeds[0]); ridge.seed = int(seeds[1]); mask.seed = int(seeds[2])
	n.frequency = 0.02; ridge.frequency = 0.011; mask.frequency = 0.012
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var S := 160; var R := 1.5
	var h = func(x, z): return height(x, z)
	for x in range(-S/2, S/2):
		for z in range(-S/2, S/2):
			for p in [[0,0],[1,0],[0,1],[1,0],[1,1],[0,1]]:
				var px = (x + p[0]) * R; var pz = (z + p[1]) * R
				var y = h.call(px, pz)
				var col := Color(0.24, 0.46, 0.2).lerp(Color(0.6, 0.55, 0.45), clamp(y / 6.0, 0, 1))
				var dn: float = n.get_noise_2d(px * 3.1 + 500, pz * 3.1)  # patches of lush grass and dry dirt
				col = col.lerp(Color(0.22, 0.48, 0.2), smoothstep(0.15, 0.45, dn) * 0.6).lerp(Color(0.55, 0.45, 0.3), smoothstep(-0.25, -0.5, dn) * 0.55)
				col = col.lightened(n.get_noise_2d(px * 9 - 300, pz * 9) * 0.06)
				col = col.lerp(Color(0.36, 0.34, 0.33), smoothstep(8.0, 16.0, y))  # rock
				col = col.lerp(Color(0.95, 0.96, 1.0), smoothstep(30.0, 34.0, y + n.get_noise_2d(px * 4, pz * 4) * 3))  # snow
				st.set_color(col)
				st.add_vertex(Vector3(px, y, pz))
	st.generate_normals()
	var mi := MeshInstance3D.new(); mi.mesh = st.commit()
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; mi.material_override = m
	add_child(mi); mi.create_trimesh_collision()
	Trees.plant(self, h, 150, 70, int(seeds[3]))
	scatter = Detail.scatter(self, h, int(seeds[3]) + 1)
	clouds = Detail.clouds(self, int(seeds[3]) + 2)
	_pad()
	var cl := CanvasLayer.new(); add_child(cl)
	hud = Label.new(); hud.add_theme_font_size_override("font_size", 24)
	hud.add_theme_color_override("font_outline_color", Color.BLACK); hud.add_theme_constant_override("outline_size", 6)
	hud.set_anchors_preset(Control.PRESET_CENTER_TOP); hud.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; hud.position.y = 76; cl.add_child(hud)
	inv_lbl = hud.duplicate(); inv_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT); inv_lbl.add_theme_font_size_override("font_size", 20)
	inv_lbl.grow_horizontal = Control.GROW_DIRECTION_BEGIN; inv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	inv_lbl.offset_right = -20; inv_lbl.offset_top = 12; cl.add_child(inv_lbl)
	bat_bar = _bar(cl, 14, Color(0.3, 0.85, 1.0)); hull_bar = _bar(cl, 48, Color(0.95, 0.45, 0.3))
	banner = hud.duplicate(); banner.set_anchors_preset(Control.PRESET_CENTER); banner.position = Vector2.ZERO
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner.grow_vertical = Control.GROW_DIRECTION_BOTH; banner.add_theme_font_size_override("font_size", 24)
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0, 0, 0, 0.55); bg.set_corner_radius_all(12); bg.set_content_margin_all(24)
	banner.add_theme_stylebox_override("normal", bg); cl.add_child(banner); banner.hide()
	craft = load("res://craft.gd").new(); craft.name = "Craft"; add_child(craft); 
	menu = load("res://menu.gd").new(); menu.name = "Menu"; add_child(menu); menu.ui(cl)
	qbar = load("res://qbar.gd").new(); qbar.name = "QBar"; add_child(qbar); qbar.ui(cl)
	flash = ColorRect.new(); flash.color = Color(1, 0.1, 0.05, 0); flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(flash)
	var ch := Label.new(); ch.text = "+"; ch.set_anchors_preset(Control.PRESET_CENTER); ch.add_theme_font_size_override("font_size", 32)
	ch.grow_horizontal = Control.GROW_DIRECTION_BOTH; ch.grow_vertical = Control.GROW_DIRECTION_BOTH
	ch.add_theme_color_override("font_outline_color", Color.BLACK); ch.add_theme_constant_override("outline_size", 4); cl.add_child(ch); crosshair = ch
	if data.has("balloons"):
		for b in data.balloons: spawn_target(Vector3(b[0], b[1], b[2]))
	else:
		for i in 5: spawn_target()
	var him := _robot("Walker", "res://walker.glb", "Right arm", -1.0, Vector3(5, 0, 5))
	var her := _robot("Walker2", "res://fembot.glb", "Left arm", 1.0, Vector3(4, 0, 5))
	her.leader = him; him.follower = her
	# peaceful 3-minute loop; keeps playing on the title screen and in the menus
	# a windy one takes over high up (see _music)
	for k in ["music", "wind"]:
		var mp := AudioStreamPlayer.new(); var ms: AudioStreamOggVorbis = load("res://sfx/%s.ogg" % k); ms.loop = true
		mp.stream = ms; mp.bus = "Music"; add_child(mp); mp.play(); mus.append(mp)
	_music(0.0, true)
	dust = Detail.dust(self)
	set_graphics(menu.gfx_opts())
	gameover = load("res://gameover.gd").new(); add_child(gameover)
	save.apply(data); menu.boot()
func _bar(cl: CanvasLayer, y: float, col: Color) -> ProgressBar:
	var b := ProgressBar.new(); b.show_percentage = false; b.position = Vector2(20, y); b.size = Vector2(230, 28)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0, 0, 0, 0.5); bg.set_corner_radius_all(6)
	var fg := StyleBoxFlat.new(); fg.bg_color = col; fg.set_corner_radius_all(6)
	b.add_theme_stylebox_override("background", bg); b.add_theme_stylebox_override("fill", fg)
	var l := Label.new(); l.name = "L"; l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color.BLACK); l.add_theme_constant_override("outline_size", 5)
	b.add_child(l); cl.add_child(b); return b
func _pad():
	# charging pad at the start: recharges the battery and stores what you carry
	pad_pos = Vector3(0, height(0, 0), 0)
	var body := StaticBody3D.new(); body.position = pad_pos; add_child(body)
	var cs := CollisionShape3D.new(); var sh := CylinderShape3D.new(); sh.radius = 1.8; sh.height = 0.3; cs.shape = sh; body.add_child(cs)
	var disc := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 1.8; cm.bottom_radius = 2.0; cm.height = 0.3
	var dm := StandardMaterial3D.new(); dm.albedo_color = Color(0.22, 0.24, 0.28); dm.metallic = 0.5; cm.material = dm
	disc.mesh = cm; body.add_child(disc)
	var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 1.25; tm.outer_radius = 1.45
	var rm := StandardMaterial3D.new(); rm.albedo_color = Color(0.3, 0.9, 1); rm.emission_enabled = true; rm.emission = Color(0.2, 0.8, 1); rm.emission_energy_multiplier = 2.0
	tm.material = rm; ring.mesh = tm; ring.position.y = 0.16; ring.scale.y = 0.3; body.add_child(ring)
func toast(t: String, secs := 2.5): hud.text = t; toast_t = secs
func deny(t: String, secs := 1.5): toast(t, secs); sfx("deny", null, -10)  # a toast for "can't do that", with a buzz
func count(id: String) -> int: return inv[id] if inv.has(id) else craft.kit[id]
func stack(id: String) -> int: return 25 if inv.has(id) else (5 if id in ["battery", "repair", "turret"] else 10)
const USABLE := ["battery", "repair"]  # kit items you use up rather than place
func use(id: String):
	if id == "battery": use_battery()
	elif id == "repair": use_repair()
func slots() -> Array:  # [[id, n], ...] in inventory order, split into stacks
	var out := []
	for id in inv.keys() + craft.kit.keys():
		var c := count(id)
		while c > 0: out.append([id, mini(c, stack(id))]); c -= stack(id)
	return out
func room(id: String) -> int:  # how many more of id fit in the inventory
	var s := stack(id)
	return maxi(0, (s - count(id) % s) % s + (SLOTS - slots().size()) * s)
func use_battery():
	var p = $Player
	if craft.kit.battery <= 0: deny("No battery packs. Craft one: 2 scrap + 1 ore", 2.0); return
	if p.battery >= p.max_battery - 1: deny("Battery already full", 1.5); return
	craft.kit.battery -= 1; p.battery = minf(p.max_battery, p.battery + 20.0)
	sfx("charge", null, -8); float_text(p.global_position + Vector3.UP, "+20 battery", Color(0.3, 0.85, 1)); menu.refresh()
func use_repair():
	var p = $Player
	if craft.kit.repair <= 0: deny("No repair kits. Craft one: 1 scrap, 1 ore + 1 wood", 2.0); return
	if p.hull >= p.max_hull - 0.5: deny("Hull already fully repaired", 1.5); return
	craft.kit.repair -= 1; p.hull = minf(p.max_hull, p.hull + 20.0)
	sfx("repair", null, -6); float_text(p.global_position + Vector3.UP, "+20 hull", Color(0.4, 1, 0.5)); menu.refresh()
	sparkle(p.global_position)
# A short burst of green sparks around the drone.
func sparkle(pos: Vector3):
	var s := CPUParticles3D.new(); s.one_shot = true; s.amount = 40; s.lifetime = 0.9; s.explosiveness = 0.85
	var q := QuadMesh.new(); q.size = Vector2(0.12, 0.12)
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.vertex_color_use_as_albedo = true; q.material = m; s.mesh = q
	s.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; s.emission_sphere_radius = 0.9
	s.direction = Vector3.UP; s.spread = 60; s.initial_velocity_min = 1.0; s.initial_velocity_max = 2.5; s.gravity = Vector3(0, 1.5, 0)
	s.scale_amount_min = 0.6; s.scale_amount_max = 1.4
	var g := Gradient.new(); g.set_color(0, Color(0.6, 1, 0.6, 1)); g.set_color(1, Color(0.2, 1, 0.4, 0)); s.color_ramp = g
	add_child(s); s.global_position = pos; s.emitting = true
	get_tree().create_timer(1.5).timeout.connect(s.queue_free)
func add_res(give: Dictionary, pos: Vector3):
	var parts := []; var full := false
	for k in give:
		var n: int = mini(give[k], room(k))
		if n < give[k]: full = true
		if n <= 0: continue
		inv[k] += n; parts.append("+%d %s" % [n, k])
	if full: deny("Inventory full! Store resources at the pad", 2.5)
	float_text(pos, "  ".join(parts), RES_COL[give.keys()[0]])
func deposit():
	var any := false
	for k in inv:
		if inv[k] > 0: bank[k] += inv[k]; inv[k] = 0; any = true
	if any: sfx("store", null, -8); toast("Resources stored at base")
func drone_lost():  # Game Over; the button there reloads the last save
	if state == "over": return
	boom($Player.global_position, 1.5); sfx("boom"); gameover.start()
func collect(b: Node3D, k: float, at: Vector3):
	# the beam breaks a tree or rock down; it shrinks and shakes, bits fly to the drone
	if b.get_meta("prog") >= 1.0: return
	if b.get_meta("give").keys().all(func(r): return room(r) <= 0): deny("Inventory full! Store resources at the pad", 1.0); return
	var p: float = b.get_meta("prog") + k / b.get_meta("tough")
	b.set_meta("prog", p)
	var mm: MultiMesh = b.get_meta("mm"); var xf: Transform3D = b.get_meta("xf"); var idx: int = b.get_meta("idx")
	var give: Dictionary = b.get_meta("give")
	var col: Color = RES_COL[give.keys()[0]]
	if p >= 1.0:
		mm.set_instance_transform(idx, Transform3D(Basis().scaled(Vector3.ONE * 0.001), xf.origin))
		for i in 6: _bit(at + Vector3(rng.randf_range(-1, 1), rng.randf_range(0, 1.5), rng.randf_range(-1, 1)), col)
		add_res(give, at + Vector3.UP); sfx("chop" if give.has("wood") else "mine", at, -2); taken.append(b.get_meta("rid")); b.remove_from_group("res"); b.queue_free(); return
	var sh := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * 0.06
	mm.set_instance_transform(idx, Transform3D(xf.basis * (1.0 - 0.45 * p), xf.origin + sh))
	if rng.randf() < k * 5.0: _bit(at, col)
func _bit(from: Vector3, col: Color):
	var m := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3.ONE * 0.18
	var mat := StandardMaterial3D.new(); mat.albedo_color = col; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = mat; m.mesh = bm; add_child(m); m.global_position = from
	m.rotation = Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU
	var p: Node3D = $Player
	var tw := m.create_tween()
	tw.tween_method(func(t: float): m.global_position = from.lerp(p.global_position + Vector3.UP * 0.5, t * t); m.scale = Vector3.ONE * (1.0 - t * 0.7), 0.0, 1.0, 0.45)
	tw.tween_callback(m.queue_free)
func _robot(nm: String, path: String, arm: String, sgn: float, at: Vector3) -> CharacterBody3D:
	var w := CharacterBody3D.new(); w.name = nm; w.collision_layer = 2; w.set_script(load("res://walker.gd"))
	w.arm_name = arm; w.arm_sign = sgn
	var wc := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.68; cap.height = 4.05
	wc.shape = cap; wc.position.y = 2.03; w.add_child(wc)
	var wm: Node3D = load(path).instantiate(); wm.name = "Model"; wm.scale = Vector3.ONE * 2.25; w.add_child(wm)
	w.position = Vector3(at.x, height(at.x, at.z) + 1, at.z); add_child(w)
	return w
# crossfade the two themes by the drone's height; both keep running so each picks up where it was
func _music(d: float, snap := false):
	var target := smoothstep(HIGH[0], HIGH[1], $Player.global_position.y)
	high = target if snap else move_toward(high, target, d / 4.0)  # about 4 s for a full fade
	mus[0].volume_db = linear_to_db(maxf(0.001, cos(high * PI / 2))) - 9.0
	mus[1].volume_db = linear_to_db(maxf(0.001, sin(high * PI / 2))) - 6.0
func sfx(name: String, pos = null, db := 0.0):
	var p: Node
	if pos == null: p = AudioStreamPlayer.new()
	else: p = AudioStreamPlayer3D.new(); p.unit_size = 6
	p.stream = load("res://sfx/%s.wav" % name); p.volume_db = db; p.bus = "Effects"
	add_child(p)
	if pos != null: p.global_position = pos
	p.play(); p.finished.connect(p.queue_free)
func spawn_target(at = null):
	var a := rng.randf() * TAU; var r := rng.randf_range(8, 30)
	var x := cos(a) * r; var z := sin(a) * r
	var t := StaticBody3D.new(); t.add_to_group("target"); t.collision_layer = 2
	t.position = at if at != null else Vector3(x, height(x, z) + rng.randf_range(1.5, 5), z)
	var cs := CollisionShape3D.new(); var sh := SphereShape3D.new(); sh.radius = 0.85; cs.shape = sh; t.add_child(cs)
	var m: Node3D = TargetScene.instantiate(); m.scale = Vector3.ONE * 1.4; m.position.y = -1.4; t.add_child(m)
	var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
	ap.get_animation("Bob").loop_mode = Animation.LOOP_LINEAR; ap.play("Bob"); ap.seek(rng.randf() * 3.0)
	t.rotation.y = rng.randf() * TAU
	t.set_meta("base_y", t.position.y); t.set_meta("phase", rng.randf() * TAU)
	add_child(t)
# Scan pulse: a ring sweeps out from the drone and tags nearby resources and scavengers for a few seconds.
func scan():
	var p = $Player
	if scan_t > 0: deny("Scanner recharging (%ds)" % ceili(scan_t), 1.0); return
	if p.battery < 4: deny("Not enough battery to scan", 1.5); return
	p.battery -= 4; scan_t = 8.0; sfx("scan", null, -8)
	var o: Vector3 = p.global_position
	var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.96; tm.outer_radius = 1.0; tm.rings = 48; tm.ring_segments = 4
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.4, 0.95, 1, 0.8); mat.no_depth_test = true; tm.material = mat; ring.mesh = tm
	add_child(ring); ring.global_position = o; ring.scale = Vector3(1, 0.3, 1)
	var tw := create_tween().set_parallel(); tw.tween_property(ring, "scale", Vector3(70, 20, 70), 1.2).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 1.2); tw.chain().tween_callback(ring.queue_free)
	# nearest 3 of each resource, plus every scavenger in range
	var found := {"wood": [], "stone": [], "ore": [], "enemy": []}
	for b in get_tree().get_nodes_in_group("res"):
		var dist: float = b.global_position.distance_to(o)
		if dist < 70: found[b.get_meta("give").keys()[0]].append([dist, b.global_position + Vector3.UP * 3])
	for e in get_tree().get_nodes_in_group("enemy"):
		var dist: float = e.global_position.distance_to(o)
		if dist < 70: found.enemy.append([dist, e.global_position + Vector3.UP * 2.0, e.label])
	var cols := {"wood": RES_COL.wood, "stone": RES_COL.stone, "ore": RES_COL.ore, "enemy": Color(1, 0.3, 0.25)}
	for k in found:
		found[k].sort_custom(func(a, b): return a[0] < b[0])
		for hit in found[k].slice(0, 99 if k == "enemy" else 3): _tag(hit[1], "%s %dm" % [hit[2] if k == "enemy" else k.to_upper(), roundi(hit[0])], cols[k], hit[0] / 60.0)
func _tag(pos: Vector3, text: String, col: Color, delay: float):
	var l := Label3D.new(); l.text = text; l.modulate = col; l.outline_modulate = Color(0, 0, 0, 0.8); l.outline_size = 10
	l.font_size = 40; l.pixel_size = 0.0012; l.fixed_size = true; l.no_depth_test = true; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(l); l.global_position = pos; l.scale = Vector3.ZERO
	var tw := create_tween(); tw.tween_interval(delay); tw.tween_callback(func(): sfx("ping", null, -18))
	tw.tween_property(l, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(6.0); tw.tween_property(l, "modulate:a", 0.0, 0.8); tw.tween_callback(l.queue_free)
func on_bullet_hit(pos: Vector3, col: Object, b = null):
	if b and col.is_in_group("enemy") and not b.hostile: col.hurt(b.dmg)
	if b and b.hostile and col == $Player and state == "playing": $Player.damage(b.dmg)
	if b and b.hostile and col.is_in_group("defense") and state == "playing": col.get_meta("ctl").hurt(b.dmg)
	boom(pos, 0.6 if col.is_in_group("target") else 0.25)
	sfx("boom", pos, 0.0 if col.is_in_group("target") else -8.0)
	if col.is_in_group("target") and state == "playing":
		boom(col.global_position, 1.0); sfx("ding", null, -4)
		add_res({"wood": rng.randi_range(2, 4), "stone": rng.randi_range(1, 3), "ore": rng.randi_range(0, 1), "scrap": rng.randi_range(1, 2)}, col.global_position + Vector3.UP * 1.2)
		col.queue_free()
func hit_flash():
	flash.color.a = 0.35; create_tween().tween_property(flash, "color:a", 0.0, 0.4)
# A plain glowing bolt, used by enemies and turrets.
func shoot(from: Vector3, dir: Vector3, speed: float, dmg: float, hostile: bool, shooter: RID, col: Color):
	var b := Node3D.new(); b.set_script(load("res://bullet.gd"))
	var m := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.16; sm.height = 0.32; sm.radial_segments = 8; sm.rings = 4
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.albedo_color = col
	sm.material = mat; m.mesh = sm; b.add_child(m)
	b.vel = dir.normalized() * speed; b.dmg = dmg; b.hostile = hostile; b.shooter = shooter; b.tint = col; b.life = 3.0
	add_child(b); b.global_position = from
# Graphics options (from menu.gfx_opts): shadow 0 Off..3 High, grass 10-100 %, aa 0 Off/1 2x/2 4x, dust 0/1
var gfx_cur := {}
func set_graphics(c: Dictionary):
	gfx_cur = c
	if dust == null: return  # applied again once the world is built
	var sh: int = c.shadow; var sun: DirectionalLight3D = $Sun
	sun.shadow_enabled = sh > 0
	sun.directional_shadow_max_distance = [40.0, 40.0, 55.0, 90.0][sh]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if sh == 3 else DirectionalLight3D.SHADOW_ORTHOGONAL
	RenderingServer.directional_shadow_atlas_set_size([1024, 1024, 2048, 4096][sh], true)
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][c.aa]
	for mi in scatter: mi.multimesh.visible_instance_count = int(mi.multimesh.instance_count * c.grass / 100.0)
	dust.visible = c.dust > 0
func spawn_enemy(pos = null, kind := "") -> Node3D:
	if kind == "":  # weighted pick: scavengers are the most common
		var tot := 0; for k in ENEMIES: tot += ENEMIES[k][3]
		var roll := rng.randi_range(1, tot)
		for k in ENEMIES:
			roll -= ENEMIES[k][3]
			if roll <= 0: kind = k; break
	var def: Array = ENEMIES[kind]; var ground: bool = kind != "scav"
	var p: Vector3 = $Player.global_position
	for i in 10:
		var at: Vector3 = pos if pos != null else p + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(45, 70)
		if pos == null and Vector2(at.x, at.z).length() > 100: continue
		var e := CharacterBody3D.new(); e.set_script(load(def[0])); e.collision_layer = 2
		var m: Node3D = def[1].instantiate(); m.name = "Model"; m.scale = Vector3.ONE * def[2]; e.add_child(m)
		# hit spheres: scavenger body; walking turret hull; beetle body plus its boulder
		var hits: Array = {"scav": [[Vector3.ZERO, 0.8]], "crab": [[Vector3(0, 1.0, 0), 0.75]],
			"beetle": [[Vector3(0, 0.65, 0.1), 0.7], [Vector3(0, 0.8, -1.88), 0.8]]}[kind]
		for h in hits:
			var cs := CollisionShape3D.new(); var sh := SphereShape3D.new(); sh.radius = h[1]; cs.shape = sh; cs.position = h[0]; e.add_child(cs)
		if kind == "beetle":
			var b: Node3D = BoulderScene.instantiate(); b.name = "Boulder"; b.position = Vector3(0, 0.62, -1.45); m.add_child(b)
		e.position = at if pos != null else Vector3(at.x, height(at.x, at.z) + (0.0 if ground else 6.0), at.z); add_child(e); return e
	return null
# Loot from a defeated enemy, plus a 10% chance each of a Battery Pack and a Repair Kit.
func enemy_loot(pos: Vector3, id: String, n: int):
	drop_loot(pos, id, n)
	if rng.randf() < 0.1: drop_loot(pos, "battery", 1)
	if rng.randf() < 0.1: drop_loot(pos, "repair", 1)
# Loot bounces out and gets pulled into the drone when it flies close.
func drop_loot(pos: Vector3, id: String, n: int):
	for i in n:
		var m := MeshInstance3D.new(); var mat := StandardMaterial3D.new()
		match id:
			"ore": var sm := SphereMesh.new(); sm.radius = 0.22; sm.height = 0.4; sm.radial_segments = 5; sm.rings = 2; m.mesh = sm; mat.albedo_color = RES_COL.ore; mat.metallic = 0.5
			"stone": var sm := SphereMesh.new(); sm.radius = 0.25; sm.height = 0.38; sm.radial_segments = 6; sm.rings = 3; m.mesh = sm; mat.albedo_color = RES_COL.stone; mat.roughness = 1.0
			"battery": var cm := CylinderMesh.new(); cm.top_radius = 0.14; cm.bottom_radius = 0.14; cm.height = 0.42; cm.radial_segments = 10; m.mesh = cm; mat.albedo_color = Color(0.3, 0.85, 1); m.rotation.z = 0.5
			"repair": var bm := BoxMesh.new(); bm.size = Vector3(0.4, 0.26, 0.3); m.mesh = bm; mat.albedo_color = Color(0.35, 1, 0.5)
			_: var bm := BoxMesh.new(); bm.size = Vector3(0.35, 0.2, 0.3); m.mesh = bm; mat.albedo_color = RES_COL["scrap"]; mat.metallic = 0.6
		mat.emission_enabled = true; mat.emission = mat.albedo_color * (0.8 if id in USABLE else 0.4)
		m.material_override = mat; m.set_meta("id", id); m.add_to_group("pickup"); add_child(m); m.global_position = pos
		var land := pos + Vector3(rng.randf_range(-1.5, 1.5), 0, rng.randf_range(-1.5, 1.5)); land.y = height(land.x, land.z) + 0.4
		m.create_tween().tween_property(m, "global_position", land, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
# A Rock Roller's rock: a chip of boulder thrown in an arc that lands on the aim point.
func throw_rock(from: Vector3, at: Vector3, shooter: RID):
	var b := Node3D.new(); b.set_script(load("res://bullet.gd"))
	var r: Node3D = BoulderScene.instantiate(); r.scale = Vector3.ONE * 0.3; b.add_child(r)
	Enemy.skin(r, Color.WHITE)
	var g := 14.0; var tt := clampf(from.distance_to(at) / 13.0, 0.8, 1.8)
	b.vel = (at - from) / tt + Vector3.UP * 0.5 * g * tt; b.grav = g
	b.spin = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	b.dmg = 8.0; b.hostile = true; b.shooter = shooter; b.tint = Color(0.55, 0.45, 0.35); b.life = tt + 2.0
	add_child(b); b.global_position = from
func boom(pos: Vector3, s: float):
	var m := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.5; sm.height = 1.0
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(1, 0.6, 0.15); mat.emission_enabled = true; mat.emission = Color(1, 0.5, 0.1)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat; m.mesh = sm; add_child(m); m.global_position = pos; m.scale = Vector3.ONE * 0.2 * s
	var tw := create_tween().set_parallel(); tw.tween_property(m, "scale", Vector3.ONE * 3.0 * s, 0.35)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.35); tw.chain().tween_callback(m.queue_free)
func _unhandled_input(e):
	var press: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and not touch)
	if press and state == "start" and banner.visible: state = "playing"; banner.hide(); $Player.firing = false; $Player.cooldown = 0.3
func _process(d):
	var pl: Node3D = $Player
	if state != "over": _music(d)
	for m in get_tree().get_nodes_in_group("pickup"):
		m.rotation.y += d * 2.0
		var dist: float = m.global_position.distance_to(pl.global_position)
		var id: String = m.get_meta("id", "scrap")
		if room(id) <= 0: continue
		if dist < 1.5:
			if inv.has(id): add_res({id: 1}, m.global_position + Vector3.UP)
			else: craft.kit[id] += 1; float_text(m.global_position + Vector3.UP, "+1 " + craft.RECIPES[id].name, Color(0.3, 0.85, 1) if id == "battery" else Color(0.4, 1, 0.5)); menu.refresh()
			sfx("pop", null, -8); m.queue_free()
		elif dist < 7.0: m.global_position = m.global_position.move_toward(pl.global_position, d * 12.0)
	if state == "playing":
		play_time += d; scan_t -= d
		enemy_t -= d
		if enemy_t <= 0:
			enemy_t = 35.0
			if get_tree().get_nodes_in_group("enemy").size() < 3: spawn_enemy()
	Detail.drift(clouds, d); dust.global_position = pl.global_position
	for c in get_tree().get_nodes_in_group("target"):
		c.rotation.y += d * 0.3
	free_t = free_t + d if (not touch and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED) else 0.0
	if state == "playing" and free_t > 0.5:
		menu.open()
	crosshair.visible = state == "playing"; inv_lbl.visible = state == "playing"
	var p = $Player
	var bf: float = p.battery / p.max_battery
	bat_bar.value = bf * 100; hull_bar.value = p.hull / p.max_hull * 100
	bat_bar.get_node("L").text = "BATTERY %d%%%s" % [roundi(bf * 100), "  ⚡" if p.charging else ""]
	hull_bar.get_node("L").text = "HULL %d%%" % roundi(p.hull / p.max_hull * 100)
	bat_bar.modulate.a = 1.0 if bf > 0.2 or p.charging else 0.5 + 0.5 * absf(sin(Time.get_ticks_msec() * 0.008))
	toast_t -= d
	if toast_t <= 0:
		hud.text = ""
		if craft.placing != "":
			hud.text = "%s %d°: %s" % [craft.RECIPES[craft.placing].name, roundi(rad_to_deg(craft.rot)) % 360, "PLACE to build • ROTATE to turn • tap the slot to put away" if touch else "click to place • R / wheel rotate • Tab to put away"]
		if state == "playing" and bf <= 0: hud.text = "Battery empty! Limp back to the pad"
		elif state == "playing" and bf < 0.2 and craft.placing == "": hud.text = "Battery low, return to the pad"
	var t := ""
	for k in inv: t += "%s %d   (base %d)\n" % [k.capitalize(), inv[k], bank[k]]
	for id in craft.kit:
		if craft.kit[id] > 0: t += "%s x%d%s\n" % [craft.RECIPES[id].name, craft.kit[id], {"battery": "  [B]", "repair": "  [H]"}.get(id, "") if not touch else ""]
	inv_lbl.text = t
func float_text(pos: Vector3, text: String, col := Color(1, 0.9, 0.2)):
	var l := Label3D.new(); l.text = text; l.font_size = 64; l.outline_size = 12
	l.modulate = col; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true
	add_child(l); l.global_position = pos
	var tw := create_tween().set_parallel()
	tw.tween_property(l, "global_position", pos + Vector3.UP * 2.0, 1.2)
	tw.tween_property(l, "modulate:a", 0.0, 1.2).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)
