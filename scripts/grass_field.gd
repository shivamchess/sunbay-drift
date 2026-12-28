class_name GrassField
extends Node3D

## High-density wind-animated 3D grass tufts & coastal shrubs via MultiMeshInstance3D.
## Batches thousands of curved blade clumps into a single draw call per zone!

var _mat: ShaderMaterial


func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://assets/shaders/grass_wind.gdshader")


func set_sun_dir(dir: Vector3) -> void:
	if _mat:
		_mat.set_shader_parameter("sun_dir", dir)


func _build_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 5 crossed curved grass blades per clump (low poly, lush silhouette from every angle!)
	var blades := 6
	for b in range(blades):
		var ang := (float(b) / float(blades)) * TAU + randf_range(-0.25, 0.25)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var off := dir * 0.07
		var h := 0.20 + float(b % 3) * 0.045
		var w_base := 0.036
		var w_mid := 0.022
		var lean := dir * 0.11

		var p0 := off - side * w_base
		var p1 := off + side * w_base
		var p2 := off + Vector3(0, h * 0.55, 0) + lean * 0.35 - side * w_mid
		var p3 := off + Vector3(0, h * 0.55, 0) + lean * 0.35 + side * w_mid
		var p4 := off + Vector3(0, h, 0) + lean

		# Lower quad
		st.set_uv(Vector2(0, 0)); st.set_normal(Vector3.UP); st.add_vertex(p0)
		st.set_uv(Vector2(1, 0)); st.set_normal(Vector3.UP); st.add_vertex(p1)
		st.set_uv(Vector2(1, 0.55)); st.set_normal(Vector3.UP); st.add_vertex(p3)

		st.set_uv(Vector2(0, 0)); st.set_normal(Vector3.UP); st.add_vertex(p0)
		st.set_uv(Vector2(1, 0.55)); st.set_normal(Vector3.UP); st.add_vertex(p3)
		st.set_uv(Vector2(0, 0.55)); st.set_normal(Vector3.UP); st.add_vertex(p2)

		# Upper tapered tip triangle
		st.set_uv(Vector2(0, 0.55)); st.set_normal(Vector3.UP); st.add_vertex(p2)
		st.set_uv(Vector2(1, 0.55)); st.set_normal(Vector3.UP); st.add_vertex(p3)
		st.set_uv(Vector2(0.5, 1.0)); st.set_normal(Vector3.UP); st.add_vertex(p4)

	var mesh := st.commit()
	mesh.surface_set_material(0, _mat)
	return mesh


func populate_zones(zones: Array, density_scale: float = 1.0) -> void:
	## Each zone is a Dictionary: {rect: Rect2 (x, z, w, d), y: float, count: int, scale_min: float, scale_max: float}
	var rng := RandomNumberGenerator.new()
	rng.seed = 3001

	var transforms: Array[Transform3D] = []
	for z in zones:
		var r: Rect2 = z["rect"]
		var gy: float = float(z.get("y", 0.11))
		var cnt: int = int(round(float(z.get("count", 120)) * density_scale))
		var smin: float = float(z.get("scale_min", 0.85))
		var smax: float = float(z.get("scale_max", 1.45))
		var exclude_center: Vector2 = z.get("exclude_center", Vector2(9999, 9999))
		var exclude_rad: float = float(z.get("exclude_rad", 0.0))

		for _i in range(cnt):
			var px := rng.randf_range(r.position.x, r.end.x)
			var pz := rng.randf_range(r.position.y, r.end.y)
			if exclude_rad > 0.0 and Vector2(px, pz).distance_to(exclude_center) < exclude_rad:
				continue
			var sc := rng.randf_range(smin, smax)
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.82, 1.28), sc))
			transforms.append(Transform3D(basis, Vector3(px, gy, pz)))

	if transforms.is_empty():
		return

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _build_tuft_mesh()
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 105.0
	mmi.visibility_range_end_margin = 14.0
	add_child(mmi)
