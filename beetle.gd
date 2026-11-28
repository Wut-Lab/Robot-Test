extends CharacterBody3D
# Rock Roller: a mechanical dung beetle. It walks backwards pushing its boulder with its hind legs.
# When you come close it turns its back on you and kicks rocks off the boulder in an arc. 4 hits.
# Drops 2-3 stone, and sometimes a Battery Pack.
const label := "ROCK ROLLER"
const BALL_R := 0.62
var kind := "beetle"
var hp := 4.0
var cd := 2.0
var t := 0.0
var goal := Vector3.ZERO
var model: Node3D
var ball: Node3D
var legs := []   # [node, outward dir, phase]
var hind := []
var stride := 0.0
var wind := 0.0  # 0..1 while winding up a kick
var kicking := false
var s0 := Vector3.ONE
@onready var w = get_parent()

func _ready():
	add_to_group("enemy"); model = $Model; s0 = model.scale; t = randf() * 10.0
	load("res://enemy.gd").skin(model, Color(1, 0.55, 0.05))
	ball = model.get_node("Boulder")
	for n in ["LegFL", "LegMR", "LegFR", "LegML"]:
		var l: Node3D = model.find_child(n)
		legs.append([l, Vector3(signf(l.position.x), 0, 0), 0.0 if n in ["LegFL", "LegMR"] else PI])
	hind = [model.find_child("HindL"), model.find_child("HindR")]
	_pick()

func _pick(): goal = global_position + Vector3(randf_range(-20, 20), 0, randf_range(-20, 20))

func _physics_process(d):
	if w.state != "playing": return
	t += d; cd -= d
	var tg: Array = load("res://enemy.gd").pick_target(self, w)
	var to: Vector3 = tg[0].global_position - global_position
	var flat := Vector3(to.x, 0, to.z)
	var move := Vector3.ZERO   # world direction it walks in (always backwards, ball first)
	var face := 0.0
	if flat.length() < 28.0:
		face = atan2(-flat.x, -flat.z)   # back (and boulder) toward the target
		if flat.length() > 17.0 and not kicking: move = flat.normalized() * 1.2
		if cd <= 0 and not kicking and absf(angle_difference(rotation.y, face)) < 0.25: _kick(tg)
	else:
		var gf := Vector3(goal.x - global_position.x, 0, goal.z - global_position.z)
		if gf.length() < 1.5: _pick()
		move = gf.normalized() * 1.6; face = atan2(-move.x, -move.z)
	rotation.y = lerp_angle(rotation.y, face, 2.5 * d)
	var step: Vector3 = move * d
	global_position += step
	global_position.y = w.height(global_position.x, global_position.z)
	# the boulder rolls with the distance travelled; turning in place spins it a little too
	ball.rotate_x(-step.length() / (BALL_R * s0.x))
	_legs(d, move.length())

func _legs(d: float, speed: float):
	stride += d * (2.5 + speed * 4.0)
	var amt := clampf(speed / 1.2, 0.25, 1.0)
	for l in legs:
		var ph: float = stride + l[2]
		var lift := maxf(0.0, sin(ph)) * 0.3 * amt
		var swing := cos(ph) * 0.35 * amt
		var axis: Vector3 = l[1].cross(Vector3.UP)
		l[0].transform.basis = Basis(Vector3.UP, swing * l[1].x) * Basis(axis, lift)
	# hind legs shove the ball in turn, or rear back before a kick
	for i in 2:
		var push := sin(stride + i * PI) * 0.12 * amt
		hind[i].transform.basis = Basis(Vector3.RIGHT, push + wind * 0.7)
	model.position.y = 0.03 * absf(sin(stride)) * amt
	model.rotation.x = -wind * 0.18

func _kick(tg: Array):
	kicking = true; cd = randf_range(3.5, 4.5)
	var tw := create_tween()
	tw.tween_property(self, "wind", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		var from: Vector3 = ball.global_position + Vector3.UP * BALL_R * s0.x
		var aim: Vector3 = tg[1]
		if tg[0].get("velocity") != null: aim += tg[0].velocity * 0.6   # lead a moving drone a little
		w.throw_rock(from, aim, get_rid())
		w.sfx("mine", from, -4))
	tw.tween_property(self, "wind", -0.4, 0.08)
	tw.tween_property(self, "wind", 0.0, 0.4).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): kicking = false)

func hurt(n: float):
	hp -= n
	model.scale = s0 * 1.12; create_tween().tween_property(model, "scale", s0, 0.2)
	if hp <= 0:
		w.boom(global_position + Vector3.UP, 1.4); w.sfx("boom", global_position)
		w.enemy_loot(global_position + Vector3.UP, "stone", randi_range(2, 3)); queue_free()
