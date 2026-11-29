class_name Player
extends CharacterBody3D
## The player's cannon drone: flight, aiming, the cannon, the collector beam, battery and hull.
## Desktop uses keyboard and mouse; phones get an on-screen stick and buttons (built in _build_touch_ui).

const SPEED := 4.0
const CLIMB := 4.0
const SHOT_SPEED := 45.0
const SHOT_COOLDOWN := 0.35
const SHOT_BATTERY := 1.0
const PAD_RADIUS := 2.5
const PAD_CHARGE := 20.0    # battery per second on the pad
const PAD_REPAIR := 3.0     # hull per second on the pad
const ProjectileScript := preload("res://scripts/combat/projectile.gd")

# meters and upgradable stats
var max_battery := 100.0
var battery := 100.0
var max_hull := 100.0
var hull := 100.0
var beam_range := 16.0
var beam_speed := 1.0

# state
var charging := false
var collecting := false
var firing := false
var cooldown := 0.0
var look_yaw := 0.0
var look_pitch := 0.0
var push := Vector3.ZERO  # knock-back (e.g. the dragon's wing beat), fades out
var shield := 0.0         # seconds of no damage left (just respawned)

# parts
var anim: AnimationPlayer
var fire_anim: AnimationPlayer   # a second player so firing runs on top of the hover loop
var hum: AudioStreamPlayer
var beam: MeshInstance3D
var beam_mat: StandardMaterial3D
var headlight: SpotLight3D       # on at night, points where you aim
var glow: OmniLight3D            # a soft glow around the drone at night

# touch controls (phones only)
var fire_btn: Control
var collect_btn: Control
var craft_btn: Control
var scan_btn: Control
var up_btn: Control
var down_btn: Control
var fire_lbl: Label
var collect_lbl: Label
var stick_base: Control
var stick_knob: Control
var stick_origin := Vector2.ZERO
var stick_vec := Vector2.ZERO
var touch_layer: CanvasLayer  # hidden on the title screen and Game Over
var held_btn := {}  # touch index -> button it pressed
var stick_id := -1
var look_id := -1
var slop := {}  # touch index -> how far a thumb on FIRE/COLLECT has moved (it aims only past BTN_SLOP)
const BTN_SLOP := 26.0
const BTN_AIM := 0.5  # aiming by sliding from FIRE/COLLECT is half speed
const CLUSTER := Vector2(260, 280)  # bottom-right corner: touches here press the nearest button, never look
var fire_id := -1
var collect_id := -1
var up_id := -1
var down_id := -1

@onready var model: Node3D = $Model
@onready var pivot: Node3D = $Pivot
@onready var w: World = get_parent()


func _ready() -> void:
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	anim.get_animation("Hover").loop_mode = Animation.LOOP_LINEAR
	anim.play("Hover")
	fire_anim = AnimationPlayer.new(); anim.get_parent().add_child(fire_anim)
	fire_anim.root_node = anim.root_node
	var lib := AnimationLibrary.new(); lib.add_animation("Fire", anim.get_animation("Fire"))
	fire_anim.add_animation_library("", lib)
	hum = AudioStreamPlayer.new(); var hs: AudioStreamWAV = load("res://assets/audio/hum.wav").duplicate()
	hs.loop_mode = AudioStreamWAV.LOOP_FORWARD; hs.loop_end = hs.data.size() / 2
	hum.stream = hs; hum.volume_db = -20; hum.bus = "Effects"; add_child(hum); hum.play()
	var arm: SpringArm3D = $Pivot/SpringArm3D; arm.collision_mask = 1; arm.add_excluded_object(get_rid())
	if not w.touch: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_build_touch_ui()
	beam = MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.06; cm.bottom_radius = 0.06; cm.height = 1.0
	cm.radial_segments = 6; cm.rings = 1
	beam_mat = StandardMaterial3D.new(); beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; cm.material = beam_mat
	beam.mesh = cm; beam.top_level = true; add_child(beam); beam.hide()
	headlight = SpotLight3D.new(); headlight.spot_range = 30.0; headlight.spot_angle = 24.0; headlight.spot_attenuation = 1.6
	headlight.light_color = Color(1, 0.95, 0.8); headlight.position = Vector3(0, 0.3, -0.6); pivot.add_child(headlight)
	glow = OmniLight3D.new(); glow.omni_range = 5.0; glow.light_color = Color(0.5, 0.85, 1); glow.position.y = 0.4; add_child(glow)
	set_lamp(0.0)


## Night lighting: dark 0 (day) .. 1 (full night).
func set_lamp(dark: float) -> void:
	if headlight == null: return
	headlight.light_energy = dark * 1.6; glow.light_energy = dark * 0.7
	headlight.visible = dark > 0.01 and visible; glow.visible = headlight.visible


# ---- health ----

## Knocks the drone along v (metres per second), fading over about a second.
func shove(v: Vector3) -> void: push += v


func damage(n: float) -> void:
	if shield > 0.0 or w.state == "over": return
	hull -= n; w.hud.hit_flash(); w.fx.sfx("boom", global_position, -6)
	if hull <= 0: w.drone_lost()


# ---- movement, battery and the pad ----

func _physics_process(d: float) -> void:
	shield = maxf(0.0, shield - d)
	if collect_lbl:
		touch_layer.visible = w.state == "playing"
		var placing: bool = w.craft.placing != ""
		_relabel(collect_lbl, "PLACE" if placing else ("USE" if w.qbar.held() in Inventory.USABLE else "COLLECT"))
		_relabel(fire_lbl, "ROTATE" if placing else "FIRE")
		_layout_touch_ui()
	pivot.rotation.y = lerp_angle(pivot.rotation.y, look_yaw, minf(1.0, 20 * d))
	pivot.rotation.x = lerpf(pivot.rotation.x, look_pitch, minf(1.0, 20 * d))
	var k := func(a, b): return float(Input.is_key_pressed(a) or Input.is_key_pressed(b))
	var i := Vector2(k.call(KEY_D, KEY_RIGHT) - k.call(KEY_A, KEY_LEFT), k.call(KEY_S, KEY_DOWN) - k.call(KEY_W, KEY_UP))
	if stick_vec != Vector2.ZERO: i = stick_vec
	var amt: float = minf(i.length(), 1.0)
	if battery <= 0: amt *= 0.35  # power-down: crawl home
	var dir := (pivot.global_basis * Vector3(i.x, 0, i.y))
	dir.y = 0; dir = dir.normalized()
	velocity.x = dir.x * SPEED * amt; velocity.z = dir.z * SPEED * amt
	cooldown -= d
	if firing or (w.touch and w.options.settings.get("autofire", false) and w.state == "playing" and _near_crosshair(["enemy"], FRICTION_ANGLE, 70.0)): fire()
	var up := Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_E) or up_id != -1
	var down := Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_Q) or down_id != -1
	var v := float(up) - float(down)
	velocity.y = v * CLIMB
	if battery <= 0: velocity.y = minf(velocity.y, 0.0) if is_on_floor() else -1.5
	var beaming := _beam(d)
	var pp: Vector3 = w.pad_pos
	charging = Vector2(global_position.x - pp.x, global_position.z - pp.z).length() < PAD_RADIUS and global_position.y - pp.y < 4.0
	if charging:
		battery = minf(max_battery, battery + PAD_CHARGE * d); w.inventory.deposit()
		if w.state == "playing": hull = minf(max_hull, hull + PAD_REPAIR * d)
	elif w.state == "playing":
		battery = maxf(0.0, battery - (0.12 + 0.5 * amt + 0.4 * absf(v) + (2.5 if beaming else 0.0)) * d)
	hum.pitch_scale = lerpf(hum.pitch_scale, (1.0 + 0.3 * amt + 0.2 * absf(v) + (0.35 if beaming else 0.0)) * (0.6 if battery <= 0 else 1.0), 4 * d)
	velocity += push; push = push.move_toward(Vector3.ZERO, 16.0 * d)
	if global_position.y > World.CAP - 2 and velocity.y > 0: velocity.y = 0  # height cap
	move_and_slide()
	if global_position.y > World.CAP: global_position.y = World.CAP
	var hp := Vector2(global_position.x, global_position.z)
	if hp.length() > World.EDGE:
		hp = hp.limit_length(World.EDGE); global_position.x = hp.x; global_position.z = hp.y
	# the drone always faces where you aim and leans into movement
	model.rotation.y = lerp_angle(model.rotation.y, pivot.global_rotation.y + PI, 10 * d)
	model.rotation.x = lerpf(model.rotation.x, -0.15 * i.y, 5 * d)
	model.rotation.z = lerpf(model.rotation.z, 0.12 * i.x, 5 * d)


# ---- cannon ----

func fire() -> void:
	if cooldown > 0: return
	if w.state != "playing" or battery <= 0: return
	battery = maxf(0.0, battery - SHOT_BATTERY)
	cooldown = SHOT_COOLDOWN; fire_anim.stop(); fire_anim.play("Fire")
	model.rotation.y = pivot.global_rotation.y + PI
	model.rotation.x = 0
	var cam := get_viewport().get_camera_3d()
	var o := cam.global_position; var f := -cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(o, o + f * 150); q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var aim: Vector3 = hit.position if hit else o + f * 150
	if w.touch:  # aim assist on phones: shots bend onto a target near the crosshair
		var tg := _near_crosshair(["target", "enemy"], ASSIST_ANGLE, 90.0)
		if tg: aim = tg.global_position
	var muzzle: Vector3 = model.find_child("Muzzle brake", true, false).global_position
	muzzle += model.global_basis.z * 0.3
	var b: Projectile = ProjectileScript.new()
	var vis: Node3D = model.find_child("Projectile", true, false).duplicate()
	vis.transform = Transform3D.IDENTITY.scaled(Vector3.ONE * 4.5); b.add_child(vis)
	for mi in vis.find_children("*", "MeshInstance3D", true, false):
		var om := StandardMaterial3D.new(); om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		om.albedo_color = Color(1, 0.55, 0.1) if "core" in mi.name else Color(1, 0.4, 0.05, 0.5)
		if not "core" in mi.name: om.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = om
	w.fx.sfx("shoot", null, -6)
	var dir := (aim - muzzle).normalized()
	b.vel = dir * SHOT_SPEED; b.shooter = get_rid()
	w.add_child(b); b.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP, true), muzzle)


## Phone aim assist, "sticky" style: it never turns the camera by itself. Looking slows down while the
## crosshair is over an enemy (FRICTION), shots bend onto a target near the crosshair, and the collector
## beam latches onto a tree, rock or scrap pile near it. AUTO-FIRE (an option) shoots while on an enemy.
const ASSIST_ANGLE := 9.0      # shots bend onto targets this close to the crosshair
const FRICTION_ANGLE := 5.0    # looking slows inside this
const FRICTION := 0.45         # look speed over a target
const BEAM_ASSIST := 8.0

## The nearest node in these groups within `deg` of the crosshair and `reach`, or null.
func _near_crosshair(groups: Array, deg: float, reach: float, lift := 0.0) -> Node3D:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return null
	var o := cam.global_position; var f := -cam.global_basis.z
	var best := cos(deg_to_rad(deg)); var pick: Node3D = null
	for g in groups:
		for t in get_tree().get_nodes_in_group(g):
			if not t is Node3D or t.is_queued_for_deletion(): continue
			var to: Vector3 = t.global_position + Vector3.UP * lift - o
			var dot := f.dot(to.normalized())
			if to.length() < reach and dot > best: best = dot; pick = t
	return pick


func _look_speed() -> float:
	var s: float = w.options.settings.get("look", 100.0) / 100.0 if w.options else 1.0
	if w.touch and _near_crosshair(["enemy", "target"], FRICTION_ANGLE, 90.0): s *= FRICTION
	return s


# ---- collector beam ----

## Hold on a tree or rock in range to break it down into resources. Returns true while the beam is on.
func _beam(d: float) -> bool:
	if not collecting or w.state != "playing" or battery <= 0: beam.hide(); return false
	var cam := get_viewport().get_camera_3d()
	var o := cam.global_position; var f := -cam.global_basis.z
	var reach := beam_range + 8.0
	var q := PhysicsRayQueryParameters3D.create(o, o + f * reach); q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if w.touch and not (hit and hit.collider.is_in_group("res")):  # latch onto a resource near the crosshair
		var r := _near_crosshair(["res"], BEAM_ASSIST, reach, 0.8)
		if r:
			q.to = o + (r.global_position + Vector3.UP * 0.8 - o).normalized() * reach
			var h2 := get_world_3d().direct_space_state.intersect_ray(q)
			if h2 and h2.collider.is_in_group("res"): hit = h2
	var src: Vector3 = model.global_position + Vector3.UP * 0.2
	var end: Vector3 = hit.position if hit else o + f * reach
	var ok: bool = not hit.is_empty() and hit.collider.is_in_group("res") and src.distance_to(end) <= beam_range
	if src.distance_to(end) > beam_range: end = src + (end - src).limit_length(beam_range)
	var dir := end - src; var ln := dir.length()
	if ln < 0.05: beam.hide(); return true
	var up := Vector3.UP if absf(dir.normalized().y) < 0.98 else Vector3.FORWARD
	beam.global_transform = Transform3D(Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, -PI / 2) * Basis.from_scale(Vector3(1, ln, 1)), src + dir / 2)
	beam_mat.albedo_color = Color(0.4, 1, 0.9, 0.55 + 0.25 * sin(Time.get_ticks_msec() * 0.03)) if ok else Color(1, 1, 1, 0.2)
	beam.show()
	if ok: w.collect(hit.collider, d * beam_speed, end)
	return true


# ---- input ----

func _unhandled_input(e: InputEvent) -> void:
	if w.state == "menu": return
	if e is InputEventScreenTouch: _touch(e); return
	if e is InputEventScreenDrag: _drag(e); return
	var cr: Crafting = w.craft
	var desktop := not w.touch
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var ms := 0.005 * _look_speed(); look_yaw -= e.relative.x * ms; look_pitch = clampf(look_pitch - e.relative.y * ms, -1.2, 0.5)
		pivot.rotation = Vector3(look_pitch, look_yaw, 0)
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and desktop:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if e.pressed: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif cr.placing != "":
			if e.pressed: cr.place()
		else: firing = e.pressed
	if e is InputEventMouseButton and cr.placing != "" and e.pressed:
		if e.button_index == MOUSE_BUTTON_RIGHT: cr.place(); return
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: cr.rotate_piece(1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1); return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and e.pressed and w.qbar.held() in Inventory.USABLE:
		w.inventory.use(w.qbar.held()); return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and desktop:
		collecting = e.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and cr.placing == ""
	if e.is_action_pressed("ui_cancel"): Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _touch(e: InputEventScreenTouch) -> void:
	if not e.pressed: _release(e.index); return
	var cr: Crafting = w.craft
	var vs := get_viewport().get_visible_rect().size
	var left: bool = e.position.x < vs.x / 2
	_release(e.index)
	e = e.duplicate() as InputEventScreenTouch; e.position = _snap_to_cluster(e.position, vs)
	if e.index != stick_id: slop[e.index] = 0.0
	for b in [craft_btn, scan_btn, collect_btn, up_btn, down_btn]:
		if _hit(b, e.position): _fx(b, true); held_btn[e.index] = b
	if not held_btn.has(e.index) and _on_fire_btn(e.position): _fx(fire_btn, true); held_btn[e.index] = fire_btn
	if _hit(craft_btn, e.position): cr.toggle(); return
	if _hit(scan_btn, e.position): w.scanner.scan(); return
	if w.qbar.tap(e.position): return
	if cr.placing != "" and _on_fire_btn(e.position): cr.rotate_piece(); return
	if _hit(collect_btn, e.position) and w.qbar.use(): return
	if _on_fire_btn(e.position): fire_id = e.index; firing = true; return
	if _hit(collect_btn, e.position): collect_id = e.index; collecting = true; return
	if _hit(up_btn, e.position): up_id = e.index; return
	if _hit(down_btn, e.position): down_id = e.index; return
	if left:
		stick_id = e.index; stick_origin = e.position
		_place(stick_base, e.position); _place(stick_knob, e.position)
		stick_base.show(); stick_knob.show()
	else: look_id = e.index


func _drag(e: InputEventScreenDrag) -> void:
	if e.index == stick_id:
		var off: Vector2 = e.position - stick_origin
		if off.length() > 70: stick_origin = e.position - off.limit_length(70); _place(stick_base, stick_origin)
		var v: Vector2 = (e.position - stick_origin).limit_length(70)
		stick_vec = v / 70 if v.length() > 8 else Vector2.ZERO
		_place(stick_knob, stick_origin + v)
	elif e.index == look_id or e.index == fire_id or e.index == collect_id:  # aim while holding FIRE or COLLECT too
		if e.index != look_id and slop.get(e.index, 99.0) < BTN_SLOP:  # ignore a small thumb roll on a button
			slop[e.index] += e.relative.length(); return
		var r: Vector2 = e.relative.limit_length(60) / get_viewport().get_visible_rect().size.y * 2.4 * _look_speed()
		if e.index != look_id: r *= BTN_AIM
		look_yaw -= r.x; look_pitch = clampf(look_pitch - r.y, -1.2, 0.5)


func _release(i: int) -> void:
	slop.erase(i)
	if held_btn.has(i): _fx(held_btn[i], false); held_btn.erase(i)
	if i == stick_id: stick_id = -1; stick_vec = Vector2.ZERO; stick_base.hide(); stick_knob.hide()
	if i == look_id: look_id = -1
	if i == fire_id: fire_id = -1; firing = false
	if i == up_id: up_id = -1
	if i == collect_id: collect_id = -1; collecting = false
	if i == down_id: down_id = -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		for i in [stick_id, look_id, fire_id, up_id, down_id, collect_id]: _release(i)


# ---- touch UI ----

func _build_touch_ui() -> void:
	var cl := CanvasLayer.new(); add_child(cl); touch_layer = cl
	stick_base = _circle(70, Color(1, 1, 1, 0.15)); stick_knob = _circle(32, Color(1, 1, 1, 0.4))
	cl.add_child(stick_base); cl.add_child(stick_knob); stick_base.hide(); stick_knob.hide()
	if not w.touch: return
	fire_btn = _circle(45, Color(1, 0.4, 0.2, 0.35)); cl.add_child(fire_btn); fire_lbl = _label(fire_btn, "FIRE")
	craft_btn = _circle(38, Color(0.95, 0.6, 0.25, 0.4)); cl.add_child(craft_btn); _label(craft_btn, "BAG")
	scan_btn = _btn(cl, 30, "SCAN"); scan_btn.get_child(0).add_theme_font_size_override("font_size", 15)
	up_btn = _arrow_btn(cl, true); down_btn = _arrow_btn(cl, false)
	collect_btn = _circle(42, Color(0.3, 0.9, 1, 0.35)); cl.add_child(collect_btn); collect_lbl = _label(collect_btn, "COLLECT")


func _layout_touch_ui() -> void:
	var vs := get_viewport().get_visible_rect().size
	# one tight cluster in the corner (see CLUSTER)
	_place(fire_btn, vs - Vector2(80, 80))
	_place(collect_btn, vs - Vector2(80, 190))
	_place(craft_btn, Vector2(70, 150)); _place(scan_btn, Vector2(70, 240))
	_place(up_btn, vs - Vector2(185, 145)); _place(down_btn, vs - Vector2(185, 55))


func _circle(r: float, c: Color) -> Control:
	var p := Panel.new(); var sb := StyleBoxFlat.new(); sb.bg_color = c
	sb.set_corner_radius_all(int(r)); p.add_theme_stylebox_override("panel", sb)
	p.size = Vector2(r, r) * 2; p.pivot_offset = p.size / 2; p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _label(b: Control, t: String) -> Label:
	var l := Label.new(); l.text = t; l.size = b.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(l); return l


func _btn(cl: CanvasLayer, r: float, t: String) -> Control:
	var b := _circle(r, Color(1, 1, 1, 0.25)); cl.add_child(b)
	_label(b, t).add_theme_font_size_override("font_size", 26)
	return b


## A round button with a drawn triangle (the web build's font has no ▲ ▼ glyphs).
func _arrow_btn(cl: CanvasLayer, up: bool) -> Control:
	var b := _circle(34, Color(1, 1, 1, 0.25)); cl.add_child(b)
	var tri := Polygon2D.new(); var c := b.size / 2; var s := 1.0 if up else -1.0
	tri.polygon = PackedVector2Array([c + Vector2(0, -13 * s), c + Vector2(13, 9 * s), c + Vector2(-13, 9 * s)])
	tri.color = Color(1, 1, 1, 0.9); b.add_child(tri)
	return b


func _place(ctrl: Control, at: Vector2) -> void: ctrl.position = at - ctrl.size / 2


func _hit(b: Control, p: Vector2) -> bool:
	return b != null and p.distance_to(b.position + b.size / 2) < b.size.x / 2 + 12


## A touch in the bottom-right button corner that misses every button goes to the nearest one,
## so a near miss never turns the camera instead.
func _snap_to_cluster(p: Vector2, vs: Vector2) -> Vector2:
	if fire_btn == null or p.x < vs.x - CLUSTER.x or p.y < vs.y - CLUSTER.y: return p
	var best := p; var bd := INF
	for b in [fire_btn, collect_btn, up_btn, down_btn]:
		var c: Vector2 = b.position + b.size / 2
		if _hit(b, p) or (b == fire_btn and _on_fire_btn(p)): return p
		if p.distance_to(c) < bd: bd = p.distance_to(c); best = c
	return best


func _on_fire_btn(p: Vector2) -> bool:
	return fire_btn != null and p.distance_to(fire_btn.position + fire_btn.size / 2) < 60


## Touch buttons squash and brighten with a short buzz when pressed, and spring back on release.
func _fx(b: Control, down: bool) -> void:
	var tw := b.create_tween().set_parallel()
	tw.tween_property(b, "scale", Vector2.ONE * (0.86 if down else 1.0), 0.07 if down else 0.25).set_trans(Tween.TRANS_QUAD if down else Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "modulate", Color(1.5, 1.5, 1.5) if down else Color.WHITE, 0.07 if down else 0.25)
	if down: UiKit.buzz()


## Pops a touch button's label when its name changes (e.g. COLLECT -> PLACE).
func _relabel(l: Label, t: String) -> void:
	if l.text == t: return
	l.text = t; l.pivot_offset = l.size / 2; l.scale = Vector2.ONE * 1.35
	l.create_tween().tween_property(l, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
