class_name Crafting
extends Node
## Recipes, the kit of crafted items, and placing building pieces in the world.
## The pause menu shows the recipes; the quick bar and hotkeys use or place what is in the kit.
const RECIPES := {
	"wall": {"name": "Wooden Wall", "cost": {"wood": 4}, "desc": "A plank wall section for your base.", "scene": preload("res://assets/models/wall.glb")},
	"pillar": {"name": "Stone Pillar", "cost": {"stone": 5}, "desc": "A sturdy stone support post.", "scene": preload("res://assets/models/pillar.glb")},
	"floor": {"name": "Wooden Floor", "cost": {"wood": 4}, "desc": "A flat plank floor tile.", "scene": preload("res://assets/models/floor.glb")},
	"roof": {"name": "Wooden Roof", "cost": {"wood": 4}, "desc": "Sits on top of nearby walls and pillars.", "scene": preload("res://assets/models/roof.glb"), "roof": true},
	"turret": {"name": "Simple Turret", "cost": {"scrap": 3, "ore": 3}, "desc": "Shoots enemies within 22 m. 30 HP.", "scene": preload("res://assets/models/defense_turret.glb"), "script": "res://scripts/building/defense_turret.gd"},
	"port": {"name": "Charging Port", "cost": {"copper": 4, "scrap": 3, "stone": 2}, "desc": "Your home base: recharges, repairs and stores. Building a new one moves home there and breaks the old one (half its parts drop for 5 min).", "scene": preload("res://assets/models/charging_port.glb")},
	"battery": {"name": "Battery Pack", "cost": {"scrap": 2, "ore": 1}, "desc": "Restores 20 battery. Use it here, from the quick bar, or press B."},
	"repair": {"name": "Repair Kit", "cost": {"scrap": 1, "ore": 1, "wood": 1}, "desc": "Restores 20 hull. Use it here, from the quick bar, or press H."},
}
var kit := {"wall": 0, "pillar": 0, "floor": 0, "roof": 0, "turret": 0, "battery": 0, "repair": 0, "port": 0}
var placing := ""
var rot := 0.0
var valid := false
var ghost: Node3D
var ghost_mat := StandardMaterial3D.new()
var built_mat := StandardMaterial3D.new()
var boxes := {}  # recipe id -> local AABB of its model
@onready var w: World = get_parent()

func _ready():
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	built_mat.vertex_color_use_as_albedo = true; built_mat.roughness = 0.85; built_mat.albedo_color = Color(1.6, 1.6, 1.6)  # Polyforge colours read dark under this sun
	for id in RECIPES:
		if not RECIPES[id].has("scene"): continue
		var m: Node3D = RECIPES[id].scene.instantiate(); add_child(m)
		var box = null
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var bb: AABB = mi.global_transform * mi.get_aabb(); box = bb if box == null else box.merge(bb)
		boxes[id] = box; m.queue_free()

func have(r: String) -> int: return w.inventory.stored[r] + w.inventory.carried[r]


## "2 scrap + 1 ore" for messages.
func cost_text(id: String) -> String:
	var parts := []
	for r in RECIPES[id].cost: parts.append("%d %s" % [RECIPES[id].cost[r], r])
	return " + ".join(parts)
func affordable(id: String) -> bool:
	for r in RECIPES[id].cost:
		if have(r) < RECIPES[id].cost[r]: return false
	return true

func craft(id: String):
	if not affordable(id): return
	var inv: Inventory = w.inventory
	var inv0: Dictionary = inv.carried.duplicate(); var bank0: Dictionary = inv.stored.duplicate()
	for r in RECIPES[id].cost:
		var n: int = RECIPES[id].cost[r]
		var from_bank: int = mini(n, inv.stored[r]); inv.stored[r] -= from_bank; inv.carried[r] -= n - from_bank
	if inv.room(id) < 1: inv.carried = inv0; inv.stored = bank0; w.hud.deny("Inventory full"); return
	kit[id] += 1; w.fx.sfx("craft", null, -6)

func toggle():
	if placing != "": cancel()
	else: w.menu.toggle()

func start_place(id: String):
	if kit[id] <= 0: return
	w.menu.close(); placing = id; rot = 0.0
	ghost = RECIPES[id].scene.instantiate(); w.add_child(ghost)
	for mi in ghost.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = ghost_mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func cancel():
	placing = ""
	if ghost: ghost.queue_free(); ghost = null

func rotate_piece(dir := 1): rot = wrapf(rot + dir * deg_to_rad(15.0), 0.0, TAU)  # 24 angles

func _unhandled_input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_R and placing != "": rotate_piece(-1 if e.shift_pressed else 1)

func _process(_d):
	if placing == "" or not ghost: return
	var cam := get_viewport().get_camera_3d()
	var o := cam.global_position; var f := -cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(o, o + f * 30.0); q.exclude = [w.player.get_rid()]
	var hit: Dictionary = w.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty(): ghost.hide(); valid = false; return
	var p: Vector3 = hit.position; p.x = snappedf(p.x, 0.5); p.z = snappedf(p.z, 0.5)
	p.y = _base_height(p, hit.collider)
	valid = placing == "port" or Vector2(p.x - w.pad_pos.x, p.z - w.pad_pos.z).length() > 3.0  # keep the landing pad clear
	for b in get_tree().get_nodes_in_group("built"):
		if Vector2(b.position.x - p.x, b.position.z - p.z).length() < 0.5 and abs(b.position.y - p.y) < 0.15: valid = false
	ghost.show(); ghost.global_transform = Transform3D(Basis(Vector3.UP, rot), p)
	ghost_mat.albedo_color = Color(0.4, 1, 0.5, 0.5) if valid else Color(1, 0.3, 0.25, 0.5)

func _top(b: Node3D) -> float: return b.position.y + boxes[b.get_meta("kind")].end.y - 0.02

# Height a piece sits at: on top of the built piece you aim at, otherwise on the ground.
# Roofs sit on the tallest wall or pillar around the spot, so you can aim into a room.
func _base_height(p: Vector3, col: Object) -> float:
	if RECIPES[placing].get("roof", false):
		var best := -INF
		for b in get_tree().get_nodes_in_group("built"):
			if b.get_meta("kind") != "roof" and Vector2(b.position.x - p.x, b.position.z - p.z).length() < 2.3: best = max(best, _top(b))
		if best > -INF: return best
	elif col is Node3D and col.is_in_group("built"): return _top(col)
	return w.terrain.height(p.x, p.z) - 0.05

func place():
	if placing == "" or not ghost or not ghost.visible: return
	if not valid: w.hud.deny("Can't place there"); return
	var body := spawn_piece(placing, ghost.global_transform)
	if placing == "port": w.base.replace(body)
	w.fx.sfx("place", body.position, 0.0)
	kit[placing] -= 1
	if kit[placing] <= 0: cancel()

func spawn_piece(id: String, xf: Transform3D) -> StaticBody3D:
	var box: AABB = boxes[id]
	var body := StaticBody3D.new(); body.add_to_group("built"); body.set_meta("kind", id)
	body.collision_layer = 1 | World.OBSTACLE_LAYER  # walking enemies steer around it
	var cs := CollisionShape3D.new()
	if id == "port":  # a flat deck you can land on; the coil pylons are just for show
		var cy := CylinderShape3D.new(); cy.radius = 2.0; cy.height = 0.3; cs.shape = cy; cs.position.y = 0.15
	else:
		var sh := BoxShape3D.new(); sh.size = box.size; cs.shape = sh; cs.position = box.get_center()
	body.add_child(cs)
	var m: Node3D = RECIPES[id].scene.instantiate(); body.add_child(m)
	for mi in m.find_children("*", "MeshInstance3D", true, false): mi.material_override = built_mat
	body.transform = xf; w.add_child(body)
	if RECIPES[id].has("script"):
		var s := Node3D.new(); s.set_script(load(RECIPES[id].script)); body.add_child(s)
	return body
