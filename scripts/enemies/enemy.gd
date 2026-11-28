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
