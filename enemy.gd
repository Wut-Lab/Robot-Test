extends CharacterBody3D
# Scavenger drone: wanders, then circles the nearest of the player or a defense (turret) and fires slow red bolts. Weak: 2 hits.
const label := "SCAVENGER"
var kind := "scav"
var hp := 2.0
var cd := 2.5
var t := 0.0
var goal := Vector3.ZERO
var model: Node3D
@onready var w = get_parent()

func _ready():
	add_to_group("enemy"); model = $Model; t = randf() * 10.0
	skin(model, Color(1, 0.15, 0.08))
	_pick()

# Shared by all enemies: Polyforge vertex colours plus an unshaded glow; each "<Part>Glow" mesh rides on its part.
static func skin(model: Node3D, glow_col: Color):
	var body := StandardMaterial3D.new(); body.vertex_color_use_as_albedo = true; body.roughness = 0.6; body.albedo_color = Color(1.6, 1.6, 1.6)
	var glow := StandardMaterial3D.new(); glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; glow.albedo_color = glow_col
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = glow if mi.name.ends_with("Glow") else body
		if mi.name.ends_with("Glow"):
			var base := mi.get_parent().get_node_or_null(NodePath(mi.name.trim_suffix("Glow")))
			if base: mi.reparent(base)

# The closest of the player and any defenses: [node, point to aim at].
static func pick_target(e: Node3D, w: Node) -> Array:
	var p: Node3D = w.get_node("Player")
	var best := [p, p.global_position + Vector3.UP * 0.8]
	for dfn in e.get_tree().get_nodes_in_group("defense"):
		if dfn.global_position.distance_to(e.global_position) < best[0].global_position.distance_to(e.global_position):
			best = [dfn, dfn.global_position + Vector3.UP * 1.3]
	return best

func _pick(): goal = global_position + Vector3(randf_range(-20, 20), 0, randf_range(-20, 20))

func _physics_process(d):
	if w.state != "playing": velocity = Vector3.ZERO; return
	t += d
	# target the closest of the player and any defenses
	var tg := pick_target(self, w); var p: Node3D = tg[0]; var aim_at: Vector3 = tg[1]
	var to_p := p.global_position - global_position
	var target: Vector3; var face := to_p
	if to_p.length() < 32.0:
		# circle the player at about 9 m and shoot now and then
		var flat := Vector3(to_p.x, 0, to_p.z).normalized()
		target = p.global_position - flat * 9.0 + flat.cross(Vector3.UP) * sin(t * 0.7) * 5.0 + Vector3.UP * 2.5
		cd -= d
		if cd <= 0 and to_p.length() < 26.0:
			cd = randf_range(2.2, 3.2)
			var eye: Vector3 = model.global_position + model.global_basis.z * 0.7
			w.shoot(eye, aim_at - eye, 20.0, 6.0, true, get_rid(), Color(1, 0.15, 0.1))
			w.sfx("shoot", global_position, -12)
	else:
		if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 2.0: _pick()
		target = goal; target.y = w.height(goal.x, goal.z) + 6.0; face = velocity
	target.y = max(target.y, w.height(global_position.x, global_position.z) + 2.5)
	velocity = (target - global_position).limit_length(1.0) * 3.5
	move_and_slide()
	if Vector2(face.x, face.z).length() > 0.1: model.rotation.y = lerp_angle(model.rotation.y, atan2(face.x, face.z), 4.0 * d)
	model.position.y = sin(t * 3.0) * 0.15

func hurt(n: float):
	hp -= n
	model.scale = Vector3.ONE * 1.25; create_tween().tween_property(model, "scale", Vector3.ONE, 0.2)
	if hp <= 0:
		w.boom(global_position, 1.3); w.sfx("boom", global_position)
		w.enemy_loot(global_position, "scrap", randi_range(1, 2)); queue_free()
