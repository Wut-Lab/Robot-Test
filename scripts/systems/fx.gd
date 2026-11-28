class_name Fx
extends Node
## One-shot audio and visual effects: sound effects, explosions, sparkles, debris bits and floating text.
## Everything it spawns cleans itself up.

const SFX_DIR := "res://assets/audio/%s.wav"

var shake_amt := 0.0
var shake_t := 0.0

@onready var w: World = get_parent()


## Shakes the camera by up to amt metres for secs seconds (fading out).
func shake(amt: float, secs: float) -> void:
	shake_amt = maxf(shake_amt, amt); shake_t = maxf(shake_t, secs)


func _process(d: float) -> void:
	if shake_t <= 0: return
	var cam := get_viewport().get_camera_3d()
	shake_t -= d
	var k := shake_amt * clampf(shake_t, 0.0, 1.0)
	if shake_t <= 0: k = 0.0; shake_amt = 0.0
	if cam: cam.h_offset = randf_range(-k, k); cam.v_offset = randf_range(-k, k)


## A pale ring of air that blasts outward (the dragon's wing beat).
func gust(pos: Vector3) -> void:
	var m := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.8; tm.outer_radius = 1.0; tm.rings = 24; tm.ring_segments = 4
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.9, 0.95, 1, 0.5); mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.material = mat; m.mesh = tm; w.add_child(m); m.global_position = pos; m.scale = Vector3(1, 0.4, 1)
	var tw := create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3(12, 1.5, 12), 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.6); tw.chain().tween_callback(m.queue_free)


## Plays assets/audio/<name>.wav on the Effects bus; positional when pos is a Vector3.
func sfx(name: String, pos = null, db := 0.0) -> void:
	var p: Node
	if pos == null:
		p = AudioStreamPlayer.new()
	else:
		p = AudioStreamPlayer3D.new(); p.unit_size = 6
	p.stream = load(SFX_DIR % name); p.volume_db = db; p.bus = "Effects"
	w.add_child(p)
	if pos != null: p.global_position = pos
	p.play(); p.finished.connect(p.queue_free)


## A looping 3D sound attached to parent (thrusters, a rolling boulder, wings). Set volume_db to taste;
## at -60 dB or below it is effectively silent.
func loop(name: String, parent: Node3D, db := -12.0, reach := 35.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new(); var s: AudioStreamWAV = load(SFX_DIR % name).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_end = s.data.size() / 2
	p.stream = s; p.volume_db = db; p.unit_size = 5.0; p.max_distance = reach; p.bus = "Effects"
	parent.add_child(p); p.play(); return p


## An orange flash that swells and fades; s scales its size.
func boom(pos: Vector3, s: float) -> void:
	var m := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.5; sm.height = 1.0
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(1, 0.6, 0.15); mat.emission_enabled = true; mat.emission = Color(1, 0.5, 0.1)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat; m.mesh = sm; w.add_child(m); m.global_position = pos; m.scale = Vector3.ONE * 0.2 * s
	var tw := create_tween().set_parallel(); tw.tween_property(m, "scale", Vector3.ONE * 3.0 * s, 0.35)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.35); tw.chain().tween_callback(m.queue_free)


## A short burst of green sparks (used when the hull is repaired).
func sparkle(pos: Vector3) -> void:
	var s := CPUParticles3D.new(); s.one_shot = true; s.amount = 40; s.lifetime = 0.9; s.explosiveness = 0.85
	var q := QuadMesh.new(); q.size = Vector2(0.12, 0.12)
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.vertex_color_use_as_albedo = true; q.material = m; s.mesh = q
	s.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; s.emission_sphere_radius = 0.9
	s.direction = Vector3.UP; s.spread = 60; s.initial_velocity_min = 1.0; s.initial_velocity_max = 2.5; s.gravity = Vector3(0, 1.5, 0)
	s.scale_amount_min = 0.6; s.scale_amount_max = 1.4
	var g := Gradient.new(); g.set_color(0, Color(0.6, 1, 0.6, 1)); g.set_color(1, Color(0.2, 1, 0.4, 0)); s.color_ramp = g
	w.add_child(s); s.global_position = pos; s.emitting = true
	get_tree().create_timer(1.5).timeout.connect(s.queue_free)


## A small cube of material that flies from `from` into the drone (gathering feedback).
func bit(from: Vector3, col: Color) -> void:
	var m := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3.ONE * 0.18
	var mat := StandardMaterial3D.new(); mat.albedo_color = col; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = mat; m.mesh = bm; w.add_child(m); m.global_position = from
	m.rotation = Vector3(randf(), randf(), randf()) * TAU
	var p: Node3D = w.player
	var tw := m.create_tween()
	tw.tween_method(func(t: float): m.global_position = from.lerp(p.global_position + Vector3.UP * 0.5, t * t); m.scale = Vector3.ONE * (1.0 - t * 0.7), 0.0, 1.0, 0.45)
	tw.tween_callback(m.queue_free)


## Text that floats up from a world position and fades (e.g. "+2 wood").
func float_text(pos: Vector3, text: String, col := Color(1, 0.9, 0.2)) -> void:
	if text == "": return
	var l := Label3D.new(); l.text = text; l.font_size = 64; l.outline_size = 12
	l.modulate = col; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true
	w.add_child(l); l.global_position = pos
	var tw := create_tween().set_parallel()
	tw.tween_property(l, "global_position", pos + Vector3.UP * 2.0, 1.2)
	tw.tween_property(l, "modulate:a", 0.0, 1.2).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)
