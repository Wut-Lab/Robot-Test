class_name ScrapDragon
extends Enemy
## The Scrap Dragon: a rare, powerful flyer built from junk. Every 8-12 minutes it sweeps past the drone:
## it roars, spits one scrap blast on the way in and beats its wings as it goes by (a gust that shoves
## the drone back), then flies off. Leave it alone and that's all. Shoot it and it turns to fight,
## circling, blasting and diving, until it is destroyed or loses interest (LOSE_INTEREST seconds
## without a hit, or the drone stays far away). 25 hits. Drops a big haul and a Dragon Core.

const SCALE := 1.4
const SPEED := 15.0
const PASS_LEN := 95.0        # the pass starts this far before the drone and ends as far beyond
const BLAST_SHARDS := 7
const BLAST_DAMAGE := 4.0     # per shard
const GUST_RANGE := 13.0
const GUST_PUSH := 15.0
const GUST_DAMAGE := 3.0
const CIRCLE_R := 17.0
const LOSE_INTEREST := 20.0
const MAX_HP := 25.0

var mode := "pass"            # pass: the flyby; fight: engaged; leave: flying off for good
var dir := Vector3.FORWARD    # flyby heading
var anchor := Vector3.ZERO    # the point the flyby passes beside (follows the drone until it is close)
var side := 1.0
var s := -PASS_LEN            # distance along the flyby line
var roared := false
var blasted := false
var gusted := false
var calm := 0.0               # seconds since it was last hit
var cd := 2.5                 # until the next attack in a fight
var ang := 0.0                # circling angle around the drone
var dive := 0.0               # > 0 while diving in for a wing beat
var leave_t := 0.0
var vel := Vector3.ZERO

# animation
var phase := 0.0              # wing flap phase
var flap_amp := 0.35
var flap_rate := 1.4          # flaps per second
var beat := 0.0               # 1 -> 0 over a wing beat
var jaw_open := 0.0
var p := {}                   # parts by name


func _init() -> void:
	kind = "dragon"; label = "SCRAP DRAGON"; hp = MAX_HP
	glow_color = Color(1, 0.42, 0.08); boom_size = 3.0


func _setup() -> void:
	for n in ["Body", "Head", "Jaw", "WingL", "WingR", "WingTipL", "WingTipR", "Tail1", "Tail2", "Tail3", "Stinger"]:
		p[n] = model.find_child(n, true, false)
	# the merged parts come out flat: rebuild the joints so the jaw follows the head, wing tips the wings
	# and the tail its segments
	for pair in [["Jaw", "Head"], ["WingTipL", "WingL"], ["WingTipR", "WingR"], ["Tail2", "Tail1"], ["Tail3", "Tail2"], ["Stinger", "Tail3"]]:
		p[pair[0]].reparent(p[pair[1]])
	for k in p: p[k].set_meta("rest", p[k].transform)


## Starts the flyby from far off on a random bearing, so it sweeps right past the drone.
func begin_pass() -> void:
	var pl: Vector3 = w.player.global_position
	dir = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU); side = 1.0 if randf() < 0.5 else -1.0
	anchor = pl; s = -PASS_LEN
	global_position = _pass_point(); rotation.y = atan2(dir.x, dir.z)


func _pass_point() -> Vector3:
	var at := anchor + dir * s + dir.cross(Vector3.UP) * side * 5.0
	at.y = maxf(anchor.y + 3.5 + 15.0 * pow(s / PASS_LEN, 2), w.terrain.height(at.x, at.z) + 7.0)
	return at


func _think(d: float) -> void:
	var pl: Player = w.player
	var to_p := pl.global_position - global_position
	match mode:
		"pass":
			if s < -15.0: anchor = anchor.lerp(pl.global_position, minf(1.0, d * 0.8))  # keep lined up on the drone
			s += SPEED * d * (0.55 + 0.45 * clampf(absf(s) / 45.0, 0.0, 1.0))  # slows as it sweeps by, so you get a good look
			var nxt := _pass_point(); vel = (nxt - global_position) / maxf(d, 0.001); global_position = nxt
			if s > -80.0 and not roared: _roar("SCRAP DRAGON!")
			if s > -28.0 and not blasted: blasted = true; _blast()
			if s > -7.0 and not gusted: gusted = true; _wing_beat()
			flap_rate = 1.1; flap_amp = 0.22 if s < -30.0 else 0.4
			if s > PASS_LEN: queue_free()
		"fight":
			calm += d; cd -= d; dive = maxf(0.0, dive - d)
			if calm > LOSE_INTEREST or (to_p.length() > 90.0 and calm > 5.0):  # a long-range hit gets a few seconds to close in
				mode = "leave"; w.hud.toast("The Scrap Dragon loses interest and flies off", 3.0); return
			ang += SPEED * 0.7 / CIRCLE_R * d
			var r := lerpf(CIRCLE_R, 6.0, minf(1.0, dive * 1.5))
			var goal := pl.global_position + Vector3(cos(ang), 0, sin(ang)) * r + Vector3.UP * (lerpf(6.0, 2.0, minf(1.0, dive)) + sin(t * 0.6) * 1.5)
			goal.y = maxf(goal.y, w.terrain.height(goal.x, goal.z) + 5.0)
			vel = vel.lerp((goal - global_position).limit_length(1.0) * SPEED * (1.3 if dive > 0 else 0.9), minf(1.0, 2.0 * d))
			global_position += vel * d
			if dive > 0 and not gusted and to_p.length() < GUST_RANGE * 0.8: gusted = true; _wing_beat()
			if cd <= 0 and to_p.length() < 35.0:
				cd = randf_range(3.0, 4.5)
				if randf() < 0.6: _blast()
				else: dive = 2.5; gusted = false
			flap_rate = 1.6; flap_amp = 0.5
		"leave":
			leave_t += d
			var away := Vector3(-to_p.x, 0, -to_p.z).normalized()
			vel = vel.lerp(away * SPEED * 1.2 + Vector3.UP * 4.0, minf(1.0, d))
			global_position += vel * d
			flap_rate = 1.5; flap_amp = 0.5
			if leave_t > 12.0: queue_free()
	var floor_y := w.terrain.height(global_position.x, global_position.z) + 4.0
	if global_position.y < floor_y: global_position.y = floor_y
	_animate(d, to_p)


## Wings, tail, head and jaw, and banking into turns.
func _animate(d: float, to_p: Vector3) -> void:
	var rate := flap_rate * (0.55 if beat > 0 else 1.0)
	phase += d * TAU * rate
	var amp := flap_amp + beat * 0.7
	var f := sin(phase) * amp + 0.1
	for k in [["WingL", 1.0], ["WingR", -1.0]]:
		var wg: Node3D = p[k[0]]; var tip: Node3D = p[k[0].replace("Wing", "WingTip")]
		wg.transform.basis = wg.get_meta("rest").basis * Basis(Vector3.BACK, k[1] * f)
		tip.transform.basis = tip.get_meta("rest").basis * Basis(Vector3.BACK, k[1] * sin(phase - 0.7) * amp * 0.6)
	model.position.y = -sin(phase) * amp * 0.35
	# the tail sways in a travelling wave; the stinger flicks
	var tw := [["Tail1", 0.0, 0.1], ["Tail2", 0.6, 0.12], ["Tail3", 1.2, 0.14], ["Stinger", 1.8, 0.25]]
	for e in tw:
		var n: Node3D = p[e[0]]
		n.transform.basis = n.get_meta("rest").basis * Basis(Vector3.UP, sin(t * 1.3 - e[1]) * e[2]) * Basis(Vector3.RIGHT, sin(t * 1.7 - e[1]) * e[2] * 0.6)
	# the head looks at the drone when close; the jaw opens to blast
	var look := Vector2.ZERO
	if to_p.length() < 45.0:
		var lp: Vector3 = global_basis.inverse() * to_p
		look = Vector2(clampf(atan2(lp.x, lp.z), -0.8, 0.8), clampf(-atan2(lp.y, Vector2(lp.x, lp.z).length()), -0.5, 0.6))
	var hd: Node3D = p.Head
	var cur := Vector2(hd.get_meta("yaw", 0.0), hd.get_meta("pitch", 0.0)).lerp(look, minf(1.0, 3.0 * d))
	hd.set_meta("yaw", cur.x); hd.set_meta("pitch", cur.y)
	hd.transform.basis = hd.get_meta("rest").basis * Basis(Vector3.UP, cur.x) * Basis(Vector3.RIGHT, cur.y + sin(t * 2.0) * 0.05)
	p.Jaw.transform.basis = p.Jaw.get_meta("rest").basis * Basis(Vector3.RIGHT, 0.08 + jaw_open * 0.6)
	# face along the flight path, banking into turns and pitching with climbs
	var flat := Vector2(vel.x, vel.z)
	if flat.length() > 0.5:
		var want := atan2(vel.x, vel.z)
		var turn := angle_difference(rotation.y, want)
		rotation.y = lerp_angle(rotation.y, want, minf(1.0, 3.0 * d))
		rotation.z = lerpf(rotation.z, clampf(-turn * 1.5, -0.6, 0.6), minf(1.0, 2.0 * d))
		rotation.x = lerpf(rotation.x, clampf(-vel.y / maxf(flat.length(), 1.0), -0.4, 0.4), minf(1.0, 2.0 * d))
	beat = maxf(0.0, beat - d * 1.25)


func _roar(msg: String) -> void:
	roared = true
	w.fx.sfx("roar", null, 2.0); w.fx.shake(0.12, 1.6)
	w.hud.alert(msg, 3.0)
	var tw := create_tween(); tw.tween_property(self, "jaw_open", 1.0, 0.25); tw.tween_interval(0.9); tw.tween_property(self, "jaw_open", 0.0, 0.4)


## Opens wide and spits a spread of hot scrap shards at the drone (aimed a little ahead of it).
func _blast() -> void:
	var tw := create_tween(); tw.tween_property(self, "jaw_open", 1.0, 0.3)
	tw.tween_callback(func():
		if dead or w.state != "playing": return
		var mouth: Vector3 = p.Jaw.global_transform * Vector3(0, 0.1, 0.95)
		var aim: Vector3 = w.player.global_position + w.player.velocity * 0.4 - mouth
		for i in BLAST_SHARDS:
			var spread := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.07
			w.combat.shard(mouth, aim.normalized() + spread, 30.0, BLAST_DAMAGE, get_rid())
		w.fx.boom(mouth, 0.9); w.fx.sfx("blast", mouth, 4.0))
	tw.tween_interval(0.25); tw.tween_property(self, "jaw_open", 0.0, 0.4)


## A huge downstroke: the gust shoves the drone away and knocks it about.
func _wing_beat() -> void:
	beat = 1.0
	w.fx.sfx("flap", global_position, 6.0)
	create_tween().tween_callback(func():  # a tween on the dragon dies with it, so this never runs after it is gone
		if dead or w.state != "playing": return
		w.fx.gust(global_position + Vector3.DOWN * 1.5)
		var to_p: Vector3 = w.player.global_position - global_position
		if to_p.length() < GUST_RANGE:
			var push := Vector3(to_p.x, 0, to_p.z).normalized() * GUST_PUSH + Vector3.DOWN * 3.0
			w.player.shove(push); w.player.damage(GUST_DAMAGE); w.fx.shake(0.25, 0.7)).set_delay(0.3)


func hurt(n: float) -> void:
	super.hurt(n)
	if dead: return
	calm = 0.0
	if mode != "fight":
		mode = "fight"; cd = 1.5; gusted = true
		var rel := global_position - w.player.global_position; ang = atan2(rel.z, rel.x)
		_roar("The Scrap Dragon turns to fight!")


func die() -> void:
	dead = true
	for i in 4:
		var at := global_position + Vector3(randf_range(-2, 2), randf_range(-1, 1), randf_range(-2, 2))
		w.fx.create_tween().tween_callback(w.fx.boom.bind(at, 2.2)).set_delay(i * 0.15)
	w.fx.sfx("boom", null, 4.0); w.fx.sfx("roar", null, -4.0); w.fx.shake(0.3, 1.0)
	var g := Vector3(global_position.x, w.terrain.height(global_position.x, global_position.z) + 1.5, global_position.z)
	for e in [["scrap", 6, 10], ["copper", 3, 5], ["ore", 3, 5], ["battery", 1, 1], ["repair", 1, 1], ["core", 1, 1]]:
		w.loot.drop(g, e[0], randi_range(e[1], e[2]))
	w.hud.toast("Scrap Dragon destroyed! It dropped a Dragon Core", 4.0)
	queue_free()
