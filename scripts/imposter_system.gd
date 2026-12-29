class_name ImposterSystem
extends Node3D

## Generates crisp RGBA billboard imposter cards for distant palms & coastal trees
## batched via MultiMeshInstance3D (1 draw call for hundreds of distant trees!).

var _palm_mat: StandardMaterial3D
var _bush_mat: StandardMaterial3D


func _ready() -> void:
	_palm_mat = _make_imposter_mat(_gen_palm_texture())
	_bush_mat = _make_imposter_mat(_gen_bush_texture())


func _make_imposter_mat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.42
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.roughness = 0.88
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	return m


func _gen_palm_texture() -> ImageTexture:
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Curved trunk
	for y in range(28, 126):
		var t := float(y - 28) / 98.0
		var cx := int(64.0 + sin(t * 1.9) * 5.0)
		var half_w := int(lerpf(3.2, 5.5, t))
		var col := Color(0.42, 0.33, 0.24, 1.0).lerp(Color(0.28, 0.22, 0.16, 1.0), t * 0.45)
		for x in range(cx - half_w, cx + half_w + 1):
			if x >= 0 and x < sz:
				img.set_pixel(x, y, col)
	# Sweeping fanned palm fronds
	var top := Vector2(64, 30)
	for f in range(9):
		var ang := lerpf(-2.65, 0.55, float(f) / 8.0) - 0.18
		var f_len := 42.0 if f % 2 == 0 else 36.0
		var col := Color(0.18, 0.34, 0.14, 1.0).lerp(Color(0.32, 0.48, 0.18, 1.0), float(f % 3) * 0.4)
		for s in range(42):
			var u := float(s) / 41.0
			var px := top.x + cos(ang) * f_len * u
			var py := top.y + sin(ang) * f_len * u * 0.65 + u * u * 24.0
			var w := int(lerpf(2.0, 5.5, sin(u * PI)))
			for dy in range(-w, w + 1):
				var ix := int(px)
				var iy := int(py + dy)
				if ix >= 0 and ix < sz and iy >= 0 and iy < sz:
					img.set_pixel(ix, iy, col.lightened(0.08 * (1.0 - float(abs(dy)) / maxf(w, 1))))
	return ImageTexture.create_from_image(img)


func _gen_bush_texture() -> ImageTexture:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for y in range(sz):
		for x in range(sz):
			var dx := (float(x) - 32.0) / 28.0
			var dy := (float(y) - 38.0) / 22.0
			var d := dx * dx + dy * dy + rng.randf_range(-0.14, 0.14)
			if d < 0.85 and y > 10 and y < 61:
				var shade := clampf(1.0 - float(y) / 68.0, 0.35, 1.0)
				img.set_pixel(x, y, Color(0.18, 0.34, 0.12, 1.0).lightened(shade * 0.22 + rng.randf_range(-0.04, 0.04)))
	return ImageTexture.create_from_image(img)


func build_palm_imposters(positions: Array[Vector3], vis_begin: float = 0.0) -> void:
	if positions.is_empty():
		return
	var q := QuadMesh.new()
	q.size = Vector2(7.6, 10.6)
	q.center_offset = Vector3(0, 5.2, 0)
	q.material = _palm_mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = positions.size()
	for i in range(positions.size()):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, positions[i]))

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_begin > 0.0:
		mmi.visibility_range_begin = vis_begin
		mmi.visibility_range_begin_margin = 14.0
	mmi.visibility_range_end = 420.0
	mmi.visibility_range_end_margin = 30.0
	add_child(mmi)


func build_bush_imposters(positions: Array[Vector3]) -> void:
	if positions.is_empty():
		return
	var q := QuadMesh.new()
	q.size = Vector2(3.6, 2.8)
	q.center_offset = Vector3(0, 1.25, 0)
	q.material = _bush_mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = positions.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for i in range(positions.size()):
		var sc := rng.randf_range(0.8, 1.5)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), positions[i]))

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 260.0
	mmi.visibility_range_end_margin = 20.0
	add_child(mmi)
