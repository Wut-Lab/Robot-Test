class_name Lake
extends Node3D
## The water the Terrain carves out: one mesh for the lake and stream surfaces, reeds along the banks,
## lily pads out on the lake, and lapping and babbling sounds that follow the drone along the shore.
## Three draw calls in all (water, reeds, lily pads).

const REEDS := 260
const LILIES := 46

var t: Terrain
var lap: AudioStreamPlayer3D
var babble: AudioStreamPlayer3D

@onready var w: World = get_parent()


func setup(terrain: Terrain, seed: int) -> void:
	t = terrain
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	var water := MeshInstance3D.new(); water.name = "Water"; water.mesh = _water_mesh()
	var m := ShaderMaterial.new(); m.shader = preload("res://assets/shaders/water.gdshader"); water.material_override = m
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(water)
	_plants(rng)
	lap = _sound("lake_lap", -6.0, 30.0)
	babble = _sound("stream", -8.0, 22.0)


func _process(_d: float) -> void:
	if w == null or w.player == null: return
	var p := w.player.global_position
	# each sound sits on the nearest bit of shore or stream, so the whole lake sounds wide
	var off := Vector2(p.x, p.z) - t.lake_center
	var s := t.lake_center + off.limit_length(Terrain.LAKE_R)
	lap.global_position = Vector3(s.x, Terrain.WATER_Y + 0.3, s.y)
	var best := Vector2.ZERO; var bd := INF; var by := Terrain.WATER_Y
	for i in t.stream_pts.size():
		var dd := t.stream_pts[i].distance_squared_to(Vector2(p.x, p.z))
		if dd < bd: bd = dd; best = t.stream_pts[i]; by = t.stream_surf[i]
	babble.global_position = Vector3(best.x, by + 0.3, best.y)


func _sound(file: String, db: float, reach: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new(); var s: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % file); s.loop = true
	a.stream = s; a.bus = "Effects"; a.volume_db = db; a.unit_size = 6.0; a.max_distance = reach
	a.attenuation_filter_cutoff_hz = 20500.0  # no muffling, the lowpass is costly on the web
	add_child(a); a.play(); return a


## Lake: a grid over the bowl, keeping only the cells that dip below the water. Stream: a ribbon
## along its path, three vertices across. COLOR.a is depth; UV.y marks the stream so it flows.
func _water_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := t.lake_center; var half := Terrain.LAKE_R * 1.75; var cell := 1.5
	var n := int(ceil(half * 2.0 / cell))
	var join := Terrain.LAKE_R * 1.15  # past this the stream ribbon takes over
	for i in n:
		for j in n:
			var x0 := c.x - half + i * cell; var z0 := c.y - half + j * cell
			var mid := Vector2(x0 + cell * 0.5, z0 + cell * 0.5)
			var hs := [t.height(x0, z0), t.height(x0 + cell, z0), t.height(x0, z0 + cell), t.height(x0 + cell, z0 + cell)]
			if hs.min() > Terrain.WATER_Y + 0.05: continue
			if t._lake_d(mid.x, mid.y) > Terrain.LAKE_R * 1.35: continue  # low ground past the beach stays dry
			if mid.distance_to(c) > join and t._stream_box.has_point(mid) and t._stream_nearest(mid)[0] < Terrain.STREAM_W * 2.0: continue
			var v := [Vector2(x0, z0), Vector2(x0 + cell, z0), Vector2(x0, z0 + cell), Vector2(x0 + cell, z0 + cell)]
			for k in [0, 1, 2, 1, 3, 2]:
				st.set_color(Color(1, 1, 1, clampf((Terrain.WATER_Y - hs[k]) / 2.0, 0, 1)))
				st.set_uv(Vector2.ZERO); st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(v[k].x, Terrain.WATER_Y, v[k].y))
	var pts := t.stream_pts; var surf := t.stream_surf
	var along := 0.0; var ww := Terrain.STREAM_W * 1.15
	for i in pts.size() - 1:
		var a := pts[i]; var b := pts[i + 1]
		along += a.distance_to(b)
		if b.distance_to(c) < join: continue
		var ta := ((pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)])).normalized()
		var tb := ((pts[mini(i + 2, pts.size() - 1)] - a)).normalized()
		var sa := Vector2(-ta.y, ta.x) * ww; var sb := Vector2(-tb.y, tb.x) * ww
		var ya := surf[i]; var yb := surf[i + 1]
		var ua := along - a.distance_to(b); var ub := along
		var row_a := [[a - sa, 0.0], [a, 0.3], [a + sa, 0.0]]; var row_b := [[b - sb, 0.0], [b, 0.3], [b + sb, 0.0]]
		for k in 2:
			for q in [[row_a, k, ya, ua], [row_b, k, yb, ub], [row_a, k + 1, ya, ua], [row_b, k, yb, ub], [row_b, k + 1, yb, ub], [row_a, k + 1, ya, ua]]:
				var vtx = q[0][q[1]]
				st.set_color(Color(1, 1, 1, vtx[1])); st.set_uv(Vector2(q[3], 1.0)); st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(vtx[0].x, q[2], vtx[0].y))
	return st.commit()


func _plants(rng: RandomNumberGenerator) -> void:
	var reeds := []; var lilies := []
	for i in REEDS * 6:
		if reeds.size() >= REEDS: break
		var p: Vector2
		if i % 3 == 0 and t.stream_pts.size() > 1:
			p = t.stream_pts[rng.randi() % t.stream_pts.size()] + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2.0, 4.0)
		else:
			p = t.lake_center + Vector2.from_angle(rng.randf() * TAU) * Terrain.LAKE_R * rng.randf_range(0.8, 1.3)
		var y := t.height(p.x, p.y)
		var wt := t.wet(p.x, p.y)
		if wt < 0.25 or wt > 0.95 or y < Terrain.WATER_Y - 0.5: continue
		var s := rng.randf_range(0.7, 1.3)
		reeds.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.25), s)), Vector3(p.x, y - 0.1, p.y)))
	for i in LILIES * 8:
		if lilies.size() >= LILIES: break
		var p := t.lake_center + Vector2.from_angle(rng.randf() * TAU) * Terrain.LAKE_R * sqrt(rng.randf()) * 0.95
		var depth := Terrain.WATER_Y - t.height(p.x, p.y)
		if depth < 0.4 or depth > 2.4: continue
		var s := rng.randf_range(0.6, 1.2)
		lilies.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(p.x, Terrain.WATER_Y + 0.03, p.y)))
	Scenery._mm(self, _reed_clump(rng), reeds, Scenery.wind_material(0.1, 1.6))
	Scenery._mm(self, _lily(rng), lilies, Scenery.wind_material(0.0, 1.0))


static func _reed_clump(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 7:
		var base := Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25))
		var hgt := rng.randf_range(1.0, 1.8)
		var lean := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
		var side := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * PI) * 0.035
		var col := Color(0.3, 0.5, 0.2).lerp(Color(0.5, 0.55, 0.25), rng.randf())
		var top := base + lean + Vector3.UP * hgt
		st.set_color(col.darkened(0.3)); st.add_vertex(base - side); st.add_vertex(base + side)
		st.set_color(col); st.add_vertex(top)
		if k % 3 == 0:  # a cattail head on some stems
			var c := base + lean * 0.8 + Vector3.UP * hgt * 0.8
			var brown := Color(0.42, 0.26, 0.14)
			for f in 3:
				var a := Vector3.RIGHT.rotated(Vector3.UP, f * TAU / 3) * 0.06
				var b := Vector3.RIGHT.rotated(Vector3.UP, (f + 1) * TAU / 3) * 0.06
				st.set_color(brown); st.add_vertex(c + a); st.add_vertex(c + b); st.add_vertex(c + b + Vector3.UP * 0.22)
				st.add_vertex(c + a); st.add_vertex(c + b + Vector3.UP * 0.22); st.add_vertex(c + a + Vector3.UP * 0.22)
	st.generate_normals(); return st.commit()


static func _lily(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 9; var notch := 0.5  # pie slice cut out of the pad
	var green := Color(0.25, 0.52, 0.22)
	for i in segs:
		var a0 := notch + (TAU - notch) * i / segs; var a1 := notch + (TAU - notch) * (i + 1) / segs
		st.set_color(green.lightened(rng.randf() * 0.08))
		st.add_vertex(Vector3.ZERO); st.add_vertex(Vector3(cos(a1), 0, sin(a1)) * 0.55); st.add_vertex(Vector3(cos(a0), 0, sin(a0)) * 0.55)
	var pink := Color(1.0, 0.62, 0.78)
	for k in 5:  # a small pink flower on top
		var a := k * TAU / 5
		var tip := Vector3(cos(a), 0.9, sin(a)) * 0.16 + Vector3(0.12, 0.02, 0.1)
		var l := Vector3(cos(a - 0.5), 0, sin(a - 0.5)) * 0.05 + Vector3(0.12, 0.03, 0.1)
		var r := Vector3(cos(a + 0.5), 0, sin(a + 0.5)) * 0.05 + Vector3(0.12, 0.03, 0.1)
		st.set_color(pink); st.add_vertex(l); st.add_vertex(tip); st.add_vertex(r)
	st.generate_normals(); return st.commit()
