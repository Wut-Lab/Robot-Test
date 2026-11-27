extends CharacterBody3D
const SPEED := 4.0
var anim: AnimationPlayer
@onready var model: Node3D = $Model
@onready var pivot: Node3D = $Pivot
func _ready():
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	anim.get_animation(anim.get_animation_list()[0]).loop_mode = Animation.LOOP_LINEAR
	if not DisplayServer.is_touchscreen_available(): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var cl := CanvasLayer.new(); add_child(cl)
	stick_base = _circle(70, Color(1,1,1,0.15)); stick_knob = _circle(32, Color(1,1,1,0.4))
	cl.add_child(stick_base); cl.add_child(stick_knob); stick_base.hide(); stick_knob.hide()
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
func _place(ctrl: Control, at: Vector2): ctrl.position = at - ctrl.size / 2
func _unhandled_input(e):
	if e is InputEventScreenTouch:
		var left: bool = e.position.x < get_viewport().get_visible_rect().size.x / 2
		if e.pressed:
			if left and stick_id == -1:
				stick_id = e.index; stick_origin = e.position
				_place(stick_base, e.position); _place(stick_knob, e.position)
				stick_base.show(); stick_knob.show()
			elif not left and look_id == -1: look_id = e.index
		else:
			if e.index == stick_id: stick_id = -1; stick_vec = Vector2.ZERO; stick_base.hide(); stick_knob.hide()
			if e.index == look_id: look_id = -1
		return
	if e is InputEventScreenDrag:
		if e.index == stick_id:
			var v: Vector2 = (e.position - stick_origin).limit_length(70)
			stick_vec = v / 70; _place(stick_knob, stick_origin + v)
		elif e.index == look_id:
			pivot.rotation.y -= e.relative.x * 0.008
			pivot.rotation.x = clamp(pivot.rotation.x - e.relative.y * 0.008, -1.2, 0.3)
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		pivot.rotation.y -= e.relative.x * 0.005
		pivot.rotation.x = clamp(pivot.rotation.x - e.relative.y * 0.005, -1.2, 0.3)
	if e.is_action_pressed("ui_cancel"): Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
func _physics_process(d):
	var i := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	if stick_vec != Vector2.ZERO: i = stick_vec
	var amt: float = min(i.length(), 1.0)
	var dir := (pivot.global_basis * Vector3(i.x, 0, i.y))
	dir.y = 0; dir = dir.normalized()
	velocity.x = dir.x * SPEED * amt; velocity.z = dir.z * SPEED * amt
	if anim: anim.speed_scale = max(amt, 0.3)
	if not is_on_floor(): velocity.y -= 20 * d
	move_and_slide()
	if dir: 
		model.rotation.y = lerp_angle(model.rotation.y, atan2(dir.x, dir.z), 10 * d)
		if not anim.is_playing(): anim.play(anim.get_animation_list()[0])
	else: anim.pause()
