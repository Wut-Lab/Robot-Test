extends Node3D
const TargetScene := preload("res://target.glb")
var n := FastNoiseLite.new()
var ridge := FastNoiseLite.new()  # mountain ridges
var mask := FastNoiseLite.new()   # where mountains rise
const CAP := 58.0  # highest the drone may fly
var rng := RandomNumberGenerator.new()
var score := 0
var time_left := 60.0
var state := "start"
var best := 0
var touch := DisplayServer.is_touchscreen_available()
var over_t := 0.0
var free_t := 0.0
static var autostart := false  # set when replaying, so the fresh map starts right away
var score_lbl: Label
var hud: Label
var banner: Label
func height(x: float, z: float) -> float:
	# gentle hills, flat near the start, with random mountain ranges further out
	var d := Vector2(x, z).length()
	var hills: float = n.get_noise_2d(x, z) * 6.0 * clamp(d / 25.0, 0, 1)
	var r: float = 1.0 - abs(ridge.get_noise_2d(x, z))
	var m := clampf(mask.get_noise_2d(x, z) * 1.8 + 0.2, 0, 1)
	return hills + r * r * 46.0 * m * smoothstep(38.0, 80.0, d)
func _ready():
	rng.randomize()
	n.seed = rng.randi(); ridge.seed = rng.randi(); mask.seed = rng.randi()
	n.frequency = 0.02; ridge.frequency = 0.011; mask.frequency = 0.012
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var S := 160; var R := 1.5
	var h = func(x, z): return height(x, z)
	for x in range(-S/2, S/2):
		for z in range(-S/2, S/2):
			for p in [[0,0],[1,0],[0,1],[1,0],[1,1],[0,1]]:
				var px = (x + p[0]) * R; var pz = (z + p[1]) * R
				var y = h.call(px, pz)
				var col := Color(0.3, 0.55, 0.25).lerp(Color(0.6, 0.55, 0.45), clamp(y / 6.0, 0, 1))
				col = col.lerp(Color(0.36, 0.34, 0.33), smoothstep(8.0, 16.0, y))  # rock
				col = col.lerp(Color(0.95, 0.96, 1.0), smoothstep(30.0, 34.0, y + n.get_noise_2d(px * 4, pz * 4) * 3))  # snow
				st.set_color(col)
				st.add_vertex(Vector3(px, y, pz))
	st.generate_normals()
	var mi := MeshInstance3D.new(); mi.mesh = st.commit()
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; mi.material_override = m
	add_child(mi); mi.create_trimesh_collision()
	Trees.plant(self, h, 150, rng.randi())
	var cl := CanvasLayer.new(); add_child(cl)
	hud = Label.new(); hud.add_theme_font_size_override("font_size", 28)
	hud.add_theme_color_override("font_outline_color", Color.BLACK); hud.add_theme_constant_override("outline_size", 6)
	hud.set_anchors_preset(Control.PRESET_CENTER_TOP); hud.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; hud.position.y = 12; cl.add_child(hud)
	score_lbl = hud.duplicate(); score_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	score_lbl.grow_horizontal = Control.GROW_DIRECTION_BEGIN; score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_lbl.offset_right = -20; score_lbl.offset_top = 12; cl.add_child(score_lbl)
	var cf := ConfigFile.new()
	if cf.load("user://best.cfg") == OK: best = cf.get_value("s", "best", 0)
	banner = hud.duplicate(); banner.set_anchors_preset(Control.PRESET_CENTER); banner.position = Vector2.ZERO
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner.grow_vertical = Control.GROW_DIRECTION_BOTH; banner.add_theme_font_size_override("font_size", 26)
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0, 0, 0, 0.55); bg.set_corner_radius_all(12); bg.set_content_margin_all(24)
	banner.add_theme_stylebox_override("normal", bg); cl.add_child(banner)
	if autostart: autostart = false; restart()
	else: show_start()
	var ch := Label.new(); ch.text = "+"; ch.set_anchors_preset(Control.PRESET_CENTER); ch.add_theme_font_size_override("font_size", 32)
	ch.grow_horizontal = Control.GROW_DIRECTION_BOTH; ch.grow_vertical = Control.GROW_DIRECTION_BOTH
	ch.add_theme_color_override("font_outline_color", Color.BLACK); ch.add_theme_constant_override("outline_size", 4); cl.add_child(ch)
	for i in 10: spawn_target()
	var him := _robot("Walker", "res://walker.glb", "Right arm", -1.0, Vector3(5, 0, 5))
	var her := _robot("Walker2", "res://fembot.glb", "Left arm", 1.0, Vector3(4, 0, 5))
	her.leader = him; him.follower = her
func _robot(nm: String, path: String, arm: String, sgn: float, at: Vector3) -> CharacterBody3D:
	var w := CharacterBody3D.new(); w.name = nm; w.collision_layer = 2; w.set_script(load("res://walker.gd"))
	w.arm_name = arm; w.arm_sign = sgn
	var wc := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.68; cap.height = 4.05
	wc.shape = cap; wc.position.y = 2.03; w.add_child(wc)
	var wm: Node3D = load(path).instantiate(); wm.name = "Model"; wm.scale = Vector3.ONE * 2.25; w.add_child(wm)
	w.position = Vector3(at.x, height(at.x, at.z) + 1, at.z); add_child(w)
	return w
func sfx(name: String, pos = null, db := 0.0):
	var p: Node
	if pos == null: p = AudioStreamPlayer.new()
	else: p = AudioStreamPlayer3D.new(); p.unit_size = 6
	p.stream = load("res://sfx/%s.wav" % name); p.volume_db = db
	add_child(p)
	if pos != null: p.global_position = pos
	p.play(); p.finished.connect(p.queue_free)
func spawn_target():
	var a := rng.randf() * TAU; var r := rng.randf_range(8, 30)
	var x := cos(a) * r; var z := sin(a) * r
	var t := StaticBody3D.new(); t.add_to_group("target"); t.collision_layer = 2
	t.position = Vector3(x, height(x, z) + rng.randf_range(1.5, 5), z)
	var cs := CollisionShape3D.new(); var sh := SphereShape3D.new(); sh.radius = 0.85; cs.shape = sh; t.add_child(cs)
	var m: Node3D = TargetScene.instantiate(); m.scale = Vector3.ONE * 1.4; m.position.y = -1.4; t.add_child(m)
	var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
	ap.get_animation("Bob").loop_mode = Animation.LOOP_LINEAR; ap.play("Bob"); ap.seek(rng.randf() * 3.0)
	t.rotation.y = rng.randf() * TAU
	t.set_meta("base_y", t.position.y); t.set_meta("phase", rng.randf() * TAU)
	add_child(t)
func on_bullet_hit(pos: Vector3, col: Object):
	boom(pos, 0.6 if col.is_in_group("target") else 0.25)
	sfx("boom", pos, 0.0 if col.is_in_group("target") else -8.0)
	if col.is_in_group("target") and state == "playing":
		score += 1; boom(col.global_position, 1.0); plus_one(col.global_position + Vector3.UP * 1.2); sfx("ding", null, -4); col.queue_free(); spawn_target()
func boom(pos: Vector3, s: float):
	var m := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.5; sm.height = 1.0
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(1, 0.6, 0.15); mat.emission_enabled = true; mat.emission = Color(1, 0.5, 0.1)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat; m.mesh = sm; add_child(m); m.global_position = pos; m.scale = Vector3.ONE * 0.2 * s
	var tw := create_tween().set_parallel(); tw.tween_property(m, "scale", Vector3.ONE * 3.0 * s, 0.35)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.35); tw.chain().tween_callback(m.queue_free)
func show_start():
	var t := "DRONE GUNNER\nPop as many balloon targets as you can in 60 seconds!\n\n"
	if touch: t += "Left thumb: move   •   Right thumb: drag to aim\nHold FIRE to shoot (slide it to aim)   •   ▲ ▼ fly up / down\n\nTap to start"
	else: t += "WASD: move   •   Mouse: aim   •   Left click: fire\nSpace: fly up   •   Shift: fly down   •   Esc: pause\n\nClick to start"
	banner.text = t; banner.show()
func restart():
	score = 0; time_left = 60.0; state = "playing"; banner.hide()
	$Player.firing = false; $Player.cooldown = 0.3
func _unhandled_input(e):
	var press: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and not touch)
	if not press: return
	if state == "start": restart()
	elif state == "over" and over_t <= 0:
		# every new round gets a freshly generated map
		autostart = true; get_tree().reload_current_scene()
	elif state == "paused": state = "playing"; banner.hide(); $Player.firing = false
func _process(d):
	for c in get_tree().get_nodes_in_group("target"):
		c.rotation.y += d * 0.3
	over_t -= d
	free_t = free_t + d if (not touch and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED) else 0.0
	if state == "playing" and free_t > 0.5:
		state = "paused"; banner.text = "PAUSED\n\nClick to resume"; banner.show()
	if state == "playing":
		time_left -= d
		if time_left <= 0:
			time_left = 0; state = "over"; over_t = 1.0; $Player.firing = false
			var nb := score > best
			if nb:
				best = score; var cf := ConfigFile.new(); cf.set_value("s", "best", best); cf.save("user://best.cfg")
			banner.text = "TIME'S UP!\n\nScore: %d%s\n\n%s to play again" % [score, "   NEW BEST!" if nb else "", "Tap" if touch else "Click"]
			banner.show()
	hud.text = "%d" % ceil(time_left)
	score_lbl.text = "Score: %d\nBest: %d" % [score, best]
func plus_one(pos: Vector3):
	var l := Label3D.new(); l.text = "+1"; l.font_size = 96; l.outline_size = 16
	l.modulate = Color(1, 0.9, 0.2); l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true
	add_child(l); l.global_position = pos
	var tw := create_tween().set_parallel()
	tw.tween_property(l, "global_position", pos + Vector3.UP * 2.0, 1.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.0).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)
