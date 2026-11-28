class_name World
extends Node3D
## Root of the game scene. Builds the world from its seeds, owns the game state and wires the
## subsystems together. Other scripts reach shared systems through it, e.g. `w.fx.sfx("pop")`.
##
## state: "start" (title screen or click-to-continue), "playing", "menu" (paused), "over" (Game Over).

const CAP := 58.0         # highest the drone may fly
const EDGE := 108.0       # how far from the centre the drone may fly
const OBSTACLE_LAYER := 4 # physics layer 3: solid things walking enemies steer around
const TREES := 150
const ROCKS := 70
const BALLOONS := 5
const TargetScene := preload("res://assets/models/balloon_target.glb")
const SaveSystemScript := preload("res://scripts/systems/save_system.gd")

var state := "start"
var touch := DisplayServer.is_touchscreen_available() or "--touch" in OS.get_cmdline_user_args()  # --touch: test phone controls on desktop
var free_t := 0.0         # how long the mouse has been free during play; pauses the game (desktop)
var seeds := []           # [hills, ridges, mountain mask, trees/scenery]
var taken := []           # ids of trees and rocks already collected
var play_time := 0.0
var pad_pos := Vector3.ZERO
var gfx_cur := {}
var scatter := []         # grass and flower MultiMeshes
var clouds: MultiMeshInstance3D
var dust: CPUParticles3D

# subsystems (children of this node)
var terrain: Terrain
var hud: Hud
var fx: Fx
var ui: UiKit
var inventory: Inventory
var loot: Loot
var combat: Combat
var enemies: EnemySpawner
var scanner: Scanner
var music: Music
var craft: Crafting
var menu: PauseMenu
var options: OptionsMenu
var title: TitleScreen
var qbar: QuickBar
var save: SaveSystem
var gameover: GameOver
@onready var player: Player = $Player


func _enter_tree() -> void: OptionsMenu.ensure_buses()  # Music and Effects buses exist before any child plays a sound


func _ready() -> void:
	randomize()
	save = _add(SaveSystem.new(), "Save")
	var data := SaveSystem.peek(SaveSystem.slot)
	seeds = data.get("seeds", [randi(), randi(), randi(), randi()])
	terrain = _add(Terrain.new(), "Terrain"); terrain.setup(seeds)
	Trees.plant(self, terrain.height, TREES, ROCKS, int(seeds[3]))
	scatter = Scenery.scatter(self, terrain.height, int(seeds[3]) + 1)
	clouds = Scenery.clouds(self, int(seeds[3]) + 2)
	dust = Scenery.dust(self)
	_build_pad()
	fx = _add(Fx.new(), "Fx")
	ui = _add(UiKit.new(), "Ui")
	hud = _add(Hud.new(), "Hud")
	inventory = _add(Inventory.new(), "Inventory")
	loot = _add(Loot.new(), "Loot")
	combat = _add(Combat.new(), "Combat")
	enemies = _add(EnemySpawner.new(), "Enemies")
	scanner = _add(Scanner.new(), "Scanner")
	music = _add(Music.new(), "Music")
	craft = _add(Crafting.new(), "Craft")
	# menus draw on the HUD's canvas, in this order; the hit flash and crosshair go on top
	menu = _add(PauseMenu.new(), "Menu"); menu.build(hud)
	title = _add(TitleScreen.new(), "Title"); title.build(hud)
	options = _add(OptionsMenu.new(), "Options"); options.build(hud)
	qbar = _add(QuickBar.new(), "QBar"); qbar.build(hud)
	hud.add_overlays()
	if data.has("balloons"):
		for b in data.balloons: spawn_target(Vector3(b[0], b[1], b[2]))
	else:
		for i in BALLOONS: spawn_target()
	var him := _robot("Walker", "res://assets/models/companion_robot_a.glb", "Right arm", -1.0, Vector3(5, 0, 5))
	var her := _robot("Walker2", "res://assets/models/companion_robot_b.glb", "Left arm", 1.0, Vector3(4, 0, 5))
	her.leader = him; him.follower = her
	music.update(0.0, true)
	set_graphics(options.gfx_opts())
	gameover = _add(GameOver.new(), "GameOver")
	save.apply(data)
	title.boot()


func _add(n: Node, nm: String) -> Node:
	n.name = nm; add_child(n); return n


# ---- world pieces ----

## Charging pad at the start: recharges the battery, repairs the hull and stores what you carry.
func _build_pad() -> void:
	pad_pos = Vector3(0, terrain.height(0, 0), 0)
	var body := StaticBody3D.new(); body.position = pad_pos; body.collision_layer = 1 | OBSTACLE_LAYER; add_child(body)
	var cs := CollisionShape3D.new(); var sh := CylinderShape3D.new(); sh.radius = 1.8; sh.height = 0.3; cs.shape = sh; body.add_child(cs)
	var disc := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 1.8; cm.bottom_radius = 2.0; cm.height = 0.3
	var dm := StandardMaterial3D.new(); dm.albedo_color = Color(0.22, 0.24, 0.28); dm.metallic = 0.5; cm.material = dm
	disc.mesh = cm; body.add_child(disc)
	var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 1.25; tm.outer_radius = 1.45
	var rm := StandardMaterial3D.new(); rm.albedo_color = Color(0.3, 0.9, 1); rm.emission_enabled = true; rm.emission = Color(0.2, 0.8, 1); rm.emission_energy_multiplier = 2.0
	tm.material = rm; ring.mesh = tm; ring.position.y = 0.16; ring.scale.y = 0.3; body.add_child(ring)


func _robot(nm: String, path: String, arm: String, sgn: float, at: Vector3) -> CompanionRobot:
	var r := CompanionRobot.new(); r.name = nm; r.collision_layer = 2 | OBSTACLE_LAYER
	r.arm_name = arm; r.arm_sign = sgn
	var wc := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.68; cap.height = 4.05
	wc.shape = cap; wc.position.y = 2.03; r.add_child(wc)
	var wm: Node3D = load(path).instantiate(); wm.name = "Model"; wm.scale = Vector3.ONE * CompanionRobot.SIZE; r.add_child(wm)
	r.position = Vector3(at.x, terrain.height(at.x, at.z) + 1, at.z); add_child(r)
	return r


## A balloon target near the start; popping one gives starter supplies.
func spawn_target(at = null) -> void:
	var a := randf() * TAU; var r := randf_range(8, 30)
	var x := cos(a) * r; var z := sin(a) * r
	var t := StaticBody3D.new(); t.add_to_group("target"); t.collision_layer = 2
	t.position = at if at != null else Vector3(x, terrain.height(x, z) + randf_range(1.5, 5), z)
	var cs := CollisionShape3D.new(); var sh := SphereShape3D.new(); sh.radius = 0.85; cs.shape = sh; t.add_child(cs)
	var m: Node3D = TargetScene.instantiate(); m.scale = Vector3.ONE * 1.4; m.position.y = -1.4; t.add_child(m)
	var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
	ap.get_animation("Bob").loop_mode = Animation.LOOP_LINEAR; ap.play("Bob"); ap.seek(randf() * 3.0)
	t.rotation.y = randf() * TAU
	t.set_meta("base_y", t.position.y)
	add_child(t)


func pop_balloon(t: Node3D) -> void:
	fx.boom(t.global_position, 1.0); fx.sfx("ding", null, -4)
	inventory.add({"wood": randi_range(2, 4), "stone": randi_range(1, 3), "ore": randi_range(0, 1), "scrap": randi_range(1, 2)}, t.global_position + Vector3.UP * 1.2)
	t.queue_free()


## The collector beam breaks a tree or rock down: it shrinks and shakes, and bits fly to the drone.
## k is how much work this frame did; the resource is collected once its progress reaches 1.
func collect(b: Node3D, k: float, at: Vector3) -> void:
	if b.get_meta("prog") >= 1.0: return
	var give: Dictionary = b.get_meta("give")
	if give.keys().all(func(r): return inventory.room(r) <= 0): hud.deny("Inventory full! Store resources at the pad", 1.0); return
	var p: float = b.get_meta("prog") + k / b.get_meta("tough")
	b.set_meta("prog", p)
	var mm: MultiMesh = b.get_meta("mm"); var xf: Transform3D = b.get_meta("xf"); var idx: int = b.get_meta("idx")
	var col: Color = Inventory.COLORS[give.keys()[0]]
	if p >= 1.0:
		mm.set_instance_transform(idx, Transform3D(Basis().scaled(Vector3.ONE * 0.001), xf.origin))
		for i in 6: fx.bit(at + Vector3(randf_range(-1, 1), randf_range(0, 1.5), randf_range(-1, 1)), col)
		inventory.add(give, at + Vector3.UP); fx.sfx("chop" if give.has("wood") else "mine", at, -2)
		taken.append(b.get_meta("rid")); b.remove_from_group("res"); b.queue_free()
		return
	var sh := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.06
	mm.set_instance_transform(idx, Transform3D(xf.basis * (1.0 - 0.45 * p), xf.origin + sh))
	if randf() < k * 5.0: fx.bit(at, col)


## The drone's hull reached zero: Game Over. Its button reloads the last save.
func drone_lost() -> void:
	if state == "over": return
	fx.boom(player.global_position, 1.5); fx.sfx("boom"); gameover.start()


## Graphics options (from OptionsMenu.gfx_opts): shadow 0 Off..3 High, grass 10-100 %, aa 0 Off/1 2x/2 4x, dust 0/1.
func set_graphics(c: Dictionary) -> void:
	gfx_cur = c
	var sh: int = c.shadow; var sun: DirectionalLight3D = $Sun
	sun.shadow_enabled = sh > 0
	sun.directional_shadow_max_distance = [40.0, 40.0, 55.0, 90.0][sh]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if sh == 3 else DirectionalLight3D.SHADOW_ORTHOGONAL
	RenderingServer.directional_shadow_atlas_set_size([1024, 1024, 2048, 4096][sh], true)
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][c.aa]
	for mi in scatter: mi.multimesh.visible_instance_count = int(mi.multimesh.instance_count * c.grass / 100.0)
	dust.visible = c.dust > 0


## Desktop: the browser only locks the mouse after a click, so "click to continue" starts play.
func _unhandled_input(e: InputEvent) -> void:
	var press: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and not touch)
	if press and state == "start" and hud.banner.visible:
		state = "playing"; hud.banner.hide(); player.firing = false; player.cooldown = 0.3


func _process(d: float) -> void:
	if state == "playing": play_time += d
	Scenery.drift(clouds, d); dust.global_position = player.global_position
	for c in get_tree().get_nodes_in_group("target"): c.rotation.y += d * 0.3
	# losing the mouse lock (Esc, alt-tab) during play opens the pause menu
	free_t = free_t + d if (not touch and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED) else 0.0
	if state == "playing" and free_t > 0.5: menu.open()
