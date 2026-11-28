class_name SparkMoth
extends Enemy
## Spark Moth: a small tin moth with a glowing lantern belly. Night only: they come in swarms of 3-5,
## drawn to the drone's headlight. They flutter in, cling on for a few seconds sucking battery (not hull),
## then flit off and come back. One shot each. At dawn they flutter up and burn out (no loot).
## Drops 1 scrap, sometimes 1 copper.

const SPEED := 6.0
const DRAIN := 1.5         # battery per second while clinging (each)
const CLING_TIME := 2.5
const NOTICE := 45.0       # how far off they notice the headlight
const COPPER_CHANCE := 0.2

var mode := "seek"         # seek: fluttering towards the drone; cling: on the drone; off: flitting away for a bit
var mode_t := 0.0
var home := Vector3.ZERO   # where it drifts when it hasn't noticed the drone
var offset := Vector3.ZERO # where on the drone it clings
var phase := 0.0
var wings := []


func _init() -> void:
	kind = "moth"; label = "SPARK MOTH"; hp = 1.0
	loot_id = "scrap"; loot_min = 1; loot_max = 1; glow_color = Color(1, 0.85, 0.35); boom_size = 0.6


func _setup() -> void:
	for n in ["WingL", "WingR"]:
		var wg: Node3D = model.find_child(n, true, false); wg.set_meta("rest", wg.transform); wings.append(wg)
	home = global_position; phase = randf() * TAU
	w.fx.loop("flutter", self, -20.0, 18.0).pitch_scale = randf_range(0.85, 1.2)


func _think(d: float) -> void:
	if w.daynight.dark < 0.3: fizzle(); return
	var p: Player = w.player
	var pp := p.global_position + Vector3.UP * 0.4
	var to_p := pp - global_position
	mode_t -= d
	var jitter := Vector3(sin(t * 5.3 + phase), sin(t * 7.1 + phase * 2.0) * 0.8, cos(t * 4.7 + phase)) * 1.6  # the moth wobble
	match mode:
		"seek":
			var dest := home + jitter * 2.0
			if to_p.length() < NOTICE and p.visible: dest = pp + jitter * clampf(to_p.length() / 8.0, 0.3, 1.0)
			global_position += (dest - global_position).limit_length(1.0) * SPEED * d
			if to_p.length() < 1.3 and p.visible: _cling()
		"cling":
			global_position = pp + offset.rotated(Vector3.UP, t * 0.8) + jitter * 0.08
			p.battery = maxf(0.0, p.battery - DRAIN * d)
			if mode_t <= 0 or not p.visible: mode = "off"; mode_t = randf_range(2.5, 4.0); offset = Vector3(randf_range(-1, 1), 0.6, randf_range(-1, 1)).normalized() * 9.0
		"off":
			global_position += ((pp + offset + jitter) - global_position).limit_length(1.0) * SPEED * 1.3 * d
			if mode_t <= 0: mode = "seek"
	var floor_y := w.terrain.height(global_position.x, global_position.z) + 1.0
	global_position.y = maxf(global_position.y, floor_y)
	_animate(d, to_p)


func _cling() -> void:
	mode = "cling"; mode_t = CLING_TIME
	offset = Vector3(randf_range(-1, 1), randf_range(0.1, 0.5), randf_range(-1, 1)).normalized() * 0.9
	w.fx.sfx("zap", global_position, -6)
	if w.hud.toast_t <= 0: w.hud.toast("Spark Moths are draining your battery! Shoot them off", 2.0)


func _animate(d: float, to_p: Vector3) -> void:
	var rate := 14.0 if mode == "cling" else 9.0
	var f := sin(t * rate + phase) * 0.75 + 0.15
	for i in 2:
		var wg: Node3D = wings[i]
		wg.transform.basis = wg.get_meta("rest").basis * Basis(Vector3.BACK, (1.0 if i == 0 else -1.0) * f)
	model.position.y = -sin(t * rate + phase) * 0.06
	var face := to_p if mode != "off" else -to_p
	if Vector2(face.x, face.z).length() > 0.1: model.rotation.y = lerp_angle(model.rotation.y, atan2(face.x, face.z), 6.0 * d)


func die() -> void:
	dead = true
	w.fx.boom(global_position, boom_size); w.fx.sfx("zap", global_position, -2)
	w.loot.drop(global_position, "scrap", 1)
	if randf() < COPPER_CHANCE: w.loot.drop(global_position, "copper", 1)
	queue_free()


## Dawn: a puff of sparks and it's gone, with no loot.
func fizzle() -> void:
	dead = true
	for i in 5: w.fx.bit(global_position, glow_color)
	queue_free()
