class_name HomeBase
extends Node
## The player's home base: the one Charging Port. Landing on it recharges the battery, slowly repairs
## the hull and stores what the drone carries. A tall light beacon marks it from far away.
## A world starts with a port at the centre. Building a new port makes it home, and the old one
## breaks down, dropping a random half of its materials (they vanish after DROP_LIFE seconds).

const DROP_LIFE := 300.0
const BEACON_HEIGHT := 70.0

var port: StaticBody3D
var beacon: MeshInstance3D
var beacon_mat: StandardMaterial3D
var lamp: OmniLight3D       # lights up the base at night
var dark := 0.0

@onready var w: World = get_parent()


func _ready() -> void:
	beacon = MeshInstance3D.new(); var cm := CylinderMesh.new()
	cm.top_radius = 0.08; cm.bottom_radius = 0.35; cm.height = BEACON_HEIGHT; cm.radial_segments = 8; cm.rings = 1
	cm.cap_top = false; cm.cap_bottom = false
	beacon_mat = StandardMaterial3D.new(); beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; beacon_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beacon_mat.albedo_color = Color(0.25, 0.8, 1.0, 0.35); beacon_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.material = beacon_mat; beacon.mesh = cm; beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beacon)
	lamp = OmniLight3D.new(); lamp.omni_range = 18.0; lamp.omni_attenuation = 1.2; lamp.light_color = Color(0.55, 0.9, 1.0)
	add_child(lamp); lamp.hide()


## Night lighting from DayNight: dark 0 (day) .. 1 (full night).
func set_lamp(d: float) -> void:
	dark = d; lamp.light_energy = d * 2.5; lamp.visible = d > 0.01


## After the save is applied: the saved port is home; a new world (or an old save) gets one at the centre.
func setup() -> void:
	for b in get_tree().get_nodes_in_group("built"):
		if b.get_meta("kind") != "port": continue
		if port == null: port = b
		else: b.queue_free()  # only ever one
	if port == null:
		port = w.craft.spawn_piece("port", Transform3D(Basis(), Vector3(0, w.terrain.height(0, 0) - 0.05, 0)))
	_move_home()


## A newly built port becomes home; the old one breaks down.
func replace(new_port: StaticBody3D) -> void:
	var old := port
	port = new_port; _move_home()
	if old == null or not is_instance_valid(old): return
	var at := old.global_position + Vector3.UP * 0.6
	w.fx.boom(at, 1.8); w.fx.sfx("boom", at)
	var parts := []  # one entry per unit of material, e.g. ["copper", "copper", ..., "stone"]
	var cost: Dictionary = Crafting.RECIPES.port.cost
	for k in cost:
		for i in cost[k]: parts.append(k)
	parts.shuffle()
	for i in roundi(parts.size() * 0.5): w.loot.drop(at, parts[i], 1, true, DROP_LIFE)
	old.queue_free()
	w.hud.toast("New home base! The old Charging Port broke down; grab its parts within 5 minutes", 4.0)


func _move_home() -> void:
	w.pad_pos = port.position
	beacon.global_position = port.position + Vector3.UP * (BEACON_HEIGHT / 2 + 0.3)
	lamp.global_position = port.position + Vector3.UP * 3.5


func _process(_d: float) -> void:
	beacon_mat.albedo_color.a = (0.25 + 0.12 * sin(Time.get_ticks_msec() * 0.003)) * (1.0 + 0.8 * dark)  # a slow pulse, brighter at night
