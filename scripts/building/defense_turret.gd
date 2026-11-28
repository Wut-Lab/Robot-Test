class_name DefenseTurret
extends Node3D
## Simple Turret (crafted): turns its head toward the nearest enemy in range and fires. It is a child of
## the placed piece's StaticBody3D, which joins the "defense" group so enemies target it.
const RANGE := 22.0
var head: Node3D
var cd := 0.5
var hp := 30.0  # scavenger bolts do 6, so 5 hits
@onready var w: World = get_parent().get_parent()  # turret body -> world

func _ready():
	head = get_parent().find_child("Head", true, false)
	get_parent().add_to_group("defense"); get_parent().set_meta("ctl", self)

func hurt(n: float) -> void:
	if hp <= 0: return  # already destroyed this frame
	hp -= n
	head.scale = Vector3.ONE * 1.15; create_tween().tween_property(head, "scale", Vector3.ONE, 0.2)
	if hp <= 0:
		var b: Node3D = get_parent()
		w.fx.boom(b.global_position + Vector3.UP, 1.6); w.fx.sfx("boom", b.global_position); w.hud.toast("A turret was destroyed!")
		b.queue_free()

func _physics_process(d):
	if w.state != "playing" or head == null: return
	cd -= d
	var best: Node3D = null; var bd := RANGE
	for e in get_tree().get_nodes_in_group("enemy"):
		var dist: float = e.global_position.distance_to(head.global_position)
		if dist < bd: bd = dist; best = e
	if best == null: head.rotation.y += d * 0.4; return  # idle scan
	var to := best.global_position - head.global_position
	var want := atan2(to.x, to.z)
	head.global_rotation.y = lerp_angle(head.global_rotation.y, want, 6.0 * d)
	if cd <= 0 and abs(angle_difference(head.global_rotation.y, want)) < 0.15:
		cd = 1.0
		var muzzle := head.global_position + head.global_basis.z * 1.3 + Vector3.UP * 0.18
		w.combat.bolt(muzzle, best.global_position + Vector3.UP * (0.0 if best.kind == "scav" else 0.9) - muzzle, 40.0, 1.0, false, get_parent().get_rid(), Color(1, 0.75, 0.2))
		w.fx.sfx("shoot", muzzle, -10)
