extends Node
# Crafting panel, the kit of crafted pieces, and placing them in the world.
const RECIPES := {
	"wall": {"name": "Wooden Wall", "cost": {"wood": 4}, "scene": preload("res://wall.glb")},
	"pillar": {"name": "Stone Pillar", "cost": {"stone": 5}, "scene": preload("res://pillar.glb")},
	"floor": {"name": "Wooden Floor", "cost": {"wood": 4}, "scene": preload("res://floor.glb")},
	"roof": {"name": "Wooden Roof", "cost": {"wood": 4}, "scene": preload("res://roof.glb"), "roof": true},
	"turret": {"name": "Simple Turret", "cost": {"scrap": 3, "ore": 3}, "scene": preload("res://turret.glb"), "script": "res://turret.gd"},
}
var kit := {"wall": 0, "pillar": 0, "floor": 0, "roof": 0, "turret": 0}
var placing := ""
var rot := 0.0
var valid := false
var ghost: Node3D
var ghost_mat := StandardMaterial3D.new()
var built_mat := StandardMaterial3D.new()
var boxes := {}  # recipe id -> local AABB of its model
var panel: PanelContainer
var rows := {}
@onready var w = get_parent()

func _ready():
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	built_mat.vertex_color_use_as_albedo = true; built_mat.roughness = 0.85; built_mat.albedo_color = Color(1.6, 1.6, 1.6)  # Polyforge colours read dark under this sun
	for id in RECIPES:
		var m: Node3D = RECIPES[id].scene.instantiate(); add_child(m)
		var box = null
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var bb: AABB = mi.global_transform * mi.get_aabb(); box = bb if box == null else box.merge(bb)
		boxes[id] = box; m.queue_free()

func ui(cl: CanvasLayer):
	panel = PanelContainer.new()
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0.1, 0.08, 0.06, 0.9); bg.set_corner_radius_all(14); bg.set_content_margin_all(22)
	bg.border_color = Color(0.85, 0.5, 0.2); bg.set_border_width_all(2); panel.add_theme_stylebox_override("panel", bg)
	panel.set_anchors_preset(Control.PRESET_CENTER); panel.grow_horizontal = Control.GROW_DIRECTION_BOTH; panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 14); panel.add_child(v)
	var t := Label.new(); t.text = "CRAFTING"; t.add_theme_font_size_override("font_size", 30); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(t)
	for id in RECIPES:
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 12); v.add_child(h)
		var l := Label.new(); l.custom_minimum_size.x = 300; l.add_theme_font_size_override("font_size", 20); h.add_child(l)
		var c := _button("Craft", h); c.pressed.connect(craft.bind(id))
		var p := _button("Place", h); p.pressed.connect(start_place.bind(id))
		rows[id] = [l, c, p]
	var f := Label.new(); f.add_theme_font_size_override("font_size", 16); f.modulate = Color(1, 1, 1, 0.7)
	f.text = "Uses resources stored at base first, then what you carry."; v.add_child(f)
	var x := _button("Close", v); x.pressed.connect(close)
	panel.hide(); cl.add_child(panel)

func _button(t: String, parent: Control) -> Button:
	var b := Button.new(); b.text = t; b.custom_minimum_size = Vector2(130, 52); b.add_theme_font_size_override("font_size", 20)
	parent.add_child(b); return b

func have(r: String) -> int: return w.bank[r] + w.inv[r]
func affordable(id: String) -> bool:
	for r in RECIPES[id].cost:
		if have(r) < RECIPES[id].cost[r]: return false
	return true

func refresh():
	for id in RECIPES:
		var cost: Dictionary = RECIPES[id].cost; var parts := []
		for r in cost: parts.append("%d %s (have %d)" % [cost[r], r, have(r)])
		rows[id][0].text = "%s\n%s" % [RECIPES[id].name, ", ".join(parts)]
		rows[id][1].disabled = not affordable(id)
		rows[id][2].text = "Place (%d)" % kit[id]; rows[id][2].disabled = kit[id] == 0

func craft(id: String):
	if not affordable(id): return
	for r in RECIPES[id].cost:
		var n: int = RECIPES[id].cost[r]
		var from_bank: int = min(n, w.bank[r]); w.bank[r] -= from_bank; w.inv[r] -= n - from_bank
	kit[id] += 1; w.sfx("ding", null, -6); refresh()

func toggle():
	if placing != "": cancel()
	elif panel.visible: close()
	else: open()

func open():
	if w.state != "playing": return
	w.state = "crafting"; panel.show(); refresh()
	var p = w.get_node("Player"); p.firing = false; p.collecting = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close():
	panel.hide(); w.state = "playing"
	if not w.touch: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func start_place(id: String):
	if kit[id] <= 0: return
	close(); placing = id; rot = 0.0
	ghost = RECIPES[id].scene.instantiate(); w.add_child(ghost)
	for mi in ghost.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = ghost_mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func cancel():
	placing = ""
	if ghost: ghost.queue_free(); ghost = null

func rotate_piece(dir := 1): rot = wrapf(rot + dir * deg_to_rad(15.0), 0.0, TAU)  # 24 angles

func _unhandled_input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_C and (w.state == "playing" or w.state == "crafting"): toggle()
		elif e.keycode == KEY_R and placing != "": rotate_piece(-1 if e.shift_pressed else 1)

func _process(_d):
	if placing == "" or not ghost: return
	var cam := get_viewport().get_camera_3d()
	var o := cam.global_position; var f := -cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(o, o + f * 30.0); q.exclude = [w.get_node("Player").get_rid()]
	var hit: Dictionary = w.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty(): ghost.hide(); valid = false; return
	var p: Vector3 = hit.position; p.x = snappedf(p.x, 0.5); p.z = snappedf(p.z, 0.5)
	p.y = _base_height(p, hit.collider)
	valid = Vector2(p.x - w.pad_pos.x, p.z - w.pad_pos.z).length() > 3.0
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
	return w.height(p.x, p.z) - 0.05

func place():
	if placing == "" or not ghost or not ghost.visible: return
	if not valid: w.toast("Can't place there", 1.5); return
	var id: String = placing; var box: AABB = boxes[id]
	var body := StaticBody3D.new(); body.add_to_group("built"); body.set_meta("kind", id)
	var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = box.size; cs.shape = sh; cs.position = box.get_center()
	body.add_child(cs)
	var m: Node3D = RECIPES[id].scene.instantiate(); body.add_child(m)
	for mi in m.find_children("*", "MeshInstance3D", true, false): mi.material_override = built_mat
	body.transform = ghost.global_transform; w.add_child(body)
	if RECIPES[id].has("script"):
		var s := Node3D.new(); s.set_script(load(RECIPES[id].script)); body.add_child(s)
	w.sfx("step", body.position, 0.0)
	kit[id] -= 1
	if kit[id] <= 0: cancel()
