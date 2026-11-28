class_name Terrain
extends MeshInstance3D
## The ground: gentle hills that stay flat near the start, with mountain ranges further out.
## height() is the single source of truth for ground height; the mesh and its collision are built from it.

const GRID := 160         # quads per side
const CELL := 1.5         # metres per quad

var hills := FastNoiseLite.new()
var ridge := FastNoiseLite.new()   # mountain ridges
var mask := FastNoiseLite.new()    # where mountains rise


func setup(seeds: Array) -> void:
	hills.seed = int(seeds[0]); ridge.seed = int(seeds[1]); mask.seed = int(seeds[2])
	hills.frequency = 0.02; ridge.frequency = 0.011; mask.frequency = 0.012
	_build()


func height(x: float, z: float) -> float:
	var d := Vector2(x, z).length()
	var h: float = hills.get_noise_2d(x, z) * 6.0 * clampf(d / 25.0, 0, 1)
	var r: float = 1.0 - absf(ridge.get_noise_2d(x, z))
	var m := clampf(mask.get_noise_2d(x, z) * 1.8 + 0.2, 0, 1)
	return h + r * r * 46.0 * m * smoothstep(38.0, 80.0, d)


## Flat-shaded, vertex-coloured mesh: grass, dry patches, rock on slopes up high, snow on peaks.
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
	col = col.lerp(Color(0.36, 0.34, 0.33), smoothstep(8.0, 16.0, y))  # rock
	return col.lerp(Color(0.95, 0.96, 1.0), smoothstep(30.0, 34.0, y + hills.get_noise_2d(px * 4, pz * 4) * 3))  # snow
