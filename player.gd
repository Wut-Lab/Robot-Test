extends CharacterBody3D
const SPEED := 4.0
var anim: AnimationPlayer
@onready var model: Node3D = $Model
@onready var pivot: Node3D = $Pivot
func _ready():
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	anim.get_animation("Hover").loop_mode = Animation.LOOP_LINEAR
	anim.play("Hover")
	# second player so firing runs on top of the hover loop
	fire_anim = AnimationPlayer.new(); anim.get_parent().add_child(fire_anim)
	fire_anim.root_node = anim.root_node
	var lib := AnimationLibrary.new(); lib.add_animation("Fire", anim.get_animation("Fire"))
	fire_anim.add_animation_library("", lib)
	hum = AudioStreamPlayer.new(); var hs: AudioStreamWAV = load("res://sfx/hum.wav").duplicate()
	hs.loop_mode = AudioStreamWAV.LOOP_FORWARD; hs.loop_end = hs.data.size() / 2
	hum.stream = hs; hum.volume_db = -20; hum.bus = "Effects"; add_child(hum); hum.play()
	var arm: SpringArm3D = $Pivot/SpringArm3D; arm.collision_mask = 1; arm.add_excluded_object(get_rid())
	if not DisplayServer.is_touchscreen_available(): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var cl := CanvasLayer.new(); add_child(cl)
	stick_base = _circle(70, Color(1,1,1,0.15)); stick_knob = _circle(32, Color(1,1,1,0.4))
	cl.add_child(stick_base); cl.add_child(stick_knob); stick_base.hide(); stick_knob.hide()
	if DisplayServer.is_touchscreen_available():
		fire_btn = _circle(45, Color(1,0.4,0.2,0.35)); cl.add_child(fire_btn)
		fire_lbl = Label.new(); var l := fire_lbl; l.text = "FIRE"; l.size = fire_btn.size
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fire_btn.add_child(l)
		craft_btn = _circle(38, Color(0.95,0.6,0.25,0.4)); cl.add_child(craft_btn)
		var cl3 := Label.new(); cl3.text = "BAG"; cl3.size = craft_btn.size
		cl3.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; cl3.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		craft_btn.add_child(cl3)
		scan_btn = _btn(cl, 30, "SCAN"); scan_btn.get_child(0).add_theme_font_size_override("font_size", 15)
		up_btn = _btn(cl, 34, "▲"); down_btn = _btn(cl, 34, "▼")
		collect_btn = _circle(42, Color(0.3,0.9,1,0.35)); cl.add_child(collect_btn)
		cl2 = Label.new(); cl2.text = "COLLECT"; cl2.size = collect_btn.size
		cl2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; cl2.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		collect_btn.add_child(cl2)
	beam = MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.06; cm.bottom_radius = 0.06; cm.height = 1.0
	cm.radial_segments = 6; cm.rings = 1
	beam_mat = StandardMaterial3D.new(); beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; cm.material = beam_mat
	beam.mesh = cm; beam.top_level = true; add_child(beam); beam.hide()
func _btn(cl: CanvasLayer, r: float, t: String) -> Control:
	var b := _circle(r, Color(1,1,1,0.25)); cl.add_child(b)
	var l := Label.new(); l.text = t; l.size = b.size; l.add_theme_font_size_override("font_size", 26)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(l); return b
# meters and upgradable stats
var max_battery := 100.0
var battery := 100.0
var max_hull := 100.0
var hull := 100.0
var beam_range := 16.0
var beam_speed := 1.0
var charging := false
var collecting := false
var collect_id := -1
var collect_btn: Control
var craft_btn: Control
var scan_btn: Control
var cl2: Label
var held_btn := {}  # touch index -> button it pressed
# touch buttons squash and brighten with a short buzz when pressed, and spring back on release
func _fx(b: Control, down: bool):
	var tw := b.create_tween().set_parallel()
	tw.tween_property(b, "scale", Vector2.ONE * (0.86 if down else 1.0), 0.07 if down else 0.25).set_trans(Tween.TRANS_QUAD if down else Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "modulate", Color(1.5, 1.5, 1.5) if down else Color.WHITE, 0.07 if down else 0.25)
	if down: get_parent().menu._buzz()
func _relabel(l: Label, t: String):  # pop the label when its name changes
	if l.text == t: return
	l.text = t; l.pivot_offset = l.size / 2; l.scale = Vector2.ONE * 1.35
	l.create_tween().tween_property(l, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
var fire_lbl: Label
var beam: MeshInstance3D
var beam_mat: StandardMaterial3D
func damage(n: float):
	hull -= n; get_parent().hit_flash(); get_parent().sfx("boom", global_position, -6)
	if hull <= 0: get_parent().drone_lost()
var up_btn: Control
var down_btn: Control
var up_id := -1
var down_id := -1
var fire_anim: AnimationPlayer
var hum: AudioStreamPlayer
var fire_btn: Control
var cooldown := 0.0
var firing := false
var fire_id := -1
const Bullet := preload("res://bullet.gd")
func fire():
	if cooldown > 0: return
	var w := get_parent()
	if w.state != "playing" or battery <= 0: return
	battery = max(0.0, battery - 1.0)
	cooldown = 0.35; fire_anim.stop(); fire_anim.play("Fire")
	model.rotation.y = pivot.global_rotation.y + PI
	model.rotation.x = 0
	var cam := get_viewport().get_camera_3d()
	var o := cam.global_position; var f := -cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(o, o + f * 150); q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var aim: Vector3 = hit.position if hit else o + f * 150
	if w.touch:
		var best := cos(deg_to_rad(7.0))
		for t in get_tree().get_nodes_in_group("target") + get_tree().get_nodes_in_group("enemy"):
			var to: Vector3 = t.global_position - o
			if to.length() < 90 and f.dot(to.normalized()) > best: best = f.dot(to.normalized()); aim = t.global_position
	var muzzle: Vector3 = model.find_child("Muzzle brake", true, false).global_position
	muzzle += model.global_basis.z * 0.3
	var b := Node3D.new(); b.set_script(Bullet)
	var vis: Node3D = model.find_child("Projectile", true, false).duplicate()
	vis.transform = Transform3D.IDENTITY.scaled(Vector3.ONE * 4.5); b.add_child(vis)
	for mi in vis.find_children("*", "MeshInstance3D", true, false):
		var om := StandardMaterial3D.new(); om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		om.albedo_color = Color(1, 0.55, 0.1) if "core" in mi.name else Color(1, 0.4, 0.05, 0.5)
		if not "core" in mi.name: om.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = om
	w.sfx("shoot", null, -6)
	var dir := (aim - muzzle).normalized()
	b.vel = dir * 45.0; b.shooter = get_rid()
	w.add_child(b); b.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP, true), muzzle)
func _hit(b: Control, p: Vector2) -> bool:
	return b != null and p.distance_to(b.position + b.size / 2) < b.size.x / 2 + 12
func _on_fire_btn(p: Vector2) -> bool:
	return fire_btn != null and p.distance_to(fire_btn.position + fire_btn.size / 2) < 60
var stick_base: Control
var stick_knob: Control
var stick_id := -1
var look_id := -1
var stick_origin := Vector2.ZERO
var stick_vec := Vector2.ZERO
func _circle(r: float, c: Color) -> Control:
	var p := Panel.new(); var sb := StyleBoxFlat.new(); sb.bg_color = c
	sb.set_corner_radius_all(int(r)); p.add_theme_stylebox_override("panel", sb)
	p.size = Vector2(r, r) * 2; p.pivot_offset = p.size / 2; p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p
var look_yaw := 0.0
var look_pitch := 0.0
func _release(i: int):
	if held_btn.has(i): _fx(held_btn[i], false); held_btn.erase(i)
	if i == stick_id: stick_id = -1; stick_vec = Vector2.ZERO; stick_base.hide(); stick_knob.hide()
	if i == look_id: look_id = -1
	if i == fire_id: fire_id = -1; firing = false
	if i == up_id: up_id = -1
	if i == collect_id: collect_id = -1; collecting = false
	if i == down_id: down_id = -1
func _notification(what):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		for i in [stick_id, look_id, fire_id, up_id, down_id, collect_id]: _release(i)
func _place(ctrl: Control, at: Vector2): ctrl.position = at - ctrl.size / 2
func _unhandled_input(e):
	var cr: Node = get_parent().craft
	if get_parent().state == "menu": return
	if e is InputEventScreenTouch:
		var left: bool = e.position.x < get_viewport().get_visible_rect().size.x / 2
		if e.pressed:
			_release(e.index)
			for b in [craft_btn, scan_btn, collect_btn, up_btn, down_btn]:
				if _hit(b, e.position): _fx(b, true); held_btn[e.index] = b
			if not held_btn.has(e.index) and _on_fire_btn(e.position): _fx(fire_btn, true); held_btn[e.index] = fire_btn
			if _hit(craft_btn, e.position): cr.toggle(); return
			if _hit(scan_btn, e.position): get_parent().scan(); return
			if get_parent().qbar.tap(e.position): return
			if cr.placing != "" and _on_fire_btn(e.position): cr.rotate_piece(); return
			if _hit(collect_btn, e.position) and get_parent().qbar.use(): return
			if _on_fire_btn(e.position): fire_id = e.index; firing = true; return
			if _hit(collect_btn, e.position): collect_id = e.index; collecting = true; return
			if _hit(up_btn, e.position): up_id = e.index; return
			if _hit(down_btn, e.position): down_id = e.index; return
			if left:
				stick_id = e.index; stick_origin = e.position
				_place(stick_base, e.position); _place(stick_knob, e.position)
				stick_base.show(); stick_knob.show()
			elif not left: look_id = e.index
		else: _release(e.index)
		return
	if e is InputEventScreenDrag:
		if e.index == stick_id:
			var off: Vector2 = e.position - stick_origin
			if off.length() > 70: stick_origin = e.position - off.limit_length(70); _place(stick_base, stick_origin)
			var v: Vector2 = (e.position - stick_origin).limit_length(70)
			stick_vec = v / 70 if v.length() > 8 else Vector2.ZERO
			_place(stick_knob, stick_origin + v)
		elif e.index == look_id or e.index == fire_id or e.index == collect_id:
			var r: Vector2 = e.relative.limit_length(60) / get_viewport().get_visible_rect().size.y * 2.4
			look_yaw -= r.x; look_pitch = clamp(look_pitch - r.y, -1.2, 0.5)
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look_yaw -= e.relative.x * 0.005; look_pitch = clamp(look_pitch - e.relative.y * 0.005, -1.2, 0.5)
		pivot.rotation = Vector3(look_pitch, look_yaw, 0)
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not DisplayServer.is_touchscreen_available():
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if e.pressed: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif cr.placing != "":
			if e.pressed: cr.place()
		else: firing = e.pressed
	if e is InputEventMouseButton and cr.placing != "" and e.pressed:
		if e.button_index == MOUSE_BUTTON_RIGHT: cr.place(); return
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: cr.rotate_piece(1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1); return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and e.pressed and get_parent().qbar.held() in get_parent().USABLE: get_parent().use(get_parent().qbar.held()); return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and not DisplayServer.is_touchscreen_available():
		collecting = e.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and cr.placing == ""
	if e.is_action_pressed("ui_cancel"): Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
func _physics_process(d):
	if cl2:
		var w = get_parent(); var placing: bool = w.craft.placing != ""
		_relabel(cl2, "PLACE" if placing else ("USE" if w.qbar.held() in w.USABLE else "COLLECT"))
		_relabel(fire_lbl, "ROTATE" if placing else "FIRE")
	pivot.rotation.y = lerp_angle(pivot.rotation.y, look_yaw, min(1.0, 20 * d))
	pivot.rotation.x = lerp(pivot.rotation.x, look_pitch, min(1.0, 20 * d))
	var k := func(a, b): return float(Input.is_key_pressed(a) or Input.is_key_pressed(b))
	var i := Vector2(k.call(KEY_D, KEY_RIGHT) - k.call(KEY_A, KEY_LEFT), k.call(KEY_S, KEY_DOWN) - k.call(KEY_W, KEY_UP))
	if stick_vec != Vector2.ZERO: i = stick_vec
	var amt: float = min(i.length(), 1.0)
	if battery <= 0: amt *= 0.35  # power-down: crawl home
	var dir := (pivot.global_basis * Vector3(i.x, 0, i.y))
	dir.y = 0; dir = dir.normalized()
	velocity.x = dir.x * SPEED * amt; velocity.z = dir.z * SPEED * amt
	cooldown -= d
	if firing: fire()
	var vs := get_viewport().get_visible_rect().size
	if fire_btn:
		_place(fire_btn, vs - Vector2(90, 90))
		_place(collect_btn, vs - Vector2(90, 210))
		_place(craft_btn, Vector2(70, 150)); _place(scan_btn, Vector2(70, 240))
		_place(up_btn, vs - Vector2(200, 160)); _place(down_btn, vs - Vector2(200, 70))
	var v := float(Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_E) or up_id != -1) - float(Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_Q) or down_id != -1)
	velocity.y = v * 4.0
	if battery <= 0: velocity.y = min(velocity.y, 0.0) if is_on_floor() else -1.5
	var w := get_parent()
	var beaming := _beam(d)
	var pp: Vector3 = w.pad_pos
	charging = Vector2(global_position.x - pp.x, global_position.z - pp.z).length() < 2.5 and global_position.y - pp.y < 4.0
	if charging:
		battery = min(max_battery, battery + 20.0 * d); w.deposit()
		if w.state == "playing": hull = min(max_hull, hull + 3.0 * d)  # the pad slowly patches the hull too
	elif w.state == "playing":
		battery = max(0.0, battery - (0.12 + 0.5 * amt + 0.4 * abs(v) + (2.5 if beaming else 0.0)) * d)
	hum.pitch_scale = lerp(hum.pitch_scale, (1.0 + 0.3 * amt + 0.2 * abs(v) + (0.35 if beaming else 0.0)) * (0.6 if battery <= 0 else 1.0), 4 * d)
	if global_position.y > get_parent().CAP - 2 and v > 0: velocity.y = 0  # height cap
	move_and_slide()
	var hp := Vector2(global_position.x, global_position.z)
	if global_position.y > get_parent().CAP: global_position.y = get_parent().CAP
	if hp.length() > 108: hp = hp.limit_length(108); global_position.x = hp.x; global_position.z = hp.y
	# drone always faces where you aim; lean into movement
	model.rotation.y = lerp_angle(model.rotation.y, pivot.global_rotation.y + PI, 10 * d)
	model.rotation.x = lerp(model.rotation.x, -0.15 * i.y, 5 * d)
	model.rotation.z = lerp(model.rotation.z, 0.12 * i.x, 5 * d)

func _beam(d: float) -> bool:
	# collector beam: hold on a tree or rock in range to break it down into resources
	var w := get_parent()
	if not collecting or w.state != "playing" or battery <= 0: beam.hide(); return false
	var cam := get_viewport().get_camera_3d()
	var o := cam.global_position; var f := -cam.global_basis.z
	var reach := beam_range + 8.0
	var q := PhysicsRayQueryParameters3D.create(o, o + f * reach); q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var src: Vector3 = model.global_position + Vector3.UP * 0.2
	var end: Vector3 = hit.position if hit else o + f * reach
	var ok: bool = not hit.is_empty() and hit.collider.is_in_group("res") and src.distance_to(end) <= beam_range
	if src.distance_to(end) > beam_range: end = src + (end - src).limit_length(beam_range)
	var dir := end - src; var ln := dir.length()
	if ln < 0.05: beam.hide(); return true
	var up := Vector3.UP if abs(dir.normalized().y) < 0.98 else Vector3.FORWARD
	beam.global_transform = Transform3D(Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, -PI / 2) * Basis.from_scale(Vector3(1, ln, 1)), src + dir / 2)
	beam_mat.albedo_color = Color(0.4, 1, 0.9, 0.55 + 0.25 * sin(Time.get_ticks_msec() * 0.03)) if ok else Color(1, 1, 1, 0.2)
	beam.show()
	if ok: w.collect(hit.collider, d * beam_speed, end)
	return true
