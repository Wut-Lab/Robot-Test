class_name Projectile
extends Node3D
## A moving shot: the player's cannon shell, an enemy or turret bolt, or a thrown rock.
## Each physics step it ray-casts along its path and reports the first hit to Combat.on_hit().
## Shots freeze while the game is paused in a menu.

var vel := Vector3.ZERO
var life := 2.0
var shooter: RID
var dmg := 1.0
var hostile := false          # fired by an enemy: hurts the player and defenses, not enemies
var tint := Color(1, 0.55, 0.15)
var grav := 0.0               # thrown rocks fall in an arc
var spin := Vector3.ZERO


func _physics_process(d: float) -> void:
	var w := get_tree().current_scene as World
	if w and w.state == "menu": return
	life -= d
	if life <= 0: queue_free(); return
	vel.y -= grav * d
	if spin != Vector3.ZERO: rotation += spin * d
	var from: Vector3 = global_position; var to: Vector3 = from + vel * d
	var q := PhysicsRayQueryParameters3D.create(from, to); q.exclude = [shooter]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		if w: w.combat.on_hit(hit.position, hit.collider, self)
		queue_free(); return
	global_position = to
	_trail(from); _trail(from.lerp(to, 0.5))


func _trail(at: Vector3) -> void:
	var m := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.12; sm.height = 0.24; sm.radial_segments = 8; sm.rings = 4
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.albedo_color = Color(tint, 0.25)
	sm.material = mat; m.mesh = sm; get_parent().add_child(m); m.global_position = at
	var tw := m.create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3.ONE * 0.2, 0.3); tw.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	tw.chain().tween_callback(m.queue_free)
