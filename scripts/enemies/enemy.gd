class_name Enemy
extends CharacterBody3D
## Base for every hostile machine. Handles health, the hit flash, death (explosion + loot),
## choosing a target and dressing the Polyforge model. Subclasses fill in the stats and _think().

var kind := ""                  # id used by the spawner and save files: "scav", "crab", "beetle"
var label := ""                 # name shown by the scan pulse
var hp := 1.0
var loot_id := "scrap"
var loot_min := 1
var loot_max := 2
var glow_color := Color(1, 0.15, 0.08)
var boom_size := 1.3

var model: Node3D
var base_scale := Vector3.ONE   # the model's spawn scale; the hit flash returns to it
var t := 0.0                    # age in seconds, drives idle motion
var dead := false

# obstacle avoidance for walkers (see steer)
var probe := SphereShape3D.new()
var probe_offset := Vector3(0, 1.0, 0)  # local centre of the leading body part
var avoid_side := 1.0                   # which way it turns around things; kept for a while so it doesn't dither
var avoid_t := 0.0

@onready var w: World = get_parent()


func _ready() -> void:
	add_to_group("enemy")
	model = $Model; base_scale = model.scale; t = randf() * 10.0
	skin(model, glow_color)
	_setup()


## Called once the model is ready. Override to find parts and set up state.
func _setup() -> void: pass


## Per-physics-step behaviour while the game is being played. Override.
func _think(_d: float) -> void: pass


func _physics_process(d: float) -> void:
	if w.state != "playing":
		velocity = Vector3.ZERO; return
	t += d
	_think(d)


func hurt(n: float) -> void:
	if dead: return  # two shots in one frame must not drop loot twice
	hp -= n
	model.scale = base_scale * 1.15; create_tween().tween_property(model, "scale", base_scale, 0.2)
	if hp <= 0: die()


func die() -> void:
	dead = true
	var at := global_position + (Vector3.ZERO if kind == "scav" else Vector3.UP)
	w.fx.boom(at, boom_size); w.fx.sfx("boom", global_position)
	w.loot.enemy_drop(at, loot_id, randi_range(loot_min, loot_max))
	queue_free()


## Walkers: turns a wanted direction into one that does not run into solid things (built pieces,
## the pad, trees, rocks, robots). A sphere the size of the leading body part is swept ahead; if it
## hits, the direction is turned further and further to one side until a clear way is found.
## Returns the direction to walk (zero if boxed in).
func steer(dir: Vector3, d: float, lookahead := 1.6) -> Vector3:
	dir.y = 0
	if dir.length() < 0.01: return Vector3.ZERO
	dir = dir.normalized()
	avoid_t -= d
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sweep := SphereShape3D.new(); sweep.radius = probe.radius * 0.8  # smaller than push_out's, so sliding along a wall stays clear
	q.shape = sweep; q.collision_mask = World.OBSTACLE_LAYER; q.exclude = [get_rid()]
	q.transform = Transform3D(Basis(), global_transform * probe_offset)
	for a in [0.0, 0.35, 0.7, 1.05, 1.4, 1.75, 2.1, 2.5]:
		# while going round something, keep to the same side so it follows the edge instead of dithering
		var sides := [avoid_side] if avoid_t > 0 else [avoid_side, -avoid_side]
		if a == 0.0: sides = [1.0]
		for side in sides:
			var cand := dir.rotated(Vector3.UP, a * side)
			q.motion = cand * lookahead
			if space.cast_motion(q)[0] >= 1.0:
				if a > 0.0: avoid_side = side; avoid_t = 2.5
				return cand
	avoid_side = -avoid_side; avoid_t = 0.0  # boxed in on this side: try the other way next time
	return Vector3.ZERO


## Walkers: if something solid ended up overlapping the body (e.g. a wall built on top of it),
## nudge it out along the contact normal.
func push_out(d: float) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = probe; q.collision_mask = World.OBSTACLE_LAYER; q.exclude = [get_rid()]
	q.transform = Transform3D(Basis(), global_transform * probe_offset)
	var info := get_world_3d().direct_space_state.get_rest_info(q)
	if info.is_empty(): return
	var n: Vector3 = info.normal; n.y = 0
	if n.length() < 0.01: n = (global_position - info.point); n.y = 0
	global_position += n.normalized() * 3.0 * d


## A random point to wander to, within r metres, kept inside the playable area.
func wander_goal(r: float) -> Vector3:
	var g := global_position + Vector3(randf_range(-r, r), 0, randf_range(-r, r))
	var flat := Vector2(g.x, g.z).limit_length(World.EDGE - 10.0)
	return Vector3(flat.x, g.y, flat.y)


## The closest of the player and any defenses: [node, point to aim at].
static func pick_target(e: Node3D, world: World) -> Array:
	var p: Node3D = world.player
	var best := [p, p.global_position + Vector3.UP * 0.8]
	for dfn in e.get_tree().get_nodes_in_group("defense"):
		if dfn.global_position.distance_to(e.global_position) < best[0].global_position.distance_to(e.global_position):
			best = [dfn, dfn.global_position + Vector3.UP * 1.3]
	return best


## Polyforge vertex colours plus an unshaded glow. Each "<Part>Glow" mesh is moved under its part
## so it follows that part's animation.
static func skin(m: Node3D, glow_col: Color) -> void:
	var body := StandardMaterial3D.new(); body.vertex_color_use_as_albedo = true; body.roughness = 0.6; body.albedo_color = Color(1.6, 1.6, 1.6)
	var glow := StandardMaterial3D.new(); glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; glow.albedo_color = glow_col
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var is_glow: bool = mi.name.ends_with("Glow")
		mi.material_override = glow if is_glow else body
		if is_glow:
			var base := mi.get_parent().get_node_or_null(NodePath(mi.name.trim_suffix("Glow")))
			if base: mi.reparent(base)
