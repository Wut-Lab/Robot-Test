extends Node3D
# Simple turret: turns its head toward the nearest scavenger in range and fires.
const RANGE := 22.0
var head: Node3D
var cd := 0.5
@onready var w = get_tree().current_scene

func _ready(): head = get_parent().find_child("Head", true, false)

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
		w.shoot(muzzle, best.global_position - muzzle, 40.0, 1.0, false, get_parent().get_rid(), Color(1, 0.75, 0.2))
		w.sfx("shoot", muzzle, -10)
