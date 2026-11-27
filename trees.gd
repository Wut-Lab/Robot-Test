# Procedural low-poly trees: a layered pine and a round broadleaf.
# Each tree is one vertex-coloured mesh so many can be drawn cheaply with MultiMesh.
class_name Trees

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color):
	var nrm := (b - a).cross(c - a).normalized()
	st.set_normal(nrm)
	for v in [a, b, c]:
		st.set_color(col); st.add_vertex(v)

static func _quad(st, a, b, c, d, col):
	_tri(st, a, b, c, col); _tri(st, a, c, d, col)

static func _shade(rng: RandomNumberGenerator, c: Color, amt := 0.06) -> Color:
	var k := rng.randf_range(-amt, amt)
	return Color(clamp(c.r + k, 0, 1), clamp(c.g + k * 1.3, 0, 1), clamp(c.b + k * 0.6, 0, 1))

# Tapered, slightly bent trunk with a root flare and bark-coloured facets.
static func _trunk(st, rng, base: Vector3, top: Vector3, r0: float, r1: float, segs: int, col: Color, sides := 7, bend := 0.25):
	var rings := []
	var off := Vector3(rng.randf_range(-bend, bend), 0, rng.randf_range(-bend, bend))
	for i in segs + 1:
		var t := float(i) / segs
		var c: Vector3 = base.lerp(top, t) + off * sin(t * PI)
		var r := lerpf(r0, r1, t) * (1.0 + (0.45 if i == 0 else 0.0))
		var ring := []
		for k in sides:
			var a := TAU * k / sides + i * 0.3
			var rr: float = r * rng.randf_range(0.88, 1.08)
			ring.append(c + Vector3(cos(a) * rr, 0, sin(a) * rr))
		rings.append(ring)
	for i in segs:
		for k in sides:
			var k2 := (k + 1) % sides
			_quad(st, rings[i][k], rings[i + 1][k], rings[i + 1][k2], rings[i][k2], _shade(rng, col, 0.05))
	return rings[segs]

static func pine(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hgt := rng.randf_range(7.0, 9.5)
	_trunk(st, rng, Vector3.ZERO, Vector3(0, hgt * 0.55, 0), 0.32, 0.16, 3, Color(0.36, 0.24, 0.15), 7, 0.08)
	var tiers := 6
	var dark := Color(0.09, 0.30, 0.17); var light := Color(0.22, 0.50, 0.26)
	for i in tiers:
		var t := float(i) / (tiers - 1)
		var y0 := lerpf(1.6, hgt * 0.78, t)
		var rad := lerpf(2.4, 0.75, t) * rng.randf_range(0.9, 1.1)
		var tip := y0 + lerpf(2.6, 1.7, t)
		var col := dark.lerp(light, t * 0.8)
		var n := 12
		var apex := Vector3(rng.randf_range(-0.08, 0.08), tip, rng.randf_range(-0.08, 0.08))
		var rim := []; var inner := []
		for k in n:
			var a := TAU * k / n + i * 0.5
			var r: float = rad * (1.0 if k % 2 == 0 else 0.72) * rng.randf_range(0.9, 1.1)
			# branch tips droop below the tier's base
			var y: float = y0 - (0.35 if k % 2 == 0 else 0.0) + rng.randf_range(-0.08, 0.08)
			rim.append(Vector3(cos(a) * r, y, sin(a) * r))
			inner.append(Vector3(cos(a) * r * 0.35, y0 + 0.35, sin(a) * r * 0.35))
		for k in n:
			var k2 := (k + 1) % n
			_tri(st, apex, rim[k2], rim[k], _shade(rng, col.lightened(0.08 if k % 3 == 0 else 0.0)))
			_quad(st, rim[k], rim[k2], inner[k2], inner[k], _shade(rng, col.darkened(0.35)))
	_tri(st, Vector3(0, hgt * 0.78 + 1.6, 0), Vector3(0.18, hgt * 0.78 + 2.6, 0), Vector3(-0.1, hgt * 0.78 + 1.6, 0.15), light)
	return st.commit()

# Lumpy, faceted ball for leaf clumps (subdivided icosahedron with noise).
static func _blob(st, rng, c: Vector3, r: Vector3, col: Color):
	var p := (1.0 + sqrt(5.0)) / 2.0
	var v := [Vector3(-1,p,0),Vector3(1,p,0),Vector3(-1,-p,0),Vector3(1,-p,0),Vector3(0,-1,p),Vector3(0,1,p),
		Vector3(0,-1,-p),Vector3(0,1,-p),Vector3(p,0,-1),Vector3(p,0,1),Vector3(-p,0,-1),Vector3(-p,0,1)]
	var f := [[0,11,5],[0,5,1],[0,1,7],[0,7,10],[0,10,11],[1,5,9],[5,11,4],[11,10,2],[10,7,6],[7,1,8],
		[3,9,4],[3,4,2],[3,2,6],[3,6,8],[3,8,9],[4,9,5],[2,4,11],[6,2,10],[8,6,7],[9,8,1]]
	var mids := {}
	var faces := []
	for tri in f:
		var m := []
		for e in 3:
			var a: int = tri[e]; var b: int = tri[(e + 1) % 3]
			var key := Vector2i(min(a, b), max(a, b))
			if not mids.has(key): mids[key] = v.size(); v.append((v[a] + v[b]) * 0.5)
			m.append(mids[key])
		faces += [[tri[0], m[0], m[2]], [tri[1], m[1], m[0]], [tri[2], m[2], m[1]], [m[0], m[1], m[2]]]
	var pts := []
	for q in v:
		var d: Vector3 = q.normalized() * rng.randf_range(0.85, 1.12)
		pts.append(c + d * r)
	for fc in faces:
		var a: Vector3 = pts[fc[0]]; var b: Vector3 = pts[fc[1]]; var e: Vector3 = pts[fc[2]]
		var up := ((a + b + e) / 3.0 - c).normalized().y
		_tri(st, a, e, b, _shade(rng, col.lightened(max(up, 0) * 0.18).darkened(max(-up, 0) * 0.3), 0.05))

static func broadleaf(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.42, 0.31, 0.22)
	var hgt := rng.randf_range(4.2, 5.4)
	var top := Vector3(rng.randf_range(-0.3, 0.3), hgt, rng.randf_range(-0.3, 0.3))
	_trunk(st, rng, Vector3.ZERO, top, 0.38, 0.2, 4, bark, 8, 0.3)
	var greens := [Color(0.24, 0.48, 0.16), Color(0.32, 0.55, 0.18), Color(0.2, 0.42, 0.18)]
	var nb := rng.randi_range(3, 4)
	for b in nb:
		var a := TAU * b / nb + rng.randf_range(-0.4, 0.4)
		var start: Vector3 = top * rng.randf_range(0.55, 0.8)
		var end := start + Vector3(cos(a) * rng.randf_range(1.6, 2.2), rng.randf_range(1.2, 1.9), sin(a) * rng.randf_range(1.6, 2.2))
		_trunk(st, rng, start, end, 0.14, 0.07, 2, bark, 5, 0.1)
		_blob(st, rng, end + Vector3(0, 0.3, 0), Vector3(1.5, 1.2, 1.5) * rng.randf_range(0.9, 1.15), greens[b % 3])
	_blob(st, rng, top + Vector3(0, 1.1, 0), Vector3(2.0, 1.6, 2.0), greens[1])
	_blob(st, rng, top + Vector3(0.6, 2.2, -0.3), Vector3(1.2, 1.0, 1.2), greens[1].lightened(0.08))
	return st.commit()

# Scatter n trees of each kind as MultiMeshes and give each a trunk collider.
static func plant(parent: Node3D, height: Callable, n: int, seed: int):
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	var mat := StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.9
	var kinds := [pine(1), pine(2), pine(3), broadleaf(4), broadleaf(5), broadleaf(6)]
	var xf := []; for k in kinds: xf.append([])
	var col := StaticBody3D.new(); parent.add_child(col)
	var placed := []
	var tries := 0
	while placed.size() < n and tries < n * 20:
		tries += 1
		var x := rng.randf_range(-112, 112); var z := rng.randf_range(-112, 112)
		var p := Vector2(x, z)
		if p.length() < 9 or height.call(x, z) > 14: continue
		var slope: float = abs(height.call(x + 1, z) - height.call(x - 1, z)) + abs(height.call(x, z + 1) - height.call(x, z - 1))
		if slope > 1.6: continue
		var ok := true
		for q in placed:
			if p.distance_to(q) < 3.5: ok = false; break
		if not ok: continue
		placed.append(p)
		var kind := rng.randi() % kinds.size()
		var s := rng.randf_range(0.8, 1.25)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.1), s))
		var y: float = height.call(x, z) - 0.15
		xf[kind].append(Transform3D(b, Vector3(x, y, z)))
		var cs := CollisionShape3D.new(); var sh := CylinderShape3D.new()
		sh.radius = 0.45 * s; sh.height = 6 * s; cs.shape = sh
		cs.position = Vector3(x, y + 3 * s, z); col.add_child(cs)
	for i in kinds.size():
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kinds[i]; mm.instance_count = xf[i].size()
		for j in xf[i].size(): mm.set_instance_transform(j, xf[i][j])
		var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; mmi.material_override = mat
		parent.add_child(mmi)
