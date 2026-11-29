class_name Terrain
extends MeshInstance3D
## The ground: gentle hills that stay flat near the start, with mountain ranges further out, a valley
## lake and a stream that runs down into it from the mountains.
## height() is the single source of truth for ground height; the mesh and its collision are built from it.
## The lake and stream layout comes from the world seeds, so every world gets its own.

const GRID := 160         # quads per side
const CELL := 1.5         # metres per quad

const WATER_Y := -0.4     # lake surface height
const LAKE_R := 15.0      # lake radius (the shore wobbles around it)
const LAKE_DEPTH := 3.2
const LAKE_DIST := 46.0   # lake centre's distance from the pad
const STREAM_W := 2.2     # half-width of the stream bed
const STREAM_STEP := 2.0  # metres between stream path points
const STREAM_LEN := 30    # max path points (60 m)

var hills := FastNoiseLite.new()
var ridge := FastNoiseLite.new()   # mountain ridges
var mask := FastNoiseLite.new()    # where mountains rise

var lake_center := Vector2.ZERO
var stream_pts: PackedVector2Array = []    # from the lake shore upstream
var stream_surf: PackedFloat32Array = []   # water surface height at each point
var _stream_box := Rect2()


func setup(seeds: Array) -> void:
	hills.seed = int(seeds[0]); ridge.seed = int(seeds[1]); mask.seed = int(seeds[2])
	hills.frequency = 0.02; ridge.frequency = 0.011; mask.frequency = 0.012
	_plan_water(int(seeds[2]))
	_build()


func height(x: float, z: float) -> float:
	var h := _base(x, z)
	h = _lake(x, z, h)
	return _stream(x, z, h)


## 1 in the water, falling to 0 about 4 m up the shore. Used to keep trees, grass and spawns dry.
func wet(x: float, z: float) -> float:
	var l := 1.0 - smoothstep(0.95, 1.25, _lake_d(x, z) / LAKE_R)
	var s := 0.0
	if _stream_box.has_point(Vector2(x, z)):
		s = 1.0 - smoothstep(STREAM_W, STREAM_W * 2.2, _stream_nearest(Vector2(x, z))[0])
	return maxf(l, s)


func _base(x: float, z: float) -> float:
	var d := Vector2(x, z).length()
	var h: float = hills.get_noise_2d(x, z) * 6.0 * clampf(d / 25.0, 0, 1)
	var r: float = 1.0 - absf(ridge.get_noise_2d(x, z))
	var m := clampf(mask.get_noise_2d(x, z) * 1.8 + 0.2, 0, 1)
	return h + r * r * 46.0 * m * smoothstep(38.0, 80.0, d)


## Distance from the lake centre, stretched by noise so the shore has coves and points.
func _lake_d(x: float, z: float) -> float:
	var p := Vector2(x, z) - lake_center
	return p.length() * (1.0 + 0.12 * hills.get_noise_2d(x * 2.3 + 900, z * 2.3))


## A smooth bowl below the water, a low beach ring just above it, then back to the hills.
func _lake(x: float, z: float, h: float) -> float:
	var k := _lake_d(x, z) / LAKE_R
	if k > 1.9: return h
	var bowl := WATER_Y - LAKE_DEPTH + (LAKE_DEPTH + 0.6) * smoothstep(0.0, 1.25, k)
	return lerpf(bowl, h, smoothstep(1.4, 1.9, k))


## Carves the stream channel. Banks stay above the water even where the land dips.
func _stream(x: float, z: float, h: float) -> float:
	if not _stream_box.has_point(Vector2(x, z)): return h
	var n := _stream_nearest(Vector2(x, z))
	var dist: float = n[0]
	if dist > STREAM_W * 2.6: return h
	var surf: float = n[1]
	var channel := lerpf(surf - 0.5, maxf(h, surf + 0.4), smoothstep(STREAM_W * 0.7, STREAM_W * 1.3, dist))
	return lerpf(channel, h, smoothstep(STREAM_W * 1.3, STREAM_W * 2.6, dist))


## [distance to the stream path, water surface height there].
func _stream_nearest(p: Vector2) -> Array:
	var best := INF; var surf := WATER_Y
	for i in stream_pts.size() - 1:
		var a := stream_pts[i]; var ab := stream_pts[i + 1] - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0, 1)
		var dd := p.distance_squared_to(a + ab * t)
		if dd < best: best = dd; surf = lerpf(stream_surf[i], stream_surf[i + 1], t)
	return [sqrt(best), surf]


## Picks the lake spot and walks the stream from its far shore up toward the mountains, keeping the
## water surface rising (never flowing uphill) until the ground gets too high or steep. Tries a few
## headings and keeps the longest stream.
func _plan_water(seed: int) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = seed ^ 0x1a4e
	var dir := Vector2.from_angle(rng.randf() * TAU)
	lake_center = dir * LAKE_DIST
	for attempt in 6:
		var turn := rng.randf_range(-1.2, 1.2) if attempt > 0 else 0.0
		var path := _walk_stream(dir.rotated(turn), rng.randf() * TAU)
		if path[0].size() > stream_pts.size(): stream_pts = path[0]; stream_surf = path[1]
		if stream_pts.size() > STREAM_LEN * 0.7: break
	var box := Rect2(stream_pts[0], Vector2.ZERO)
	for q in stream_pts: box = box.expand(q)
	_stream_box = box.grow(STREAM_W * 2.7)


func _walk_stream(dir: Vector2, wiggle: float) -> Array:
	var p := lake_center + dir * LAKE_R * 0.8
	var head := dir
	var pts := PackedVector2Array([p]); var surf := PackedFloat32Array([WATER_Y])
	for i in STREAM_LEN:
		head = head.rotated(sin(i * 0.45 + wiggle) * 0.22).lerp(dir, 0.08).normalized()
		p += head * STREAM_STEP
		if absf(p.x) > 108 or absf(p.y) > 108 or p.length() < 20.0: break
		if (p - lake_center).length() < LAKE_R * 1.3:  # still crossing the lake's beach
			pts.append(p); surf.append(WATER_Y); continue
		var g := _base(p.x, p.y)
		var last := surf[surf.size() - 1]
		if g > 16.0 or g - last > 7.0: break  # spring rises from the rock here
		pts.append(p); surf.append(clampf(g - 0.6, last, last + 1.0))
	return [pts, surf]


## Flat-shaded, vertex-coloured mesh: grass, dry patches, beaches and lakebed, rock on slopes up high,
## snow on peaks.
func _build() -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-GRID / 2, GRID / 2):
		for z in range(-GRID / 2, GRID / 2):
			for p in [[0, 0], [1, 0], [0, 1], [1, 0], [1, 1], [0, 1]]:
				var px: float = (x + p[0]) * CELL; var pz: float = (z + p[1]) * CELL
				var y := height(px, pz)
				st.set_color(_color(px, pz, y))
				st.add_vertex(Vector3(px, y, pz))
	st.generate_normals()
	mesh = st.commit()
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; material_override = m
	create_trimesh_collision()


func _color(px: float, pz: float, y: float) -> Color:
	var col := Color(0.24, 0.46, 0.2).lerp(Color(0.6, 0.55, 0.45), clampf(y / 6.0, 0, 1))
	var dn: float = hills.get_noise_2d(px * 3.1 + 500, pz * 3.1)  # patches of lush grass and dry dirt
	col = col.lerp(Color(0.22, 0.48, 0.2), smoothstep(0.15, 0.45, dn) * 0.6).lerp(Color(0.55, 0.45, 0.3), smoothstep(-0.25, -0.5, dn) * 0.55)
	col = col.lightened(hills.get_noise_2d(px * 9 - 300, pz * 9) * 0.06)
	var wt := wet(px, pz)
	if wt > 0.0:
		var sand := Color(0.76, 0.68, 0.5).lerp(Color(0.5, 0.44, 0.32), smoothstep(WATER_Y + 0.5, WATER_Y - 0.3, y))  # dry sand to wet sand
		col = col.lerp(sand, smoothstep(0.0, 0.5, wt))
		col = col.lerp(Color(0.3, 0.34, 0.24), smoothstep(WATER_Y - 0.6, WATER_Y - 2.0, y) * wt)  # weedy lakebed
	col = col.lerp(Color(0.36, 0.34, 0.33), smoothstep(8.0, 16.0, y))  # rock
	return col.lerp(Color(0.95, 0.96, 1.0), smoothstep(30.0, 34.0, y + hills.get_noise_2d(px * 4, pz * 4) * 3))  # snow
