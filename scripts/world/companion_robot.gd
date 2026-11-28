class_name CompanionRobot
extends CharacterBody3D
## A friendly wandering robot. The leader picks spots to walk to; a follower walks at its side.
## Now and then the pair stops and holds hands, and they turn their heads to watch the drone.
const SIZE := 2.25
const WATCH_RADIUS := 15.0
var leader: CompanionRobot = null
var follower: CompanionRobot = null
var arm_name := ""
var arm_sign := 1.0
var holding := false
var at_slot := false
var far := false
var anim: AnimationPlayer
var arm: Node3D
var head: Node3D
var look := Vector2.ZERO  # smoothed head yaw/pitch toward the player
var arm_rest := Vector3.ZERO
var goal := Vector3.ZERO
var wait := 0.0
var hold_t := 0.0
var feet := []  # [mesh, local bottom point] per leg
var lift := 0.0
var stance := -1
var step_t := 0.0
var rng := RandomNumberGenerator.new()
@onready var model: Node3D = $Model
func _ready():
	rng.randomize()
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	var a: String = anim.get_animation_list()[0]
	anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	anim.play(a); anim.seek(0, true); anim.pause()
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	head = model.find_child("Head", true, false)
	arm = model.find_child(arm_name, true, false)
	if arm: arm_rest = arm.rotation
	for leg in model.find_children("*leg*", "Node3D", true, false):
		if leg.get_parent().name.contains("leg"): continue
		var best = null
		for mi in leg.find_children("*", "MeshInstance3D", true, false):
			var bb: AABB = mi.get_aabb()
			var p: Vector3 = bb.get_center(); p.y = bb.position.y
			var wp: Vector3 = mi.global_transform * p
			if best == null or wp.y < best[2]: best = [mi, mi.global_transform.affine_inverse() * wp, wp.y]
		if best: feet.append([best[0], best[1]])
	_pick()
func _pick():
	var a := rng.randf() * TAU; var r := rng.randf_range(3, 25)
	goal = Vector3(cos(a) * r, 0, sin(a) * r)
func _face(yaw: float, d: float): model.rotation.y = lerp_angle(model.rotation.y, yaw, 5 * d)
func _walk(dir: Vector3, speed: float, d: float):
	velocity.x = dir.x * speed; velocity.z = dir.z * speed
	_face(atan2(dir.x, dir.z), d)
func _physics_process(d):
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20 * d
	velocity.x = 0; velocity.z = 0
	if leader: _follow(d)
	else: _lead(d)
	move_and_slide()
	if head: head.rotation.y -= look.x; head.rotation.x += look.y  # undo last frame's offset
	_pose()
	if anim.is_playing(): anim.advance(d)
	_watch(d)
	_ground(d)
func _ground(d):
	# rest the planted foot on the terrain under it, and play a step when it changes
	if feet.is_empty(): return
	var w: World = get_parent()
	var need := -INF; var who := 0
	for i in feet.size():
		var f: Vector3 = feet[i][0].global_transform * feet[i][1]
		var g: float = w.terrain.height(f.x, f.z) - (f.y - lift)
		if g > need: need = g; who = i
	lift = lerp(lift, need, min(1.0, 12 * d))
	model.position.y = lift
	step_t -= d
	if _moving() and who != stance and step_t <= 0: step_t = 0.25; w.fx.sfx("step", global_position, -12)
	stance = who
func _lead(d):
	var to := goal - global_position; to.y = 0
	if holding:
		if follower.at_slot: hold_t -= d
		if hold_t <= 0: holding = false; follower.holding = false; _pick()
	elif wait > 0:
		wait -= d
		if wait <= 0: _pick()
	elif to.length() < 0.5:
		if follower and rng.randf() < 0.5:
			holding = true; follower.holding = true; hold_t = rng.randf_range(4, 7)
		else: wait = rng.randf_range(1, 3)
	else:
		# don't outrun the follower
		var slow: float = 0.5 if follower and follower.far else 1.0
		_walk(to.normalized(), 1.6 * SIZE * slow, d)
		if is_on_wall(): _pick()
func _follow(d):
	var side: Vector3 = leader.model.global_basis.orthonormalized() * Vector3(-0.9 * SIZE, 0, 0)
	var to: Vector3 = leader.global_position + side - global_position; to.y = 0
	at_slot = to.length() < 0.2 * SIZE; far = to.length() > 0.6 * SIZE
	if to.length() > 0.12 * SIZE: _walk(to.normalized(), min(2.6 * SIZE, to.length() * 5.0), d)
	else: _face(leader.model.rotation.y, d)
func _moving() -> bool: return Vector2(velocity.x, velocity.z).length() > 0.1
func _pose():
	var both: bool = holding and (at_slot if leader else follower.at_slot)
	if both and not _moving():
		if anim.is_playing(): anim.seek(0, true); anim.pause()
		if arm: arm.rotation = arm.rotation.lerp(Vector3(0, 0, arm_sign * 0.3), 0.15)
	elif _moving():
		if not anim.is_playing(): anim.play()
	else:
		if anim.is_playing(): anim.seek(0, true); anim.pause()
		if arm: arm.rotation = arm.rotation.lerp(arm_rest, 0.15)
func _watch(d):
	# turn the head toward the player when they're close
	if not head: return
	var want := Vector2.ZERO
	var pl: Node3D = get_parent().get_node_or_null("Player")
	if pl and pl.global_position.distance_to(global_position) < WATCH_RADIUS:
		var hp: Vector3 = head.global_position
		var loc: Vector3 = model.global_transform.affine_inverse() * pl.global_position - model.global_transform.affine_inverse() * hp
		var yaw := atan2(loc.x, loc.z)
		if abs(yaw) < 2.0:
			want = Vector2(clamp(yaw, -1.3, 1.3), clamp(atan2(loc.y, Vector2(loc.x, loc.z).length()), -0.5, 0.6))
	look = look.lerp(want, min(1.0, 4 * d))
	head.rotation.y += look.x
	head.rotation.x -= look.y
