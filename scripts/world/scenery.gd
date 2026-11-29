# Ground scatter (grass, flowers, pebbles), drifting clouds and dust in the air.
# Each kind is a single MultiMesh, so the whole lot adds only a handful of draw calls.
class_name Scenery

static func _blade_tuft(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var a := rng.randf() * TAU; var side := Vector3(cos(a), 0, sin(a)) * 0.06
		var off := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
		var top := off + Vector3(rng.randf_range(-0.15, 0.15), rng.randf_range(0.35, 0.6), rng.randf_range(-0.15, 0.15))
		var base := Color(0.2, 0.42, 0.16); var tip := Color(0.55, 0.78, 0.32).lerp(Color(0.78, 0.8, 0.4), rng.randf() * 0.4)
		st.set_normal(Vector3.UP)
		st.set_color(base); st.add_vertex(off - side); st.set_color(base); st.add_vertex(off + side); st.set_color(tip); st.add_vertex(top)
		st.set_color(base); st.add_vertex(off + side); st.set_color(base); st.add_vertex(off - side); st.set_color(tip); st.add_vertex(top)
	return st.commit()

static func _flowers(rng: RandomNumberGenerator, cols: Array) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var p := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3)); var hgt := rng.randf_range(0.25, 0.45)
		var stem := Color(0.25, 0.5, 0.2); var top := p + Vector3(0, hgt, 0)
		st.set_normal(Vector3.UP)
		for v in [p + Vector3(-0.02, 0, 0), p + Vector3(0.02, 0, 0), top]: st.set_color(stem); st.add_vertex(v)
		for v in [p + Vector3(0.02, 0, 0), p + Vector3(-0.02, 0, 0), top]: st.set_color(stem); st.add_vertex(v)
		var c: Color = cols[rng.randi() % cols.size()]; var r := 0.09
		for k in 5:  # little star of petals facing up
			var a0 := k * TAU / 5.0; var a1 := a0 + TAU / 10.0
			st.set_color(c.lightened(0.25)); st.add_vertex(top + Vector3(0, 0.02, 0))
			st.set_color(c); st.add_vertex(top + Vector3(cos(a1) * r * 0.5, 0, sin(a1) * r * 0.5))
			st.set_color(c); st.add_vertex(top + Vector3(cos(a0) * r, 0, sin(a0) * r))
			st.set_color(c); st.add_vertex(top + Vector3(cos(a0) * r, 0, sin(a0) * r))
			st.set_color(c); st.add_vertex(top + Vector3(cos(a0 - TAU / 10.0) * r * 0.5, 0, sin(a0 - TAU / 10.0) * r * 0.5))
			st.set_color(c.lightened(0.25)); st.add_vertex(top + Vector3(0, 0.02, 0))
	return st.commit()

static func _blob(st: SurfaceTool, c: Vector3, r: Vector3, rng: RandomNumberGenerator, col: Color, bottom: Color):
	var sm := SphereMesh.new(); sm.radial_segments = 7; sm.rings = 4; sm.radius = 1; sm.height = 2
	var arr := sm.get_mesh_arrays(); var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in range(0, idx.size(), 3):
		var tri := []
		for j in 3:
			var p: Vector3 = v[idx[i + j]]
			tri.append(c + p * r * rng.randf_range(0.92, 1.05))
		var nrm: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
		var cc := bottom.lerp(col, clampf((tri[0].y - c.y) / r.y * 0.5 + 0.6, 0, 1))
		st.set_normal(-nrm)
		for p in [tri[0], tri[2], tri[1]]: st.set_color(cc); st.add_vertex(p)

static func _cloud(rng: RandomNumberGenerator, rocky := false) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if rocky:
		_blob(st, Vector3.ZERO, Vector3(0.18, 0.1, 0.15), rng, Color(0.58, 0.56, 0.52), Color(0.42, 0.4, 0.37))
	else:
		for i in rng.randi_range(4, 6):
			var c := Vector3(rng.randf_range(-7, 7), rng.randf_range(0, 2), rng.randf_range(-3, 3))
			var s := rng.randf_range(2.5, 4.5)
			_blob(st, c, Vector3(s * 1.3, s * 0.7, s), rng, Color(1, 1, 1), Color(0.78, 0.82, 0.9))
	return st.commit()

## Vertex-coloured material whose vertices sway in the wind; reach is the height of full sway.
static func wind_material(sway: float, reach: float) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = preload("res://assets/shaders/wind.gdshader")
	m.set_shader_parameter("sway", sway); m.set_shader_parameter("reach", reach); return m

static func _mm(parent: Node3D, mesh: Mesh, xfs: Array, mat: Material, shadows := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mesh; mm.instance_count = xfs.size()
	for i in xfs.size(): mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mat
	if not shadows: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi); return mi

static func scatter(parent: Node3D, height: Callable, seed: int, wet := Callable()) -> Array:
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	var grass := []; var flowers := [[], []]; var pebbles := []
	for i in 9000:
		# denser close to the base, thinning out toward the edge of the map
		var p := Vector2.from_angle(rng.randf() * TAU) * 112.0 * sqrt(rng.randf()) * (0.4 if i < 2500 else 1.0)
		if p.length() < 4.5: continue  # keep the pad clear
		var y: float = height.call(p.x, p.y)
		if y > 7.5: continue  # rock and snow up the mountains
		if wet.is_valid() and wet.call(p.x, p.y) > 0.3: continue  # sand and water by the lake (reeds grow there)
		var slope: float = abs(height.call(p.x + 1, p.y) - height.call(p.x - 1, p.y)) + abs(height.call(p.x, p.y + 1) - height.call(p.x, p.y - 1))
		if slope > 2.2: continue
		var s := rng.randf_range(0.7, 1.4)
		var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s)), Vector3(p.x, y - 0.05, p.y))
		var r := rng.randf()
		if r < 0.86: grass.append(t)
		elif r < 0.95: flowers[rng.randi() % 2].append(t)
		else: pebbles.append(t.scaled_local(Vector3.ONE * rng.randf_range(1.5, 3.5)))
	# shuffled so the graphics setting can show a fraction of each spread evenly over the map
	for a in [grass, flowers[0], flowers[1]]:
		for i in range(a.size() - 1, 0, -1):
			var j := rng.randi() % (i + 1); var tmp = a[i]; a[i] = a[j]; a[j] = tmp
	var out := []
	out.append(_mm(parent, _blade_tuft(rng), grass, wind_material(0.12, 0.5)))
	out.append(_mm(parent, _flowers(rng, [Color(1, 0.95, 0.4), Color(1, 1, 1), Color(1, 0.55, 0.2)]), flowers[0], wind_material(0.08, 0.4)))
	out.append(_mm(parent, _flowers(rng, [Color(0.95, 0.45, 0.7), Color(0.65, 0.5, 1), Color(0.4, 0.7, 1)]), flowers[1], wind_material(0.08, 0.4)))
	_mm(parent, _cloud(rng, true), pebbles, wind_material(0.0, 1.0))
	return out

static func clouds(parent: Node3D, seed: int) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	var xfs := []
	for i in 16:
		var s := rng.randf_range(1.2, 2.4)
		xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)).scaled(Vector3.ONE * s), Vector3(rng.randf_range(-160, 160), rng.randf_range(85, 110), rng.randf_range(-160, 160))))
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.roughness = 1.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED  # soft white puffs with a grey-blue underside baked in
	return _mm(parent, _cloud(rng), xfs, m)

static func drift(mi: MultiMeshInstance3D, d: float):  # clouds slide with the wind and wrap round
	var mm := mi.multimesh
	for i in mm.instance_count:
		var t := mm.get_instance_transform(i); t.origin.x += d * (2.0 + (i % 3) * 0.6)
		if t.origin.x > 170: t.origin.x -= 340
		mm.set_instance_transform(i, t)

static func dust(parent: Node3D) -> CPUParticles3D:
	var p := CPUParticles3D.new(); p.amount = 70; p.lifetime = 7.0; p.preprocess = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; p.emission_box_extents = Vector3(22, 7, 22)
	p.direction = Vector3(1, 0.2, 0.3); p.spread = 40; p.initial_velocity_min = 0.2; p.initial_velocity_max = 0.7; p.gravity = Vector3.ZERO
	var q := QuadMesh.new(); q.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; m.vertex_color_use_as_albedo = true; q.material = m; p.mesh = q
	var g := Gradient.new(); g.set_color(0, Color(1, 0.95, 0.8, 0)); g.set_color(1, Color(1, 0.95, 0.8, 0)); g.add_point(0.3, Color(1, 0.97, 0.85, 0.55)); g.add_point(0.7, Color(1, 0.97, 0.85, 0.55))
	p.color_ramp = g; p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p); return p
