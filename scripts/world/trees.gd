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

# Rock pile: a few lumpy boulders; ore rocks carry glowing orange crystals.
static func _crystal(st, base: Vector3, dir: Vector3, ln: float, w: float, col: Color):
	var u := dir.cross(Vector3.UP if abs(dir.y) < 0.9 else Vector3.RIGHT).normalized() * w
	var v := dir.cross(u).normalized() * w
	var tip := base + dir * ln; var bot := base - dir * 0.2
	var ring := [base + u, base + v, base - u, base - v]
	for k in 4:
		var a: Vector3 = ring[k]; var b: Vector3 = ring[(k + 1) % 4]
		_tri(st, tip, b, a, col.lightened(0.15 * (k % 2))); _tri(st, bot, a, b, col.darkened(0.2))

static func rock(seed: int, ore: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grey := Color(0.45, 0.44, 0.42)
	_blob(st, rng, Vector3(0, 0.55, 0), Vector3(1.3, 0.95, 1.1), grey)
	_blob(st, rng, Vector3(0.95, 0.3, 0.45), Vector3(0.7, 0.5, 0.6), grey.darkened(0.12))
	_blob(st, rng, Vector3(-0.7, 0.25, -0.7), Vector3(0.55, 0.42, 0.5), grey.lightened(0.06))
	if ore:
		for i in 7:
			var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.3, 1), rng.randf_range(-1, 1)).normalized()
			var base := Vector3(0, 0.55, 0) + d * Vector3(1.2, 0.85, 1.0)
			_crystal(st, base, (d + Vector3.UP * 0.4).normalized(), rng.randf_range(0.45, 0.8), rng.randf_range(0.1, 0.17), Color(1.0, 0.55, 0.12))
	return st.commit()

static func _spot(rng, height: Callable, placed: Array, near: bool, maxh: float, maxslope: float, wet: Callable):
	for t in 40:
		var p := Vector2(rng.randf_range(-112, 112), rng.randf_range(-112, 112))
		if near: p = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(12, 22)
		if p.length() < 9 or height.call(p.x, p.y) > maxh: continue
		if wet.is_valid() and wet.call(p.x, p.y) > 0.05: continue  # keep out of the lake and stream
		var slope: float = abs(height.call(p.x + 1, p.y) - height.call(p.x - 1, p.y)) + abs(height.call(p.x, p.y + 1) - height.call(p.x, p.y - 1))
		if slope > maxslope: continue
		var ok := true
		for q in placed:
			if p.distance_to(q) < 3.5: ok = false; break
		if not ok: continue
		placed.append(p); return p
	return null

# Scatter trees and rock piles as MultiMeshes. Each one gets its own body in group "res"
# so the collector beam can break it down (see world.collect).
static func plant(parent: Node3D, height: Callable, n_trees: int, n_rocks: int, seed: int, wet := Callable()):
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	var mat := Scenery.wind_material(0.18, 9.0)   # trees sway in the wind
	var rmat := Scenery.wind_material(0.0, 1.0)   # rocks stay put
	var kinds := [pine(1), pine(2), pine(3), broadleaf(4), broadleaf(5), broadleaf(6), rock(7, false), rock(8, false), rock(9, true), rock(10, true)]
	var xf := []; var bodies := []
	for k in kinds: xf.append([]); bodies.append([])
	var placed := []
	for i in n_trees + n_rocks:
		var is_rock := i >= n_trees
		var ri := i - n_trees
		var p = _spot(rng, height, placed, is_rock and ri < 4, 30.0 if is_rock else 14.0, 3.0 if is_rock else 1.6, wet)
		if p == null: continue
		var ore := is_rock and (rng.randf() < 0.3 or ri == 3)
		var kind: int = (6 + rng.randi() % 2 + (2 if ore else 0)) if is_rock else rng.randi() % 6
		var s := rng.randf_range(0.8, 1.25)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.1), s))
		var t := Transform3D(b, Vector3(p.x, height.call(p.x, p.y) - (0.3 if is_rock else 0.15), p.y))
		var body := StaticBody3D.new(); body.add_to_group("res"); body.collision_layer = 1 | World.OBSTACLE_LAYER
		var cs := CollisionShape3D.new()
		if is_rock:
			var sh := SphereShape3D.new(); sh.radius = 1.3 * s; cs.shape = sh; cs.position.y = 0.6 * s
		else:
			var sh := CylinderShape3D.new(); sh.radius = 0.45 * s; sh.height = 6 * s; cs.shape = sh; cs.position.y = 3 * s
		body.position = t.origin; body.add_child(cs); parent.add_child(body)
		var give := {"wood": roundi(5 * s)}
		if is_rock: give = {"ore": rng.randi_range(2, 3), "stone": 1} if ore else {"stone": roundi(4 * s)}
		body.set_meta("give", give); body.set_meta("tough", (3.5 if ore else 2.5) if is_rock else 2.0)
		body.set_meta("prog", 0.0); body.set_meta("rid", i); body.set_meta("xf", t); body.set_meta("idx", xf[kind].size())
		xf[kind].append(t); bodies[kind].append(body)
	for i in kinds.size():
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kinds[i]; mm.instance_count = xf[i].size()
		for j in xf[i].size(): mm.set_instance_transform(j, xf[i][j])
		for body in bodies[i]: body.set_meta("mm", mm)
		var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; mmi.material_override = rmat if i >= 6 else mat
		parent.add_child(mmi)
