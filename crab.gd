extends CharacterBody3D
# Walking Turret: a little tripod drone that scuttles sideways like a crab while its turret tracks you.
# Weak, slow cannon. 3 hits. Drops 1-2 ore, and sometimes a Battery Pack.
const label := "WALKING TURRET"
var kind := "crab"
var hp := 3.0
var cd := 3.0
var t := 0.0
var goal := Vector3.ZERO
var model: Node3D
var head: Node3D
var gun: Node3D
var legs := []
var dirs := []    # each leg's outward direction (model space)
var stride := 0.0
var strafe := 1.0
var s0 := Vector3.ONE
@onready var w = get_parent()

func _ready():
	add_to_group("enemy"); model = $Model; s0 = model.scale; t = randf() * 10.0; strafe = [-1.0, 1.0].pick_random()
	load("res://enemy.gd").skin(model, Color(1, 0.15, 0.05))
	head = model.find_child("Head"); gun = model.find_child("Gun"); gun.reparent(head)
	for i in 3:
		var l: Node3D = model.find_child("Leg%d" % i, true, false); legs.append(l)
		dirs.append(Vector3(l.position.x, 0, l.position.z).normalized())
	_pick()

func _pick(): goal = global_position + Vector3(randf_range(-18, 18), 0, randf_range(-18, 18))

func _physics_process(d):
	if w.state != "playing": return
	t += d
	var tg: Array = load("res://enemy.gd").pick_target(self, w)
	var to: Vector3 = tg[0].global_position - global_position
	var flat := Vector3(to.x, 0, to.z)
	var vel := Vector3.ZERO
	var hunting := flat.length() < 30.0
	if hunting:
		# keep about 13 m away and shuffle sideways, crab style
		var n := flat.normalized()
		vel = n * clampf(flat.length() - 13.0, -1.0, 1.0) * 1.6 + n.cross(Vector3.UP) * strafe * 1.8
		if fmod(t, 5.0) < d: strafe = -strafe
		cd -= d
		if cd <= 0 and flat.length() < 24.0:
			cd = randf_range(2.8, 3.8); _fire(tg[1])
	else:
		var gf := Vector3(goal.x - global_position.x, 0, goal.z - global_position.z)
		if gf.length() < 1.5: _pick()
		vel = gf.normalized() * 2.0
	global_position += vel * d
	global_position.y = w.height(global_position.x, global_position.z)
	# body slowly turns toward the way it walks; the turret turns toward the target
	if not hunting and vel.length() > 0.1: model.rotation.y = lerp_angle(model.rotation.y, atan2(vel.x, vel.z), 2.0 * d)
	var aim: Vector3 = tg[1] - gun.global_position
	var yaw := atan2(aim.x, aim.z) - model.rotation.y if hunting else 0.0
	var pitch := -atan2(aim.y, Vector2(aim.x, aim.z).length()) if hunting else 0.0
	head.rotation.y = lerp_angle(head.rotation.y, yaw, 5.0 * d)
	gun.rotation.x = lerp_angle(gun.rotation.x, clampf(pitch, -1.1, 0.3), 4.0 * d)
	_legs(d, vel.length())

func _legs(d: float, speed: float):
	stride += d * (2.0 + speed * 3.0)
	var amt := clampf(speed / 2.0, 0.0, 1.0)
	for i in 3:
		var ph := stride + i * TAU / 3.0
		var lift := maxf(0.0, sin(ph)) * 0.35 * amt
		var swing := cos(ph) * 0.3 * amt
		var axis: Vector3 = dirs[i].cross(Vector3.UP).normalized()
		legs[i].transform.basis = Basis(Vector3.UP, swing) * Basis(axis, lift)
	model.position.y = 0.04 * absf(sin(stride * 1.5)) * amt
	model.rotation.z = sin(stride) * 0.04 * amt

func _fire(at: Vector3):
	var muzzle: Vector3 = gun.global_position + gun.global_basis.z * 0.8
	w.shoot(muzzle, at - muzzle, 16.0, 4.0, true, get_rid(), Color(1, 0.6, 0.1))
	w.sfx("shoot", muzzle, -14)
	var tw := create_tween(); var z := gun.position
	tw.tween_property(gun, "position", z - gun.basis.z * 0.12, 0.05); tw.tween_property(gun, "position", z, 0.25)

func hurt(n: float):
	hp -= n
	model.scale = s0 * 1.15; create_tween().tween_property(model, "scale", s0, 0.2)
	if hp <= 0:
		w.boom(global_position + Vector3.UP, 1.3); w.sfx("boom", global_position)
		w.enemy_loot(global_position + Vector3.UP, "ore", randi_range(1, 2)); queue_free()
