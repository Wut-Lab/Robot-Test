extends Node3D
var vel := Vector3.ZERO
var life := 2.0
var shooter: RID
func _physics_process(d):
	life -= d
	if life <= 0: queue_free(); return
	var from: Vector3 = global_position; var to: Vector3 = from + vel * d
	var q := PhysicsRayQueryParameters3D.create(from, to); q.exclude = [shooter]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		get_tree().current_scene.on_bullet_hit(hit.position, hit.collider)
		queue_free(); return
	global_position = to
