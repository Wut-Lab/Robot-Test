class_name RockRoller
extends Enemy
## Rock Roller: a mechanical dung beetle. It walks backwards pushing its boulder with its hind legs.
## Within range it turns its back on you and kicks rocks off the boulder in an arc. 4 hits.
## Drops 2-3 stone.

const BALL_R := 0.62        # boulder radius in model units
const HUNT_RANGE := 28.0
const APPROACH_RANGE := 17.0

var cd := 2.0
var goal := Vector3.ZERO
var ball: Node3D
var legs := []   # [pivot, outward dir, phase] for the four walking legs
var hind := []   # the two hind legs that push the boulder
var stride := 0.0
var wind := 0.0  # 0..1 while winding up a kick
var kicking := false
var foot_up := [false, false, false, false]
var rumble: AudioStreamPlayer3D  # the boulder grinding along as it rolls


func _init() -> void:
	kind = "beetle"; label = "ROCK ROLLER"; hp = 4.0
	loot_id = "stone"; loot_min = 2; loot_max = 3; glow_color = Color(1, 0.55, 0.05); boom_size = 1.4


func _setup() -> void:
	ball = model.get_node("Boulder")
	probe.radius = 0.85; probe_offset = Vector3(0, 0.8, -1.88)  # it walks backwards, boulder first
	for n in ["LegFL", "LegMR", "LegFR", "LegML"]:  # two alternating pairs
		var l: Node3D = model.find_child(n)
		legs.append([l, Vector3(signf(l.position.x), 0, 0), 0.0 if n in ["LegFL", "LegMR"] else PI])
	hind = [model.find_child("HindL"), model.find_child("HindR")]
	goal = wander_goal(20)


func _think(d: float) -> void:
	cd -= d
	var tg := pick_target(self, w)
	var to: Vector3 = tg[0].global_position - global_position
	var flat := Vector3(to.x, 0, to.z)
	var move := Vector3.ZERO   # world direction it walks in (always backwards, boulder first)
	var face := 0.0
	if flat.length() < HUNT_RANGE:
		face = atan2(-flat.x, -flat.z)   # back (and boulder) toward the target
		if flat.length() > APPROACH_RANGE and not kicking: move = flat.normalized() * 1.2
		if cd <= 0 and not kicking and absf(angle_difference(rotation.y, face)) < 0.25: _kick(tg)
	else:
		var gf := Vector3(goal.x - global_position.x, 0, goal.z - global_position.z)
		if gf.length() < 1.5: goal = wander_goal(20)
		move = gf.normalized() * 1.6; face = atan2(-move.x, -move.z)
	var speed := move.length()
	if speed > 0.0:
		var way := steer(move, d)
		if way == Vector3.ZERO and flat.length() >= HUNT_RANGE: goal = wander_goal(20)  # boxed in
		move = way * speed
		if speed > 0.0 and move != Vector3.ZERO and flat.length() >= HUNT_RANGE: face = atan2(-move.x, -move.z)
	rotation.y = lerp_angle(rotation.y, face, 2.5 * d)
	var step: Vector3 = move * d
	global_position += step
	push_out(d)
	global_position.y = w.terrain.height(global_position.x, global_position.z)
	ball.rotate_x(-step.length() / (BALL_R * base_scale.x))  # the boulder rolls with the distance walked
	_legs(d, move.length())


func _legs(d: float, speed: float) -> void:
	stride += d * (2.5 + speed * 4.0)
	var amt := clampf(speed / 1.2, 0.25, 1.0)
	for l in legs:
		var ph: float = stride + l[2]
		var lift := maxf(0.0, sin(ph)) * 0.3 * amt
		var swing := cos(ph) * 0.35 * amt
		var axis: Vector3 = l[1].cross(Vector3.UP)
		l[0].transform.basis = Basis(Vector3.UP, swing * l[1].x) * Basis(axis, lift)
		var k := legs.find(l); var up := sin(ph) > 0.0
		if foot_up[k] and not up and amt > 0.5 and k % 2 == 0: w.fx.sfx("skitter", global_position, -18 + randf() * 3)
		foot_up[k] = up
	if rumble == null: rumble = w.fx.loop("roll", ball, -60.0, 30.0)
	rumble.volume_db = lerpf(rumble.volume_db, linear_to_db(maxf(0.001, clampf(speed / 1.5, 0.0, 1.0))) - 12.0, 0.1)
	rumble.pitch_scale = 0.8 + 0.4 * clampf(speed / 1.5, 0.0, 1.0)
	# hind legs shove the ball in turn, or rear back before a kick
	for i in 2:
		var push := sin(stride + i * PI) * 0.12 * amt
		hind[i].transform.basis = Basis(Vector3.RIGHT, push + wind * 0.7)
	model.position.y = 0.03 * absf(sin(stride)) * amt
	model.rotation.x = -wind * 0.18


## Wind up (hind legs rear), kick a rock off the boulder at the target, then settle.
func _kick(tg: Array) -> void:
	kicking = true; cd = randf_range(3.5, 4.5)
	var tw := create_tween()
	tw.tween_property(self, "wind", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		var aim: Vector3 = tg[1]
		if is_instance_valid(tg[0]):  # the target (e.g. a turret) may have been destroyed meanwhile
			aim = tg[0].global_position + (Vector3.UP * 0.8 if tg[0] == w.player else Vector3.UP * 1.3)
			if tg[0] == w.player: aim += w.player.velocity * 0.6  # lead a moving drone a little
		var from: Vector3 = ball.global_position + Vector3.UP * BALL_R * base_scale.x
		w.combat.rock(from, aim, get_rid())
		w.fx.sfx("mine", from, -4))
	tw.tween_property(self, "wind", -0.4, 0.08)
	tw.tween_property(self, "wind", 0.0, 0.4).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): kicking = false)
