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
	hum.stream = hs; hum.volume_db = -20; add_child(hum); hum.play()
	var arm: SpringArm3D = $Pivot/SpringArm3D; arm.collision_mask = 1; arm.add_excluded_object(get_rid())
	if not DisplayServer.is_touchscreen_available(): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var cl := CanvasLayer.new(); add_child(cl)
	stick_base = _circle(70, Color(1,1,1,0.15)); stick_knob = _circle(32, Color(1,1,1,0.4))
	cl.add_child(stick_base); cl.add_child(stick_knob); stick_base.hide(); stick_knob.hide()
	if DisplayServer.is_touchscreen_available():
		fire_btn = _circle(45, Color(1,0.4,0.2,0.35)); cl.add_child(fire_btn)
		var l := Label.new(); l.text = "FIRE"; l.size = fire_btn.size
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fire_btn.add_child(l)
		up_btn = _btn(cl, 34, "▲"); down_btn = _btn(cl, 34, "▼")
func _btn(cl: CanvasLayer, r: float, t: String) -> Control:
	var b := _circle(r, Color(1,1,1,0.25)); cl.add_child(b)
	var l := Label.new(); l.text = t; l.size = b.size; l.add_theme_font_size_override("font_size", 26)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(l); return b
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
	if w.state != "playing": return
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
		for t in get_tree().get_nodes_in_group("target"):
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
	if i == stick_id: stick_id = -1; stick_vec = Vector2.ZERO; stick_base.hide(); stick_knob.hide()
	if i == look_id: look_id = -1
	if i == fire_id: fire_id = -1; firing = false
	if i == up_id: up_id = -1
	if i == down_id: down_id = -1
func _notification(what):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		for i in [stick_id, look_id, fire_id, up_id, down_id]: _release(i)
func _place(ctrl: Control, at: Vector2): ctrl.position = at - ctrl.size / 2
func _unhandled_input(e):
	if e is InputEventScreenTouch:
		var left: bool = e.position.x < get_viewport().get_visible_rect().size.x / 2
		if e.pressed:
			_release(e.index)
			if _on_fire_btn(e.position): fire_id = e.index; firing = true; return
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
		elif e.index == look_id or e.index == fire_id:
			var r: Vector2 = e.relative.limit_length(60) / get_viewport().get_visible_rect().size.y * 2.4
			look_yaw -= r.x; look_pitch = clamp(look_pitch - r.y, -1.2, 0.5)
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look_yaw -= e.relative.x * 0.005; look_pitch = clamp(look_pitch - e.relative.y * 0.005, -1.2, 0.5)
		pivot.rotation = Vector3(look_pitch, look_yaw, 0)
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not DisplayServer.is_touchscreen_available():
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if e.pressed: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else: firing = e.pressed
	if e.is_action_pressed("ui_cancel"): Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
func _physics_process(d):
	pivot.rotation.y = lerp_angle(pivot.rotation.y, look_yaw, min(1.0, 20 * d))
	pivot.rotation.x = lerp(pivot.rotation.x, look_pitch, min(1.0, 20 * d))
	var k := func(a, b): return float(Input.is_key_pressed(a) or Input.is_key_pressed(b))
	var i := Vector2(k.call(KEY_D, KEY_RIGHT) - k.call(KEY_A, KEY_LEFT), k.call(KEY_S, KEY_DOWN) - k.call(KEY_W, KEY_UP))
	if stick_vec != Vector2.ZERO: i = stick_vec
	var amt: float = min(i.length(), 1.0)
	var dir := (pivot.global_basis * Vector3(i.x, 0, i.y))
	dir.y = 0; dir = dir.normalized()
	velocity.x = dir.x * SPEED * amt; velocity.z = dir.z * SPEED * amt
	cooldown -= d
	if firing: fire()
	var vs := get_viewport().get_visible_rect().size
	if fire_btn:
		_place(fire_btn, vs - Vector2(90, 90))
		_place(up_btn, vs - Vector2(200, 160)); _place(down_btn, vs - Vector2(200, 70))
	var v := float(Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_E) or up_id != -1) - float(Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_Q) or down_id != -1)
	velocity.y = v * 4.0
	hum.pitch_scale = lerp(hum.pitch_scale, 1.0 + 0.3 * amt + 0.2 * abs(v), 4 * d)
	if global_position.y > get_parent().CAP - 2 and v > 0: velocity.y = 0  # height cap
	move_and_slide()
	var hp := Vector2(global_position.x, global_position.z)
	if global_position.y > get_parent().CAP: global_position.y = get_parent().CAP
	if hp.length() > 108: hp = hp.limit_length(108); global_position.x = hp.x; global_position.z = hp.y
	# drone always faces where you aim; lean into movement
	model.rotation.y = lerp_angle(model.rotation.y, pivot.global_rotation.y + PI, 10 * d)
	model.rotation.x = lerp(model.rotation.x, -0.15 * i.y, 5 * d)
	model.rotation.z = lerp(model.rotation.z, 0.12 * i.x, 5 * d)
