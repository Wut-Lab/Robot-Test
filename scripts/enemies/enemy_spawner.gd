class_name EnemySpawner
extends Node
## Spawns enemies out of sight around the drone on a timer, up to MAX_ALIVE at once.
## Each kind has a script, a Polyforge model, hit spheres and a spawn weight.

const MAX_ALIVE := 3
const INTERVAL := 35.0
const FIRST_DELAY := 30.0
const MODEL_SCALE := 1.3
const BoulderScene := preload("res://assets/models/boulder.glb")
# kind: script, model, hit spheres [centre, radius], spawn weight (scavengers are the most common)
const KINDS := {
	"scav": {"script": preload("res://scripts/enemies/scavenger.gd"), "model": preload("res://assets/models/scavenger.glb"),
		"hits": [[Vector3.ZERO, 0.8]], "weight": 2, "flying": true},
	"crab": {"script": preload("res://scripts/enemies/walking_turret.gd"), "model": preload("res://assets/models/walking_turret.glb"),
		"hits": [[Vector3(0, 1.0, 0), 0.75]], "weight": 1, "flying": false},
	"beetle": {"script": preload("res://scripts/enemies/rock_roller.gd"), "model": preload("res://assets/models/rock_roller.glb"),
		"hits": [[Vector3(0, 0.65, 0.1), 0.7], [Vector3(0, 0.8, -1.88), 0.8]], "weight": 1, "flying": false},  # body + boulder
}

var timer := FIRST_DELAY  # seconds until the next spawn attempt (saved)

@onready var w: World = get_parent()


func _process(d: float) -> void:
	if w.state != "playing": return
	timer -= d
	if timer <= 0:
		timer = INTERVAL
		if get_tree().get_nodes_in_group("enemy").size() < MAX_ALIVE: spawn()


func _random_kind() -> String:
	var total := 0
	for k in KINDS: total += KINDS[k].weight
	var roll := randi_range(1, total)
	for k in KINDS:
		roll -= KINDS[k].weight
		if roll <= 0: return k
	return "scav"


## Spawns an enemy at pos, or 45-70 m from the drone inside the world when pos is null.
## kind "" picks one at random by weight. Returns null if no spot was found.
func spawn(pos = null, kind := "") -> Enemy:
	if kind == "": kind = _random_kind()
	var def: Dictionary = KINDS[kind]
	var p: Vector3 = w.player.global_position
	for i in 10:
		var at: Vector3 = pos if pos != null else p + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(45, 70)
		if pos == null and Vector2(at.x, at.z).length() > World.EDGE - 8.0: continue
		var e: Enemy = def.script.new(); e.collision_layer = 2
		var m: Node3D = def.model.instantiate(); m.name = "Model"; m.scale = Vector3.ONE * MODEL_SCALE; e.add_child(m)
		for h in def.hits:
			var cs := CollisionShape3D.new(); var sh := SphereShape3D.new(); sh.radius = h[1]; cs.shape = sh; cs.position = h[0]; e.add_child(cs)
		if kind == "beetle":
			var b: Node3D = BoulderScene.instantiate(); b.name = "Boulder"; b.position = Vector3(0, 0.62, -1.45); m.add_child(b)
		if pos != null: e.position = at
		else: e.position = Vector3(at.x, w.terrain.height(at.x, at.z) + (6.0 if def.flying else 0.0), at.z)
		w.add_child(e); return e
	return null
