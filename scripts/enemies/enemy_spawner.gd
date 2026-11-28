class_name EnemySpawner
extends Node
## Spawns enemies out of sight around the drone on a timer, up to MAX_ALIVE at once.
## Each kind has a script, a Polyforge model, hit spheres and a spawn weight.
## Spark Moths come only at night, in swarms of 3-5 (MOTH_INTERVAL), and don't count towards MAX_ALIVE.
## The Scrap Dragon is separate: a rare flyby on its own timer (DRAGON_FIRST, then every 8-12 minutes).

const MAX_ALIVE := 3
const INTERVAL := 35.0
const NIGHT_MAX := 5          # at night more machines are out, and they come faster
const NIGHT_INTERVAL := 18.0
const MOTH_INTERVAL := 30.0   # seconds between Spark Moth swarms at night
const MOTH_MAX := 8
const FIRST_DELAY := 30.0
const MODEL_SCALE := 1.3
const BoulderScene := preload("res://assets/models/boulder.glb")
const DRAGON_FIRST := 300.0
const DRAGON_GAP := Vector2(480.0, 720.0)
const DragonScript := preload("res://scripts/enemies/scrap_dragon.gd")
const DragonModel := preload("res://assets/models/scrap_dragon.glb")
# dragon hit shapes in model units: spheres [centre, radius] for body, hips, neck and head; boxes [centre, size] for the wings
const DRAGON_HITS := [[Vector3(0, 0.1, 0.25), 0.85], [Vector3(0, 0.05, -0.95), 0.65], [Vector3(0, 0.7, 1.9), 0.45], [Vector3(0, 1.15, 3.2), 0.55]]
const DRAGON_WINGS := [[Vector3(2.6, 0.85, -0.5), Vector3(3.6, 0.5, 2.4)], [Vector3(-2.6, 0.85, -0.5), Vector3(3.6, 0.5, 2.4)]]
# kind: script, model, hit spheres [centre, radius], spawn weight (scavengers are the most common)
const KINDS := {
	"scav": {"script": preload("res://scripts/enemies/scavenger.gd"), "model": preload("res://assets/models/scavenger.glb"),
		"hits": [[Vector3.ZERO, 0.8]], "weight": 2, "flying": true},
	"crab": {"script": preload("res://scripts/enemies/walking_turret.gd"), "model": preload("res://assets/models/walking_turret.glb"),
		"hits": [[Vector3(0, 1.0, 0), 0.75]], "weight": 1, "flying": false},
	"beetle": {"script": preload("res://scripts/enemies/rock_roller.gd"), "model": preload("res://assets/models/rock_roller.glb"),
		"hits": [[Vector3(0, 0.65, 0.1), 0.7], [Vector3(0, 0.8, -1.88), 0.8]], "weight": 1, "flying": false},  # body + boulder
	"moth": {"script": preload("res://scripts/enemies/spark_moth.gd"), "model": preload("res://assets/models/spark_moth.glb"),
		"hits": [[Vector3.ZERO, 0.6]], "weight": 0, "flying": true, "scale": 1.6},  # night only, in swarms (spawn_moths)
}

var timer := FIRST_DELAY  # seconds until the next spawn attempt (saved)
var dragon_t := DRAGON_FIRST  # seconds until the next dragon flyby (saved)
var dragon: ScrapDragon
var moth_t := 10.0            # seconds of night until the next swarm

@onready var w: World = get_parent()


func _process(d: float) -> void:
	if w.state != "playing": return
	timer -= d
	if timer <= 0:
		var night: bool = w.daynight.night
		timer = NIGHT_INTERVAL if night else INTERVAL
		if get_tree().get_nodes_in_group("enemy").filter(func(e): return e.kind not in ["dragon", "moth"]).size() < (NIGHT_MAX if night else MAX_ALIVE): spawn()
	if w.daynight.night:
		moth_t -= d
		if moth_t <= 0:
			moth_t = MOTH_INTERVAL
			if get_tree().get_nodes_in_group("enemy").filter(func(e): return e.kind == "moth").size() <= MOTH_MAX - 3: spawn_moths()
	dragon_t -= d
	if dragon_t <= 0:
		dragon_t = randf_range(DRAGON_GAP.x, DRAGON_GAP.y)
		if not is_instance_valid(dragon): spawn_dragon()


## A swarm of 3-5 Spark Moths, out of sight 35-50 m from the drone.
func spawn_moths() -> Array:
	var p: Vector3 = w.player.global_position; var out := []
	for i in 10:
		var c := p + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(35, 50)
		if Vector2(c.x, c.z).length() > World.EDGE - 8.0: continue
		for k in randi_range(3, 5):
			var at := c + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)); at.y = w.terrain.height(at.x, at.z) + randf_range(4, 7)
			var e := spawn(at, "moth")
			if e: out.append(e)
		break
	return out


## Sends the Scrap Dragon on a flyby past the drone.
func spawn_dragon() -> ScrapDragon:
	var e: ScrapDragon = DragonScript.new(); e.collision_layer = 2
	var m: Node3D = DragonModel.instantiate(); m.name = "Model"; m.scale = Vector3.ONE * ScrapDragon.SCALE; e.add_child(m)
	for h in DRAGON_HITS:
		var cs := CollisionShape3D.new(); var sh := SphereShape3D.new(); sh.radius = h[1] * ScrapDragon.SCALE; cs.shape = sh; cs.position = h[0] * ScrapDragon.SCALE; e.add_child(cs)
	for h in DRAGON_WINGS:
		var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = h[1] * ScrapDragon.SCALE; cs.shape = sh; cs.position = h[0] * ScrapDragon.SCALE; e.add_child(cs)
	w.add_child(e); e.begin_pass(); dragon = e
	return e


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
		var m: Node3D = def.model.instantiate(); m.name = "Model"; m.scale = Vector3.ONE * def.get("scale", MODEL_SCALE); e.add_child(m)
		for h in def.hits:
			var cs := CollisionShape3D.new(); var sh := SphereShape3D.new(); sh.radius = h[1]; cs.shape = sh; cs.position = h[0]; e.add_child(cs)
		if kind == "beetle":
			var b: Node3D = BoulderScene.instantiate(); b.name = "Boulder"; b.position = Vector3(0, 0.62, -1.45); m.add_child(b)
		if pos != null: e.position = at
		else: e.position = Vector3(at.x, w.terrain.height(at.x, at.z) + (6.0 if def.flying else 0.0), at.z)
		w.add_child(e); return e
	return null
