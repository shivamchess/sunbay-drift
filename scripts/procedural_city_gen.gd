class_name ProceduralCityGen
extends Node3D

## Seeded procedural generation, procedural instancing & draw-call batching:
## - Batches ALL road dashed lane markings & crosswalk bars into 2 MultiMeshInstance3D calls
## - Batches plaza bollards (with matching static colliders!)
## - Generates procedural rolling coastal hillside ring framing the city horizon
## - Generates distant silhouette skyline towers with lit window parallax shader
## - Scatters outer coastal palm/bush groves using billboard imposters (zero GPU bloat!)

var _skyline_mat: ShaderMaterial


func build_batched_road_markings(road_xs: Array, road_zs: Array) -> void:
	var stripe_y := StandardMaterial3D.new()
	stripe_y.albedo_color = Color(0.86, 0.68, 0.16)
	stripe_y.roughness = 0.72
	stripe_y.metallic = 0.04

	var stripe_w := StandardMaterial3D.new()
	stripe_w.albedo_color = Color(0.84, 0.84, 0.82)
	stripe_w.roughness = 0.78

	var y_xf: Array[Transform3D] = []
	for rz in road_zs:
		var x := -176.0
		while x < 176.0:
			var near := false
			for rx in road_xs:
				if absf(x - float(rx)) < 10.5: near = true
			if not near:
				y_xf.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.042, float(rz) - 0.18)))
				y_xf.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.042, float(rz) + 0.18)))
			x += 8.8

	var rot90 := Basis(Vector3.UP, PI * 0.5)
	for rx in road_xs:
		var z := -84.0
		while z < 168.0:
			var near := false
			for rz in road_zs:
				if absf(z - float(rz)) < 10.5: near = true
			if not near:
				y_xf.append(Transform3D(rot90, Vector3(float(rx) - 0.18, 0.044, z)))
				y_xf.append(Transform3D(rot90, Vector3(float(rx) + 0.18, 0.044, z)))
			z += 8.8

	var bm_y := BoxMesh.new()
	bm_y.size = Vector3(3.8, 0.014, 0.18)
	bm_y.material = stripe_y
	_spawn_mm(bm_y, y_xf, false, 240.0)

	var w_xf: Array[Transform3D] = []
	for ix: float in [-96.0, -32.0, 32.0, 96.0]:
		for iz: float in [-24.0, 36.0, 96.0]:
			for k in range(-2, 3):
				var off := float(k) * 2.1
				w_xf.append(Transform3D(Basis.IDENTITY, Vector3(ix + off, 0.046, iz + 8.4)))
				w_xf.append(Transform3D(Basis.IDENTITY, Vector3(ix + off, 0.046, iz - 8.4)))
				w_xf.append(Transform3D(rot90, Vector3(ix + 8.4, 0.046, iz + off)))
				w_xf.append(Transform3D(rot90, Vector3(ix - 8.4, 0.046, iz + off)))

	var bm_w := BoxMesh.new()
	bm_w.size = Vector3(0.85, 0.012, 2.8)
	bm_w.material = stripe_w
	_spawn_mm(bm_w, w_xf, false, 210.0)


func build_procedural_bollards_and_clutter() -> void:
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.24, 0.26, 0.30)
	bmat.metallic = 0.72
	bmat.roughness = 0.36
	var bm := CylinderMesh.new()
	bm.top_radius = 0.11; bm.bottom_radius = 0.13; bm.height = 0.92; bm.material = bmat

	var pts: Array[Vector3] = []
	for bx in [-24.0, -18.0, -12.0, -6.0, 0.0, 6.0, 12.0, 18.0, 24.0]:
		pts.append(Vector3(bx, 0.14, -90.6))
	for px in [-20.0, -16.0, 12.0, 16.0]:
		pts.append(Vector3(px, 0.14, 43.2))

	var xfs: Array[Transform3D] = []
	for p in pts:
		xfs.append(Transform3D(Basis.IDENTITY, p + Vector3(0, 0.46, 0)))
		# Solid cylinder collider so cars/players NEVER pass through bollards!
		var sb := StaticBody3D.new()
		sb.position = p + Vector3(0, 0.46, 0)
		sb.collision_layer = 1
		var c := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.14; cy.height = 0.92; c.shape = cy
		sb.add_child(c); add_child(sb)

	_spawn_mm(bm, xfs, true, 130.0)


func build_procedural_coastal_hills() -> void:
	# Smooth seeded two-tier coastal ridge framing the city horizon and wrapping down into the bay
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/pbr/grass_color.jpg")
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.uv1_scale = Vector3(28, 10, 1)

	var segs := 64
	var rad_in := 210.0
	var rad_mid := 315.0
	var rad_out := 430.0
	var col_base := Color(0.40, 0.54, 0.36)
	var col_mid := Color(0.46, 0.56, 0.38)
	var col_peak := Color(0.56, 0.58, 0.42)

	for i in range(segs):
		# Wrap gently from East (Z=-96) around South to West (Z=-96), keeping the North bay open!
		var a0 := lerpf(-0.18, PI + 0.18, float(i) / float(segs))
		var a1 := lerpf(-0.18, PI + 0.18, float(i + 1) / float(segs))
		var taper0 := smoothstep(-0.18, 0.18, a0) * smoothstep(PI + 0.18, PI - 0.18, a0)
		var taper1 := smoothstep(-0.18, 0.18, a1) * smoothstep(PI + 0.18, PI - 0.18, a1)

		var hm0 := (16.0 + sin(a0 * 5.0 + 0.4) * 8.0 + cos(a0 * 11.0) * 5.0) * taper0
		var hm1 := (16.0 + sin(a1 * 5.0 + 0.4) * 8.0 + cos(a1 * 11.0) * 5.0) * taper1
		var ho0 := (36.0 + sin(a0 * 4.0) * 14.0 + cos(a0 * 9.0 + 1.1) * 9.0) * maxf(taper0, 0.18)
		var ho1 := (36.0 + sin(a1 * 4.0) * 14.0 + cos(a1 * 9.0 + 1.1) * 9.0) * maxf(taper1, 0.18)

		var z_in0 := maxf(-94.0, sin(a0) * rad_in * 0.72 + 42.0)
		var z_in1 := maxf(-94.0, sin(a1) * rad_in * 0.72 + 42.0)
		var z_mid0 := maxf(-94.0, sin(a0) * rad_mid * 0.74 + 44.0)
		var z_mid1 := maxf(-94.0, sin(a1) * rad_mid * 0.74 + 44.0)
		var z_out0 := maxf(-94.0, sin(a0) * rad_out * 0.78 + 46.0)
		var z_out1 := maxf(-94.0, sin(a1) * rad_out * 0.78 + 46.0)

		var p0 := Vector3(cos(a0) * rad_in, -0.4, z_in0)
		var p1 := Vector3(cos(a1) * rad_in, -0.4, z_in1)
		var pm0 := Vector3(cos(a0) * rad_mid, hm0, z_mid0)
		var pm1 := Vector3(cos(a1) * rad_mid, hm1, z_mid1)
		var po0 := Vector3(cos(a0) * rad_out, ho0, z_out0)
		var po1 := Vector3(cos(a1) * rad_out, ho1, z_out1)

		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		# Lower slope
		st.set_color(col_base); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0)
		st.set_color(col_base); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p1)
		st.set_color(col_mid);  st.set_uv(Vector2(u1, 0.5)); st.add_vertex(pm1)
		st.set_color(col_base); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p0)
		st.set_color(col_mid);  st.set_uv(Vector2(u1, 0.5)); st.add_vertex(pm1)
		st.set_color(col_mid);  st.set_uv(Vector2(u0, 0.5)); st.add_vertex(pm0)
		# Upper ridge
		st.set_color(col_mid);  st.set_uv(Vector2(u0, 0.5)); st.add_vertex(pm0)
		st.set_color(col_mid);  st.set_uv(Vector2(u1, 0.5)); st.add_vertex(pm1)
		st.set_color(col_peak); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(po1)
		st.set_color(col_mid);  st.set_uv(Vector2(u0, 0.5)); st.add_vertex(pm0)
		st.set_color(col_peak); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(po1)
		st.set_color(col_peak); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(po0)

	st.generate_normals()
	var m := st.commit()
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func build_procedural_distant_skyline() -> void:
	_skyline_mat = ShaderMaterial.new()
	_skyline_mat.shader = load("res://assets/shaders/window_parallax.gdshader")
	_skyline_mat.set_shader_parameter("night_factor", 0.0)

	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var xfs: Array[Transform3D] = []
	var bm := BoxMesh.new()
	bm.size = Vector3(1, 1, 1)
	bm.material = _skyline_mat

	for i in range(28):
		var ang := lerpf(0.18, PI - 0.18, float(i) / 27.0)
		var dist := rng.randf_range(204.0, 242.0)
		var px := cos(ang) * dist
		var pz := sin(ang) * dist * 0.72 + 42.0
		var w := rng.randf_range(15.0, 25.0)
		var d := rng.randf_range(15.0, 25.0)
		var h := rng.randf_range(18.0, 52.0)
		xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(w, h, d)), Vector3(px, h * 0.5 - 0.5, pz)))

	_spawn_mm(bm, xfs, false, 520.0)


func build_procedural_outer_foliage(imposters: ImposterSystem) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 555
	var palm_pts: Array[Vector3] = []
	var bush_pts: Array[Vector3] = []

	for _i in range(110):
		var ang := rng.randf_range(0.05, PI - 0.05)
		var dist := rng.randf_range(195.0, 275.0)
		var px := cos(ang) * dist
		var pz := sin(ang) * dist * 0.68 + 44.0
		palm_pts.append(Vector3(px, -0.1, pz))

	for _i in range(160):
		var bx := rng.randf_range(-215.0, 215.0)
		var bz := rng.randf_range(-88.0, 210.0)
		# Only place outside central developed asphalt grid
		if absf(bx) < 176.0 and bz < 168.0:
			continue
		bush_pts.append(Vector3(bx, -0.1, bz))

	if imposters:
		imposters.build_palm_imposters(palm_pts)
		imposters.build_bush_imposters(bush_pts)


func set_night_factor(nf: float) -> void:
	if _skyline_mat:
		_skyline_mat.set_shader_parameter("night_factor", nf)


func _spawn_mm(mesh: Mesh, xfs: Array[Transform3D], cast_sh: bool, vis_end: float) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 20.0
	add_child(mmi)
