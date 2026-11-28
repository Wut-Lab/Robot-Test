class_name WalkingTurret
extends Enemy
## Walking Turret: a little tripod drone that scuttles sideways like a crab while its turret tracks you.
## Weak, slow cannon. 3 hits. Drops 1-2 ore.

const HUNT_RANGE := 30.0
const KEEP_AWAY := 13.0
const FIRE_RANGE := 24.0
const BOLT_DAMAGE := 4.0

var cd := 3.0
var goal := Vector3.ZERO
var head: Node3D
var gun: Node3D
var gun_rest := Vector3.ZERO
var legs := []    # the three leg pivots
var dirs := []    # each leg's outward direction (model space)
var stride := 0.0
var foot_up := [false, false, false]  # for footstep sounds: a clank as each foot comes down
var strafe := 1.0


func _init() -> void:
	kind = "crab"; label = "WALKING TURRET"; hp = 3.0
	loot_id = "ore"; loot_min = 1; loot_max = 2; glow_color = Color(1, 0.15, 0.05)


func _setup() -> void:
	strafe = [-1.0, 1.0].pick_random()
	probe.radius = 1.0; probe_offset = Vector3(0, 0.9, 0)  # body plus most of the leg spread
	head = model.find_child("Head"); gun = model.find_child("Gun"); gun.reparent(head); gun_rest = gun.position
	for i in 3:
		var l: Node3D = model.find_child("Leg%d" % i, true, false); legs.append(l)
		dirs.append(Vector3(l.position.x, 0, l.position.z).normalized())
	goal = wander_goal(18)


func _think(d: float) -> void:
	var tg := pick_target(self, w)
	var to: Vector3 = tg[0].global_position - global_position
	var flat := Vector3(to.x, 0, to.z)
	var vel := Vector3.ZERO
	var hunting := flat.length() < HUNT_RANGE
	if hunting:
		# keep about 13 m away and shuffle sideways, crab style, switching direction every 5 s
		var n := flat.normalized()
		vel = n * clampf(flat.length() - KEEP_AWAY, -1.0, 1.0) * 1.6 + n.cross(Vector3.UP) * strafe * 1.8
		if fmod(t, 5.0) < d: strafe = -strafe
		cd -= d
		if cd <= 0 and flat.length() < FIRE_RANGE:
			cd = randf_range(2.8, 3.8); _fire(tg[1])
	else:
		var gf := Vector3(goal.x - global_position.x, 0, goal.z - global_position.z)
		if gf.length() < 1.5: goal = wander_goal(18)
		vel = gf.normalized() * 2.0
	var speed := vel.length()
	var way := steer(vel, d)
	if way == Vector3.ZERO and not hunting: goal = wander_goal(18)  # boxed in: pick somewhere else
	vel = way * speed
	global_position += vel * d
	push_out(d)
	global_position.y = w.terrain.height(global_position.x, global_position.z)
	# the body slowly turns the way it walks; the turret turns and tilts toward the target
	if not hunting and vel.length() > 0.1: model.rotation.y = lerp_angle(model.rotation.y, atan2(vel.x, vel.z), 2.0 * d)
	var aim: Vector3 = tg[1] - gun.global_position
	var yaw := atan2(aim.x, aim.z) - model.rotation.y if hunting else 0.0
	var pitch := -atan2(aim.y, Vector2(aim.x, aim.z).length()) if hunting else 0.0
	head.rotation.y = lerp_angle(head.rotation.y, yaw, 5.0 * d)
	gun.rotation.x = lerp_angle(gun.rotation.x, clampf(pitch, -1.1, 0.3), 4.0 * d)
	_legs(d, vel.length())


## Three legs step in turn (120° apart); each lifts and swings at its hip.
func _legs(d: float, speed: float) -> void:
	stride += d * (2.0 + speed * 3.0)
	var amt := clampf(speed / 2.0, 0.0, 1.0)
	for i in 3:
		var ph := stride + i * TAU / 3.0
		var lift := maxf(0.0, sin(ph)) * 0.35 * amt
		var swing := cos(ph) * 0.3 * amt
		var axis: Vector3 = dirs[i].cross(Vector3.UP).normalized()
		legs[i].transform.basis = Basis(Vector3.UP, swing) * Basis(axis, lift)
		var up := sin(ph) > 0.0
		if foot_up[i] and not up and amt > 0.3: w.fx.sfx("clank", global_position, -16 + randf() * 3)
		foot_up[i] = up
	model.position.y = 0.04 * absf(sin(stride * 1.5)) * amt
	model.rotation.z = sin(stride) * 0.04 * amt


func _fire(at: Vector3) -> void:
	var muzzle: Vector3 = gun.global_position + gun.global_basis.z * 0.8
	w.combat.bolt(muzzle, at - muzzle, 16.0, BOLT_DAMAGE, true, get_rid(), Color(1, 0.6, 0.1))
	w.fx.sfx("shoot", muzzle, -14)
	var tw := create_tween()  # recoil, always back to the rest position
	tw.tween_property(gun, "position", gun_rest - gun.basis.z * 0.12, 0.05); tw.tween_property(gun, "position", gun_rest, 0.25)
