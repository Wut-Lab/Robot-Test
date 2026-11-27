extends Node3D
func _ready():
	var n := FastNoiseLite.new(); n.frequency = 0.02
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var S := 120; var R := 1.5
	var h = func(x, z): return n.get_noise_2d(x, z) * 6.0 * clamp(Vector2(x, z).length() / 25.0, 0, 1)
	for x in range(-S/2, S/2):
		for z in range(-S/2, S/2):
			for p in [[0,0],[1,0],[0,1],[1,0],[1,1],[0,1]]:
				var px = (x + p[0]) * R; var pz = (z + p[1]) * R
				var y = h.call(px, pz)
				st.set_color(Color(0.3, 0.55, 0.25).lerp(Color(0.6, 0.55, 0.45), clamp(y / 6.0, 0, 1)))
				st.add_vertex(Vector3(px, y, pz))
	st.generate_normals()
	var mi := MeshInstance3D.new(); mi.mesh = st.commit()
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; mi.material_override = m
	add_child(mi); mi.create_trimesh_collision()
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for k in 80:
		var x = rng.randf_range(-80, 80); var z = rng.randf_range(-80, 80)
		if Vector2(x, z).length() < 8: continue
		var t := MeshInstance3D.new(); var c := CylinderMesh.new()
		c.top_radius = 0; c.bottom_radius = 1.2; c.height = 4
		var tm := StandardMaterial3D.new(); tm.albedo_color = Color(0.15, 0.4, 0.2); c.material = tm
		t.mesh = c; t.position = Vector3(x, h.call(x, z) + 2, z); add_child(t)
		var sb := StaticBody3D.new(); var cs := CollisionShape3D.new(); var sh := CylinderShape3D.new()
		sh.radius = 0.6; sh.height = 4; cs.shape = sh; sb.add_child(cs); t.add_child(sb)
