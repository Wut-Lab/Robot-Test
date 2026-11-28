class_name Scanner
extends Node
## Scan pulse (F / SCAN): a ring sweeps out from the drone and tags the nearest resources of each
## kind and every enemy in range, with name and distance, for a few seconds.

const RANGE := 70.0
const COOLDOWN := 8.0
const BATTERY_COST := 4.0
const PER_RESOURCE := 3   # tags per resource kind

var cooldown := 0.0

@onready var w: World = get_parent()


func _process(d: float) -> void:
	if w.state == "playing": cooldown -= d


func scan() -> void:
	var p: Player = w.player
	if cooldown > 0: w.hud.deny("Scanner recharging (%ds)" % ceili(cooldown), 1.0); return
	if p.battery < BATTERY_COST: w.hud.deny("Not enough battery to scan", 1.5); return
	p.battery -= BATTERY_COST; cooldown = COOLDOWN; w.fx.sfx("scan", null, -8)
	var o: Vector3 = p.global_position
	_ring(o)
	var found := {"wood": [], "stone": [], "ore": [], "pile": [], "enemy": [], "home": []}
	for b in get_tree().get_nodes_in_group("res"):
		var dist: float = b.global_position.distance_to(o)
		if dist < RANGE: found[b.get_meta("scan_as", b.get_meta("give").keys()[0])].append([dist, b.global_position + Vector3.UP * 3, ""])
	for e in get_tree().get_nodes_in_group("enemy"):
		var dist: float = e.global_position.distance_to(o)
		if dist < RANGE: found.enemy.append([dist, e.global_position + Vector3.UP * 2.0, e.label])
	found.home.append([w.pad_pos.distance_to(o), w.pad_pos + Vector3.UP * 3, "HOME"])  # home is always tagged, however far
	var cols := {"wood": Inventory.COLORS.wood, "stone": Inventory.COLORS.stone, "ore": Inventory.COLORS.ore, "pile": Inventory.COLORS.copper,
		"enemy": Color(1, 0.3, 0.25), "home": Color(0.3, 0.9, 1)}
	for k in found:
		found[k].sort_custom(func(a, b): return a[0] < b[0])
		for hit in found[k].slice(0, 99 if k == "enemy" else PER_RESOURCE):
			var name: String = hit[2] if hit[2] != "" else ("SCRAP PILE" if k == "pile" else k.to_upper())
			_tag(hit[1], "%s %dm" % [name, roundi(hit[0])], cols[k], minf(hit[0], RANGE) / 60.0)  # tags pop in as the ring passes


func _ring(o: Vector3) -> void:
	var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.96; tm.outer_radius = 1.0; tm.rings = 48; tm.ring_segments = 4
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.4, 0.95, 1, 0.8); mat.no_depth_test = true; tm.material = mat; ring.mesh = tm
	w.add_child(ring); ring.global_position = o; ring.scale = Vector3(1, 0.3, 1)
	var tw := create_tween().set_parallel(); tw.tween_property(ring, "scale", Vector3(RANGE, 20, RANGE), 1.2).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 1.2); tw.chain().tween_callback(ring.queue_free)


func _tag(pos: Vector3, text: String, col: Color, delay: float) -> void:
	var l := Label3D.new(); l.text = text; l.modulate = col; l.outline_modulate = Color(0, 0, 0, 0.8); l.outline_size = 10
	l.font_size = 40; l.pixel_size = 0.0012; l.fixed_size = true; l.no_depth_test = true; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	w.add_child(l); l.global_position = pos; l.scale = Vector3.ZERO
	var tw := create_tween(); tw.tween_interval(delay); tw.tween_callback(func(): w.fx.sfx("ping", null, -18))
	tw.tween_property(l, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(6.0); tw.tween_property(l, "modulate:a", 0.0, 0.8); tw.tween_callback(l.queue_free)
