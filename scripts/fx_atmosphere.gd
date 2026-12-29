class_name FXAtmosphere
extends Node3D

## World-scale atmosphere, particle systems, volumetric light shafts, steam/smoke plumes & HDR neon bloom:
## - Follow-camera ambient coastal rain drizzle & golden dust motes
## - Billowing street manhole steam/smoke vents & construction dust clouds
## - Cross-platform soft additive volumetric light cones hanging from street lamps (dusk/night)
## - Coastal HDR neon storefront signs, rooftop crown strips & colored bounce pools reflecting on wet asphalt

var _rain_fx: CPUParticles3D
var _motes_fx: CPUParticles3D
var _lamp_cones: Array[MeshInstance3D] = []
var _neon_nodes: Array[Node3D] = []
var _neon_mats: Array[StandardMaterial3D] = []
var _neon_lights: Array[OmniLight3D] = []
var _steam_fx: Array[CPUParticles3D] = []
var _rain_enabled: bool = true


func setup_all() -> void:
	_build_camera_weather_particles()
	_build_steam_and_dust_plumes()
	_build_neon_signage_and_strips()
	_build_coastal_mist()


func _make_soft_puff_tex(col: Color, size_px: int = 64) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	grad.colors = PackedColorArray([col, Color(col.r, col.g, col.b, col.a * 0.42), Color(col.r, col.g, col.b, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = size_px
	tex.height = size_px
	return tex


func _build_camera_weather_particles() -> void:
	# Subtle atmospheric coastal rain drizzle (follows active camera!)
	_rain_fx = CPUParticles3D.new()
	_rain_fx.amount = 140
	_rain_fx.lifetime = 0.9
	_rain_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_fx.emission_box_extents = Vector3(24.0, 1.0, 24.0)
	_rain_fx.direction = Vector3(-0.08, -1.0, 0.05)
	_rain_fx.spread = 3.0
	_rain_fx.gravity = Vector3.ZERO
	_rain_fx.initial_velocity_min = 18.0
	_rain_fx.initial_velocity_max = 22.0
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	rmat.albedo_color = Color(0.80, 0.88, 1.0, 0.24)
	rmat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	var rq := QuadMesh.new()
	rq.size = Vector2(0.025, 0.72)
	rq.material = rmat
	_rain_fx.mesh = rq
	_rain_fx.emitting = _rain_enabled
	add_child(_rain_fx)

	# Floating golden dust motes / coastal sea air particles
	_motes_fx = CPUParticles3D.new()
	_motes_fx.amount = 52
	_motes_fx.lifetime = 4.2
	_motes_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes_fx.emission_box_extents = Vector3(18.0, 5.5, 18.0)
	_motes_fx.direction = Vector3(1.0, 0.15, 0.4)
	_motes_fx.spread = 35.0
	_motes_fx.gravity = Vector3(0, 0.04, 0)
	_motes_fx.initial_velocity_min = 0.4
	_motes_fx.initial_velocity_max = 1.1
	var mmat := StandardMaterial3D.new()
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mmat.albedo_texture = _make_soft_puff_tex(Color(1.0, 0.90, 0.72, 0.16), 32)
	mmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var mq := QuadMesh.new()
	mq.size = Vector2(0.09, 0.09)
	mq.material = mmat
	_motes_fx.mesh = mq
	_motes_fx.emitting = true
	add_child(_motes_fx)


func _build_steam_and_dust_plumes() -> void:
	# Billowing volumetric-style street manhole steam vents & construction dust plumes!
	var vents := [
		[Vector3(-21.0, 0.18, -22.0), Color(0.86, 0.88, 0.92, 0.34), 1.35, 14],
		[Vector3(19.0, 0.18, 30.0), Color(0.86, 0.88, 0.92, 0.32), 1.30, 14],
		[Vector3(-34.0, 0.18, 42.0), Color(0.84, 0.86, 0.90, 0.28), 1.25, 12],
		[Vector3(38.0, 0.18, -32.0), Color(0.86, 0.88, 0.92, 0.30), 1.30, 12],
		[Vector3(-126.0, 0.28, 62.0), Color(0.76, 0.70, 0.58, 0.28), 2.40, 16], # Construction dust
	]
	for spec in vents:
		var fx := CPUParticles3D.new()
		fx.position = spec[0]
		fx.amount = int(spec[3])
		fx.lifetime = 3.2
		fx.direction = Vector3(0.22, 1.0, 0.1)
		fx.spread = 24.0
		fx.gravity = Vector3(0.25, 0.55, 0.08)
		fx.initial_velocity_min = 0.85
		fx.initial_velocity_max = 1.65
		fx.scale_amount_min = 0.65
		fx.scale_amount_max = 2.1
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		pm.albedo_texture = _make_soft_puff_tex(spec[1], 64)
		pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		var q := QuadMesh.new()
		var sz := float(spec[2])
		q.size = Vector2(sz, sz)
		q.material = pm
		fx.mesh = q
		fx.emitting = true
		add_child(fx)
		_steam_fx.append(fx)


func _build_coastal_mist() -> void:
	# Low drifting coastal sea-spray mist hugging the beach shoreline
	for mx: float in [-96.0, -32.0, 32.0, 96.0]:
		var fx := CPUParticles3D.new()
		fx.position = Vector3(mx, 0.55, -112.0)
		fx.amount = 10
		fx.lifetime = 5.4
		fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		fx.emission_box_extents = Vector3(24.0, 0.5, 4.0)
		fx.direction = Vector3(0.35, 0.15, 0.85)
		fx.spread = 22.0
		fx.gravity = Vector3.ZERO
		fx.initial_velocity_min = 0.6
		fx.initial_velocity_max = 1.4
		var mm := StandardMaterial3D.new()
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mm.albedo_texture = _make_soft_puff_tex(Color(0.88, 0.92, 0.96, 0.16), 64)
		mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		var q := QuadMesh.new()
		q.size = Vector2(8.0, 3.6)
		q.material = mm
		fx.mesh = q
		fx.emitting = true
		add_child(fx)
		_steam_fx.append(fx)


func add_lamp_volumetric_cone(pos: Vector3) -> void:
	# Soft additive volumetric god-ray cone beneath street lamps (cross-platform!)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.24
	cm.bottom_radius = 3.8
	cm.height = 6.9
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 16
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(1.0, 0.80, 0.46, 0.085)
	cm.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.position = pos + Vector3(0.0, -3.45, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 135.0
	add_child(mi)
	_lamp_cones.append(mi)


func _build_neon_signage_and_strips() -> void:
	# Flush street-level HDR Neon Bloom signage on kiosks, garages, gas station, police HQ & cafes
	var strips := [
		# [pos, size, rot_y, color, energy, add_light]
		[Vector3(-20.0, 3.6, -10.6),  Vector3(4.2,  0.22, 0.16), 0.0, Color(1.0, 0.46, 0.18), 4.8, true],   # Food kiosk neon bar
		[Vector3(20.0,  3.6, 44.1),   Vector3(4.2,  0.22, 0.16), 0.0, Color(0.18, 0.96, 0.72), 4.8, true],  # South kiosk mint neon
		[Vector3(52.0,  6.2, 12.6),   Vector3(10.0, 0.28, 0.18), 0.0, Color(0.18, 1.0, 0.68), 5.0, true],   # Auto repair bay neon
		[Vector3(124.0, 6.2, -45.5),  Vector3(14.0, 0.26, 0.22), 0.0, Color(1.0, 0.22, 0.42), 5.4, true],   # Gas station canopy neon
		[Vector3(128.0, 8.8, 11.2),   Vector3(14.0, 0.28, 0.20), 0.0, Color(0.16, 0.56, 1.0), 5.4, true],   # Police HQ blue beacon strip
		[Vector3(-76.0, 4.9, 24.5),   Vector3(8.5,  0.22, 0.18), 90.0, Color(1.0, 0.26, 0.70), 5.0, true],  # Corner cafe magenta
		[Vector3(76.0,  4.9, 57.5),   Vector3(8.5,  0.22, 0.18), 0.0, Color(0.16, 0.92, 1.0), 4.8, true],   # East cafe cyan
		[Vector3(0.0,   0.0, 0.0),    Vector3.ONE, 0.0, Color.WHITE, 0.0, false],
	]
	for i in range(strips.size() - 1):
		var sp = strips[i]
		var col: Color = sp[3]
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = float(sp[4])
		var bm := BoxMesh.new()
		bm.size = sp[1]
		bm.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.position = sp[0]
		mi.rotation_degrees = Vector3(0, float(sp[2]), 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_neon_nodes.append(mi)
		_neon_mats.append(mat)
		if bool(sp[5]):
			var ol := OmniLight3D.new()
			ol.position = sp[0] + Vector3(0, -1.2, 1.4 if float(sp[2]) == 0.0 else 0.0)
			ol.light_color = col
			ol.light_energy = 5.4
			ol.omni_range = 19.0
			ol.shadow_enabled = false
			add_child(ol)
			_neon_lights.append(ol)


func set_quality(quality: int) -> void:
	_rain_enabled = quality >= 1
	if _rain_fx:
		_rain_fx.amount = 60 if quality == 0 else (140 if quality == 1 else 220)
		_rain_fx.emitting = _rain_enabled
	if _motes_fx:
		_motes_fx.emitting = quality >= 1


func update_atmosphere(cam_pos: Vector3, night_factor: float) -> void:
	if _rain_fx:
		_rain_fx.global_position = cam_pos + Vector3(0, 12.0, 0)
	if _motes_fx:
		_motes_fx.global_position = cam_pos + Vector3(0, 2.0, 0)
		_motes_fx.visible = night_factor < 0.72
	var show_cones := night_factor > 0.35
	for c in _lamp_cones:
		if is_instance_valid(c):
			c.visible = show_cones
	var neon_on := night_factor > 0.22
	var glow_boost := lerpf(1.4, 5.4, clampf(night_factor, 0.0, 1.0))
	for m in _neon_mats:
		m.emission_energy_multiplier = glow_boost
	for n in _neon_nodes:
		if is_instance_valid(n):
			n.visible = neon_on
	for ol in _neon_lights:
		if is_instance_valid(ol):
			ol.visible = neon_on
