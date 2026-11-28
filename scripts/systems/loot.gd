class_name Loot
extends Node
## Loot dropped by defeated enemies. Pieces bounce out, spin on the ground and are pulled into the drone
## when it flies close (if there is room). Loot on the ground is saved with the game.

const BONUS_CHANCE := 0.1     # each enemy rolls separately for a Battery Pack and a Repair Kit
const PICKUP_RANGE := 1.5
const MAGNET_RANGE := 7.0

@onready var w: World = get_parent()


## An enemy's loot: n of id, plus a 10% chance each of a Battery Pack and a Repair Kit.
func enemy_drop(pos: Vector3, id: String, n: int) -> void:
	drop(pos, id, n)
	if randf() < BONUS_CHANCE: drop(pos, "battery", 1)
	if randf() < BONUS_CHANCE: drop(pos, "repair", 1)


## Drops n pickups of id at pos. With bounce off they appear where they are (used when loading a save).
func drop(pos: Vector3, id: String, n: int, bounce := true) -> void:
	for i in n:
		var m := MeshInstance3D.new(); var mat := StandardMaterial3D.new()
		match id:
			"ore":
				var sm := SphereMesh.new(); sm.radius = 0.22; sm.height = 0.4; sm.radial_segments = 5; sm.rings = 2
				m.mesh = sm; mat.albedo_color = Inventory.COLORS.ore; mat.metallic = 0.5
			"stone":
				var sm := SphereMesh.new(); sm.radius = 0.25; sm.height = 0.38; sm.radial_segments = 6; sm.rings = 3
				m.mesh = sm; mat.albedo_color = Inventory.COLORS.stone; mat.roughness = 1.0
			"battery":
				var cm := CylinderMesh.new(); cm.top_radius = 0.14; cm.bottom_radius = 0.14; cm.height = 0.42; cm.radial_segments = 10
				m.mesh = cm; mat.albedo_color = Color(0.3, 0.85, 1); m.rotation.z = 0.5
			"repair":
				var bm := BoxMesh.new(); bm.size = Vector3(0.4, 0.26, 0.3); m.mesh = bm; mat.albedo_color = Color(0.35, 1, 0.5)
			_:  # scrap
				var bm := BoxMesh.new(); bm.size = Vector3(0.35, 0.2, 0.3); m.mesh = bm; mat.albedo_color = Inventory.COLORS.scrap; mat.metallic = 0.6
		mat.emission_enabled = true; mat.emission = mat.albedo_color * (0.8 if id in Inventory.USABLE else 0.4)
		m.material_override = mat; m.set_meta("id", id); m.add_to_group("pickup"); w.add_child(m); m.global_position = pos
		if not bounce: continue
		var land := pos + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)); land.y = w.terrain.height(land.x, land.z) + 0.4
		m.set_meta("landing", true)  # the magnet waits until it has landed, so the bounce tween isn't fought
		var tw := m.create_tween()
		tw.tween_property(m, "global_position", land, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_callback(m.remove_meta.bind("landing"))


## [[id, x, y, z], ...] for the save file.
func snapshot() -> Array:
	var out := []
	for m in get_tree().get_nodes_in_group("pickup"):
		if m.is_queued_for_deletion(): continue
		out.append([m.get_meta("id"), m.position.x, m.position.y, m.position.z])
	return out


func _process(d: float) -> void:
	var pl: Node3D = w.player
	for m in get_tree().get_nodes_in_group("pickup"):
		m.rotation.y += d * 2.0
		if m.has_meta("landing") or m.is_queued_for_deletion(): continue
		var id: String = m.get_meta("id", "scrap")
		if w.inventory.room(id) <= 0: continue
		var dist: float = m.global_position.distance_to(pl.global_position)
		if dist < PICKUP_RANGE:
			if w.inventory.is_resource(id): w.inventory.add({id: 1}, m.global_position + Vector3.UP)
			else: w.inventory.add_item(id, m.global_position + Vector3.UP)
			w.fx.sfx("pop", null, -8); m.queue_free()
		elif dist < MAGNET_RANGE:
			m.global_position = m.global_position.move_toward(pl.global_position, d * 12.0)
