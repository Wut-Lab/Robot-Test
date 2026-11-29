class_name ScrapPiles
extends Node
## Scrap piles: junk heaps that turn up around the world over time. Mine one with the collector
## beam like a tree or rock for scrap, stone, wood and copper. A few are there from the start, and a new
## one appears every INTERVAL seconds of play, up to MAX at once. Unmined piles are saved.
## All piles share one MultiMesh (a single draw call); each has its own body in group "res".

const MAX := 8
const START := 3
const INTERVAL := 120.0
const TOUGH := 4.0            # beam work to break one down (rocks are 2.5, ore 3.5)
const PileScene := preload("res://assets/models/scrap_pile.glb")

var timer := INTERVAL
var mm: MultiMesh
var bodies := []              # one entry per MultiMesh instance: a pile body, or null when free

@onready var w: World = get_parent()


func _ready() -> void:
	var src: Node3D = PileScene.instantiate()
	var mesh: Mesh = (src.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	src.free()
	mm = MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mesh; mm.instance_count = MAX
	for i in MAX: mm.set_instance_transform(i, _hidden()); bodies.append(null)
	var mat := StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.85; mat.albedo_color = Color(1.25, 1.25, 1.25)
	var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; mmi.material_override = mat; add_child(mmi)


## After the save is applied: restore its piles, or scatter the starting ones in a new world.
func setup(data: Dictionary) -> void:
	timer = data.get("pile_t", INTERVAL)
	if data.has("piles"):
		for e in data.piles: _spawn(Vector3(e[0], 0, e[1]), e[2], e[3], e[4])
	else:
		for i in START: spawn_random(false)


func _process(d: float) -> void:
	if w.state != "playing": return
	timer -= d
	if timer <= 0:
		timer = INTERVAL
		if count() < MAX: spawn_random(true)


func count() -> int:
	var n := 0
	for b in bodies: if _alive(b): n += 1
	return n


## A pile at a random clear spot on lower ground; away from the drone when it should appear unseen.
func spawn_random(out_of_sight: bool) -> void:
	for attempt in 80:
		var a := randf() * TAU; var r := randf_range(15.0, World.EDGE - 15.0)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if not _clear(p, out_of_sight): continue
		var s := randf_range(0.9, 1.2)
		_spawn(p, randf() * TAU, s, {"scrap": randi_range(1, 3), "stone": randi_range(1, 2), "wood": randi_range(1, 2), "copper": randi_range(0, 2)})
		return


func _clear(p: Vector3, out_of_sight: bool) -> bool:
	var h := w.terrain.height(p.x, p.z)
	if h > 12.0: return false  # not up in the mountains
	if w.terrain.wet(p.x, p.z) > 0.0: return false  # not in the water
	for o in [Vector3(1.6, 0, 0), Vector3(-1.6, 0, 0), Vector3(0, 0, 1.6), Vector3(0, 0, -1.6)]:
		if absf(w.terrain.height(p.x + o.x, p.z + o.z) - h) > 1.4: return false  # too steep
	if Vector2(p.x - w.pad_pos.x, p.z - w.pad_pos.z).length() < 10.0: return false
	if out_of_sight and Vector2(p.x - w.player.global_position.x, p.z - w.player.global_position.z).length() < 25.0: return false
	for g in ["res", "built"]:
		for n in get_tree().get_nodes_in_group(g):
			if Vector2(n.global_position.x - p.x, n.global_position.z - p.z).length() < 3.5: return false
	return true


func _spawn(p: Vector3, yaw: float, s: float, give: Dictionary) -> void:
	var idx := -1
	for i in MAX:
		if not _alive(bodies[i]): idx = i; break
	if idx < 0: return
	p.y = w.terrain.height(p.x, p.z) + 0.1
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), p)
	mm.set_instance_transform(idx, xf)
	var body := StaticBody3D.new(); body.add_to_group("res"); body.collision_layer = 1 | World.OBSTACLE_LAYER
	var cs := CollisionShape3D.new(); var sh := CylinderShape3D.new(); sh.radius = 1.35 * s; sh.height = 1.2 * s
	cs.shape = sh; cs.position.y = 0.45 * s; body.add_child(cs)
	body.position = p; w.add_child(body)
	body.set_meta("give", give); body.set_meta("tough", TOUGH); body.set_meta("prog", 0.0)
	body.set_meta("rid", -1)  # not part of the seeded world, so it isn't listed in "taken"
	body.set_meta("scan_as", "pile"); body.set_meta("yaw", yaw); body.set_meta("scale", s)
	body.set_meta("xf", xf); body.set_meta("idx", idx); body.set_meta("mm", mm)
	bodies[idx] = body


## [[x, z, yaw, scale, give], ...] of the piles not yet mined, for the save file.
func snapshot() -> Array:
	var out := []
	for b in bodies:
		if _alive(b): out.append([b.position.x, b.position.z, b.get_meta("yaw"), b.get_meta("scale"), b.get_meta("give")])
	return out


func _alive(b) -> bool: return b != null and is_instance_valid(b) and not b.is_queued_for_deletion()


func _hidden() -> Transform3D: return Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -50, 0))
