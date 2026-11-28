class_name Combat
extends Node
## Spawns projectiles and resolves what happens when one hits something.
## Projectiles call on_hit(); damage only lands while the game is being played.

const ProjectileScript := preload("res://scripts/combat/projectile.gd")
const BoulderScene := preload("res://assets/models/boulder.glb")
const ROCK_GRAVITY := 14.0
const ROCK_DAMAGE := 8.0

@onready var w: World = get_parent()


## A plain glowing bolt, used by enemies and defense turrets.
func bolt(from: Vector3, dir: Vector3, speed: float, dmg: float, hostile: bool, shooter: RID, col: Color) -> void:
	var b: Projectile = ProjectileScript.new()
	var m := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.16; sm.height = 0.32; sm.radial_segments = 8; sm.rings = 4
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.albedo_color = col
	sm.material = mat; m.mesh = sm; b.add_child(m)
	b.vel = dir.normalized() * speed; b.dmg = dmg; b.hostile = hostile; b.shooter = shooter; b.tint = col; b.life = 3.0
	w.add_child(b); b.global_position = from


## A Rock Roller's rock: a chip of boulder thrown in an arc that lands on the aim point.
func rock(from: Vector3, at: Vector3, shooter: RID) -> void:
	var b: Projectile = ProjectileScript.new()
	var r: Node3D = BoulderScene.instantiate(); r.scale = Vector3.ONE * 0.3; b.add_child(r)
	Enemy.skin(r, Color.WHITE)
	var tt := clampf(from.distance_to(at) / 13.0, 0.8, 1.8)  # flight time grows with distance
	b.vel = (at - from) / tt + Vector3.UP * 0.5 * ROCK_GRAVITY * tt; b.grav = ROCK_GRAVITY
	b.spin = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	b.dmg = ROCK_DAMAGE; b.hostile = true; b.shooter = shooter; b.tint = Color(0.55, 0.45, 0.35); b.life = tt + 2.0
	w.add_child(b); b.global_position = from


## A shard of hot scrap from the Scrap Dragon's blast: a tumbling glowing chunk.
func shard(from: Vector3, dir: Vector3, speed: float, dmg: float, shooter: RID) -> void:
	var b: Projectile = ProjectileScript.new()
	var m := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.32, 0.12, 0.24)
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.55, 0.3, 0.18); mat.emission_enabled = true; mat.emission = Color(1, 0.4, 0.05); mat.emission_energy_multiplier = 1.5
	bm.material = mat; m.mesh = bm; b.add_child(m)
	b.vel = dir.normalized() * speed; b.dmg = dmg; b.hostile = true; b.shooter = shooter; b.tint = Color(1, 0.45, 0.1); b.life = 2.5
	b.spin = Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12))
	w.add_child(b); b.global_position = from


## Called by a projectile when its ray hits col at pos.
func on_hit(pos: Vector3, col: Object, b: Projectile) -> void:
	var playing := w.state == "playing"
	if col is Enemy and not b.hostile: col.hurt(b.dmg)
	if b.hostile and playing:
		if col == w.player: w.player.damage(b.dmg)
		elif col.is_in_group("defense"): col.get_meta("ctl").hurt(b.dmg)
	var target: bool = col.is_in_group("target")
	w.fx.boom(pos, 0.6 if target else 0.25)
	w.fx.sfx("boom", pos, 0.0 if target else -8.0)
	if target and playing: w.pop_balloon(col)
