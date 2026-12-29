extends Node3D

var foot_player: FootPlayer
var hud: SunbayHUD
var ballistics: BallisticsSystem
var pool_manager: PoolManager
var imposters: ImposterSystem
var proc_gen: ProceduralCityGen
var planar_refl: PlanarReflection
var fx_atmosphere: FXAtmosphere
var metro: MetroSystem
var grass_field: GrassField

var _menu_cam: Camera3D
var _menu_t: float = 0.0
var _sky_mat: PanoramaSkyMaterial
var _env: Environment
var _lut_day: ImageTexture
var _lut_sunset: ImageTexture
var _lut_night: ImageTexture
var _active_lut_key: String = ""
var _sun: DirectionalLight3D
var _water_mat: ShaderMaterial
var _road_mat: ShaderMaterial
var _detail_mats: Array[ShaderMaterial] = []
var _yachts: Array[Node3D] = []
var _hdris: Dictionary = {}
var _active_hdri_key: String = ""
var _signal_bulbs: Array[Array] = []
var _mission_beacon: Node3D
var _repair_cooldown: float = 0.0
var _near_station: bool = false
var _near_station_name: String = ""

const ROAD_XS := TrafficGraph.ROAD_XS
const ROAD_ZS := TrafficGraph.ROAD_ZS
const ROAD_W := TrafficGraph.ROAD_W

const MISSIONS := [
	{
		"title": "COASTAL SPRINT",
		"reward": 500,
		"area": "PIER DISTRICT",
		"points": [Vector3(0.0, 0.25, 36.0), Vector3(32.0, 0.25, -24.0), Vector3(32.0, 0.25, -108.0)],
	},
	{
		"title": "METRO EXPRESS",
		"reward": 650,
		"area": "CENTRAL PARK",
		"points": [Vector3(-32.0, 0.25, 36.0), Vector3(-96.0, 0.25, 36.0), Vector3(-96.0, 0.25, -24.0)],
	},
	{
		"title": "HQ RESPONSE",
		"reward": 850,
		"area": "EAST PLAZA",
		"points": [Vector3(32.0, 0.25, 36.0), Vector3(52.0, 0.25, 20.0), Vector3(128.0, 0.25, -12.0)],
	},
]


func _ready() -> void:
	GameState.reset_refs()
	GameState.world_root = self
	GameState.init_fx_pool(self)

	pool_manager = PoolManager.new()
	add_child(pool_manager)
	GameState.pool_manager = pool_manager

	ballistics = BallisticsSystem.new()
	add_child(ballistics)
	GameState.ballistics = ballistics

	imposters = ImposterSystem.new()
	add_child(imposters)

	proc_gen = ProceduralCityGen.new()
	add_child(proc_gen)

	fx_atmosphere = FXAtmosphere.new()
	add_child(fx_atmosphere)
	fx_atmosphere.setup_all()
	fx_atmosphere.set_quality(GameState.quality)
	GameState.fx_atmosphere = fx_atmosphere

	_setup_sun_and_sky()
	_build_ground_roads_curbs_and_beach()
	_build_realistic_bay_water()
	_build_districts_and_buildings()
	_build_grass_and_landscaping()
	_build_street_dressing_and_props()
	_build_streetlamps_and_signals()
	_build_metro()
	_build_reflection_probes()
	proc_gen.build_batched_road_markings(ROAD_XS, ROAD_ZS)
	proc_gen.build_procedural_bollards_and_clutter()
	proc_gen.build_procedural_coastal_hills()
	proc_gen.build_procedural_distant_skyline()
	proc_gen.build_procedural_outer_foliage(imposters)
	_spawn_vehicles_and_traffic()
	_spawn_workers_and_citizens()
	_build_mission_beacon()
	_setup_ocean_ambience()
	_setup_player_and_hud()
	_start_mission(GameState.missions_completed % MISSIONS.size())


func _pbr_mat(prefix: String, uv := Vector3(1, 1, 1), rough: float = 0.88, tint := Color(1, 1, 1), nscale: float = 0.35) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	var c_path := "res://assets/textures/pbr/%s_color.jpg" % prefix
	var n_path := "res://assets/textures/pbr/%s_normalgl.jpg" % prefix
	var r_path := "res://assets/textures/pbr/%s_roughness.jpg" % prefix
	var a_path := "res://assets/textures/pbr/%s_ambientocclusion.jpg" % prefix
	if ResourceLoader.exists(c_path): m.albedo_texture = load(c_path)
	if ResourceLoader.exists(n_path):
		m.normal_enabled = true
		m.normal_texture = load(n_path)
		m.normal_scale = nscale
	if ResourceLoader.exists(r_path):
		m.roughness_texture = load(r_path)
		m.roughness = 1.0
	else:
		m.roughness = rough
	if ResourceLoader.exists(a_path):
		m.ao_enabled = true
		m.ao_texture = load(a_path)
		m.ao_light_affect = 0.45
	m.uv1_scale = uv
	return m


func _static_box(size: Vector3, pos: Vector3, mat: Material = null, rot_deg := Vector3.ZERO, grp: String = "") -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.rotation_degrees = rot_deg
	sb.collision_layer = 1
	if grp != "":
		sb.add_to_group(grp)
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	col.shape = b
	sb.add_child(col)
	if mat:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		bm.material = mat
		mi.mesh = bm
		sb.add_child(mi)
	add_child(sb)
	return sb


func _add_flat(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _find_base_pole_offset(root: Node3D) -> Vector3:
	# Compute actual XZ centroid of geometry near ground (y in [0.05, 1.9]) so L-shaped street lamps,
	# curved palm trunks, umbrellas & billboards get colliders DEAD-CENTER on the real pole!
	var sum := Vector3.ZERO
	var cnt := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh:
				var rel := root.global_transform.affine_inverse() * mi.global_transform
				for si in range(mi.mesh.get_surface_count()):
					var arrs := mi.mesh.surface_get_arrays(si)
					if arrs.is_empty():
						continue
					var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
					var step := maxi(1, verts.size() / 400)
					var idx := 0
					while idx < verts.size():
						var v := rel * verts[idx]
						if v.y >= 0.05 and v.y <= 1.9:
							sum += Vector3(v.x, 0.0, v.z)
							cnt += 1
						idx += step
		for c in n.get_children():
			stack.append(c)
	if cnt > 0:
		return (sum / float(cnt)).rotated(Vector3.UP, root.rotation.y)
	return Vector3.ZERO


func _apply_building_detail_shader(root: Node3D, slug: String) -> void:
	for skip_kw: String in ["palm", "bush", "hedge", "fern", "umbrella", "yacht", "lamp", "light", "hydrant", "sign", "billboard", "traffic"]:
		if skip_kw in slug:
			return
	var is_glass_tower := ("glass-office" in slug or "modern-office-skyscraper" in slug)
	var sh := load("res://assets/shaders/building_pbr_detail.gdshader") as Shader
	if not sh:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh:
				for si in range(mi.mesh.get_surface_count()):
					var m := mi.mesh.surface_get_material(si)
					if m is StandardMaterial3D:
						var sm := ShaderMaterial.new()
						sm.shader = sh
						sm.set_shader_parameter("has_albedo", m.albedo_texture != null)
						if m.albedo_texture: sm.set_shader_parameter("albedo_tex", m.albedo_texture)
						sm.set_shader_parameter("has_normal", m.normal_texture != null)
						if m.normal_texture: sm.set_shader_parameter("normal_tex", m.normal_texture)
						sm.set_shader_parameter("has_mr", m.roughness_texture != null)
						if m.roughness_texture: sm.set_shader_parameter("mr_tex", m.roughness_texture)
						sm.set_shader_parameter("tint", m.albedo_color)
						sm.set_shader_parameter("glass_mode", 1.0 if is_glass_tower else 0.0)
						sm.set_shader_parameter("wetness", 0.28)
						sm.set_shader_parameter("night_factor", 1.0 if GameState.is_night else 0.0)
						mi.set_surface_override_material(si, sm)
						_detail_mats.append(sm)
		for c in n.get_children():
			stack.append(c)


func _spawn_hd(slug: String, pos: Vector3, rot_y: float = 0.0, add_col := false, add_to_minimap := false, col_inset: float = 0.92, cyl_col := false, max_vis: float = 0.0, grp: String = "") -> Node3D:
	var path := "res://assets/models/hd/%s.glb" % slug
	var ps := load(path) as PackedScene
	if not ps:
		return Node3D.new()
	var inst := ps.instantiate() as Node3D
	inst.position = pos
	inst.rotation_degrees = Vector3(0, rot_y, 0)
	if max_vis > 0.0:
		_apply_vis_range(inst, max_vis)
	add_child(inst)
	_apply_building_detail_shader(inst, slug)

	if add_col or add_to_minimap:
		var sz := GameState.get_asset_size(slug, Vector3(12, 18, 12))
		var swapped := (int(abs(round(rot_y))) % 180) == 90
		var w_aabb := sz.z if swapped else sz.x
		var d_aabb := sz.x if swapped else sz.z
		if add_col:
			if "gas-station" in slug:
				# Open drive-through gas station canopy: solid roof + 4 real column colliders (no solid wall blocking driveway!)
				_static_box(Vector3(sz.x * 0.95, 0.9, sz.z * 0.92), pos + Vector3(0, sz.y - 0.8, 0), null, Vector3(0, rot_y, 0), grp)
				for cx: float in [-sz.x * 0.36, sz.x * 0.36]:
					for cz: float in [-sz.z * 0.28, sz.z * 0.28]:
						var loff := Vector3(cx, sz.y * 0.45, cz).rotated(Vector3.UP, deg_to_rad(rot_y))
						_static_box(Vector3(0.75, sz.y * 0.9, 0.75), pos + loff, null, Vector3(0, rot_y, 0), grp)
			elif cyl_col:
				var base_off := _find_base_pole_offset(inst)
				var sb := StaticBody3D.new()
				sb.position = pos + base_off + Vector3(0, sz.y * 0.5, 0)
				sb.collision_layer = 1
				if grp != "": sb.add_to_group(grp)
				var c := CollisionShape3D.new()
				var cy := CylinderShape3D.new()
				cy.radius = clampf(minf(sz.x, sz.z) * 0.14, 0.26, 0.52)
				cy.height = maxf(sz.y, 1.0)
				c.shape = cy
				sb.add_child(c)
				add_child(sb)
			else:
				# TRUE rotated oriented box collider matching the exact visual mesh yaw!
				_static_box(Vector3(sz.x * col_inset, maxf(sz.y, 0.7), sz.z * col_inset), pos + Vector3(0, sz.y * 0.5, 0), null, Vector3(0, rot_y, 0), grp)

		# CPU Occlusion Culling BoxOccluder3D inside large solid buildings!
		if add_to_minimap and sz.y >= 10.0 and not ("gas-station" in slug or "construction" in slug or "stilt" in slug):
			var occ := OccluderInstance3D.new()
			var bocc := BoxOccluder3D.new()
			bocc.size = Vector3(sz.x * 0.76, sz.y * 0.86, sz.z * 0.76)
			occ.occluder = bocc
			occ.position = pos + Vector3(0, sz.y * 0.43, 0)
			occ.rotation_degrees = Vector3(0, rot_y, 0)
			add_child(occ)

		# Soft ground-contact Ambient Occlusion pad beneath buildings (anchors walls to concrete!)
		if add_to_minimap and not ("stilt" in slug):
			var ao_mat := StandardMaterial3D.new()
			ao_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ao_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ao_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			ao_mat.albedo_color = Color(0.02, 0.03, 0.05, 0.28)
			var ao_pm := PlaneMesh.new()
			ao_pm.size = Vector2(sz.x * 1.14, sz.z * 1.14)
			ao_pm.material = ao_mat
			var ao_mi := MeshInstance3D.new()
			ao_mi.mesh = ao_pm
			ao_mi.position = pos + Vector3(0.0, 0.03, 0.0)
			ao_mi.rotation_degrees = Vector3(0, rot_y, 0)
			ao_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(ao_mi)

		if add_to_minimap:
			GameState.building_rects.append(Rect2(pos.x - w_aabb * 0.45, pos.z - d_aabb * 0.45, w_aabb * 0.9, d_aabb * 0.9))
	return inst


func _spawn_breakable(slug: String, pos: Vector3, rot_y: float = 0.0, mass_kg: float = 16.0) -> void:
	var ps := load("res://assets/models/hd/%s.glb" % slug) as PackedScene
	if not ps:
		return
	var sz := GameState.get_asset_size(slug, Vector3(0.6, 1.4, 0.6))
	var rb := RigidBody3D.new()
	rb.mass = mass_kg
	rb.collision_layer = 8
	rb.collision_mask = 1 | 2 | 4 | 8
	rb.sleeping = true
	rb.add_to_group("breakable")
	if "hydrant" in slug:
		rb.add_to_group("hydrant")
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(maxf(sz.x * 0.6, 0.35), maxf(sz.y * 0.9, 0.6), maxf(sz.z * 0.6, 0.35))
	col.shape = bs
	col.position = Vector3(0, bs.size.y * 0.5, 0)
	rb.add_child(col)
	var m := ps.instantiate() as Node3D
	rb.add_child(m)
	add_child(rb)
	rb.global_position = pos
	rb.rotation_degrees = Vector3(0, rot_y, 0)


func _apply_vis_range(n: Node, dist: float) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).visibility_range_end = dist
		(n as GeometryInstance3D).visibility_range_end_margin = 16.0
	for c in n.get_children():
		_apply_vis_range(c, dist)


func _make_color_lut(shadow_tint: Color, mid_tint: Color, high_tint: Color, contrast: float) -> ImageTexture:
	var img := Image.create(64, 1, false, Image.FORMAT_RGBA8)
	for i in range(64):
		var t := float(i) / 63.0
		var c := clampf((t - 0.5) * contrast + 0.5, 0.0, 1.0)
		var tint := shadow_tint.lerp(mid_tint, smoothstep(0.0, 0.55, c)).lerp(high_tint, smoothstep(0.45, 1.0, c))
		img.set_pixel(i, 0, Color(clampf(c * tint.r, 0.0, 1.0), clampf(c * tint.g, 0.0, 1.0), clampf(c * tint.b, 0.0, 1.0), 1.0))
	return ImageTexture.create_from_image(img)


func _setup_sun_and_sky() -> void:
	_hdris["day"] = load("res://assets/hdri/sky_noon.hdr")
	_hdris["sunset"] = load("res://assets/hdri/sky_sunset.hdr")
	_hdris["night"] = load("res://assets/hdri/sky_night.hdr")

	_lut_day = _make_color_lut(Color(0.95, 0.99, 1.04), Color(1.0, 1.0, 1.0), Color(1.03, 1.01, 0.96), 1.06)
	_lut_sunset = _make_color_lut(Color(0.88, 0.94, 1.08), Color(1.02, 0.98, 0.94), Color(1.08, 0.97, 0.86), 1.12)
	_lut_night = _make_color_lut(Color(0.82, 0.92, 1.14), Color(0.94, 0.98, 1.08), Color(1.08, 0.96, 0.84), 1.14)

	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_512
	_sky_mat = PanoramaSkyMaterial.new()
	_sky_mat.panorama = _hdris["sunset"]
	_sky_mat.energy_multiplier = 0.92
	sky.sky_material = _sky_mat
	_active_hdri_key = "sunset"

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.ambient_light_energy = 0.34
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 0.82
	_env.tonemap_white = 6.0
	_env.glow_enabled = true
	_env.glow_intensity = 0.34
	_env.glow_bloom = 0.06
	_env.glow_hdr_threshold = 1.25
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.08
	_env.adjustment_saturation = 1.08
	_env.adjustment_color_correction = _lut_sunset
	_active_lut_key = "sunset"
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.84, 0.66, 0.52)
	_env.fog_density = 0.0012
	_env.fog_aerial_perspective = 0.38
	_env.fog_sky_affect = 0.18

	# Forward+ desktop Vulkan only: real-time SSR, SSAO, SSIL, volumetric fog & SDFGI (ray-traced-style GI)
	# Safely skipped on Android mobile Vulkan / gl_compatibility so zero warnings or crashes occur!
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		_env.ssao_enabled = true
		_env.ssao_radius = 1.4
		_env.ssao_intensity = 1.8
		_env.ssil_enabled = true
		_env.ssr_enabled = true
		_env.ssr_max_steps = 48
		_env.volumetric_fog_enabled = true
		_env.volumetric_fog_density = 0.008
		_env.volumetric_fog_anisotropy = 0.62
		if GameState.quality >= 2:
			_env.sdfgi_enabled = true

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_blend_splits = true
	_sun.directional_shadow_max_distance = 165.0
	_sun.shadow_blur = 2.6
	_sun.shadow_bias = 0.025
	_sun.shadow_normal_bias = 1.6
	add_child(_sun)
	GameState.sun_light = _sun
	_update_day_night_lighting()


func _update_day_night_lighting() -> void:
	var h := GameState.time_of_day
	var angle_rad := (h - 6.0) / 12.0 * PI
	var elev := sin(angle_rad)
	var azim := cos(angle_rad)
	var sdir := Vector3(-azim * 0.82, maxf(elev, -0.35), -0.58).normalized()
	GameState.sun_dir = sdir

	var day_t := clampf(elev * 2.1, 0.0, 1.0)
	var sunset_t := clampf(1.0 - absf(elev - 0.16) / 0.30, 0.0, 1.0)
	var nf := 1.0 if GameState.is_night else (sunset_t * 0.58)

	var want_key := "night" if GameState.is_night else ("sunset" if sunset_t > 0.44 else "day")
	if want_key != _active_hdri_key and _hdris.has(want_key) and _hdris[want_key]:
		_sky_mat.panorama = _hdris[want_key]
		_active_hdri_key = want_key
	if want_key != _active_lut_key:
		_active_lut_key = want_key
		_env.adjustment_color_correction = _lut_night if want_key == "night" else (_lut_sunset if want_key == "sunset" else _lut_day)

	if proc_gen:
		proc_gen.set_night_factor(nf)
	for dm in _detail_mats:
		if is_instance_valid(dm):
			dm.set_shader_parameter("night_factor", nf)

	var sky_horizon := Color(0.03, 0.06, 0.13).lerp(Color(0.58, 0.72, 0.88), day_t).lerp(Color(0.95, 0.60, 0.36), sunset_t * 0.78)
	var sky_zenith := Color(0.01, 0.02, 0.07).lerp(Color(0.14, 0.38, 0.72), day_t).lerp(Color(0.22, 0.30, 0.56), sunset_t * 0.62)

	if elev > -0.04:
		_sun.light_energy = lerpf(0.68, 0.96, day_t)
		_sun.light_color = Color(1.0, 0.96, 0.88).lerp(Color(1.0, 0.70, 0.42), sunset_t * 0.68)
		_sun.rotation_degrees = Vector3(-clampf(rad_to_deg(asin(clampf(elev, 0.12, 0.94))), 12.0, 70.0), rad_to_deg(atan2(-azim, -0.58)), 0.0)
		_sky_mat.energy_multiplier = lerpf(0.64, 0.74, day_t)
		_env.ambient_light_energy = lerpf(0.28, 0.34, day_t)
		_env.tonemap_exposure = lerpf(0.84, 0.78, day_t)
	else:
		_sun.light_energy = 0.16
		_sun.light_color = Color(0.46, 0.62, 1.0)
		_sun.rotation_degrees = Vector3(-36.0, 32.0, 0.0)
		_sky_mat.energy_multiplier = 0.26
		_env.ambient_light_energy = 0.14
		_env.tonemap_exposure = 0.74

	_env.fog_light_color = sky_horizon
	if _road_mat:
		_road_mat.set_shader_parameter("sky_refl_tint", sky_horizon)
	if grass_field:
		grass_field.set_sun_dir(sdir)
	if _water_mat:
		_water_mat.set_shader_parameter("sun_dir", sdir)
		_water_mat.set_shader_parameter("sun_color", _sun.light_color)
		_water_mat.set_shader_parameter("sky_horizon", sky_horizon)
		_water_mat.set_shader_parameter("sky_zenith", sky_zenith)

	var lamps_on := GameState.is_night or sunset_t > 0.48
	for l in GameState.street_lights:
		if is_instance_valid(l): l.visible = lamps_on
	for b in GameState.street_bulbs:
		if is_instance_valid(b): b.visible = lamps_on


func _build_ground_roads_curbs_and_beach() -> void:
	# Expanded terrain base ending cleanly at boardwalk edge (Z = -96) so the ocean bay is completely open!
	var grass := _pbr_mat("grass", Vector3(96, 56, 1), 0.94, Color(0.56, 0.68, 0.48), 0.25)
	_static_box(Vector3(960, 1.0, 460), Vector3(0, -0.5, 134.0), grass)

	# Golden beach sloping smoothly into ocean bay (Z = -96 down beneath water y = -0.46 at Z ~ -116.5)
	var sand := _pbr_mat("sand", Vector3(76, 10, 1), 0.96, Color(0.90, 0.82, 0.66), 0.30)
	_static_box(Vector3(960, 0.9, 34), Vector3(0, -0.77, -112.0), sand, Vector3(-1.8, 0, 0))

	# World-space macro-variation wet asphalt shader (zero UV stretching, subtle realistic dampness!)
	_road_mat = ShaderMaterial.new()
	_road_mat.shader = load("res://assets/shaders/road_pbr_wet.gdshader")
	_road_mat.set_shader_parameter("albedo_tex", load("res://assets/textures/pbr/asphalt_color.jpg"))
	_road_mat.set_shader_parameter("normal_tex", load("res://assets/textures/pbr/asphalt_normalgl.jpg"))
	_road_mat.set_shader_parameter("rough_tex", load("res://assets/textures/pbr/asphalt_roughness.jpg"))
	_road_mat.set_shader_parameter("puddle_amount", 0.28 if GameState.quality >= 1 else 0.0)
	_road_mat.set_shader_parameter("rain_amount", 0.42 if GameState.quality >= 1 else 0.0)

	# E-W avenues (dashed centerlines & crosswalks batched by ProceduralCityGen into 2 draw calls!)
	for rz in ROAD_ZS:
		_add_flat(Vector3(388, 0.04, ROAD_W), Vector3(0, 0.015, rz), _road_mat)

	# N-S avenues
	for rx in ROAD_XS:
		_add_flat(Vector3(ROAD_W, 0.04, 286), Vector3(rx, 0.019, 44.0), _road_mat)

	# Raised sidewalk slabs using imperfect weathered concrete PBR shader!
	var sw_mat := ShaderMaterial.new()
	sw_mat.shader = load("res://assets/shaders/concrete_imperfect.gdshader")
	sw_mat.set_shader_parameter("albedo_tex", load("res://assets/textures/pbr/sidewalk_slab_color.jpg"))
	sw_mat.set_shader_parameter("normal_tex", load("res://assets/textures/pbr/sidewalk_slab_normalgl.jpg"))
	sw_mat.set_shader_parameter("rough_tex", load("res://assets/textures/pbr/sidewalk_slab_roughness.jpg"))
	var curb_mat := _pbr_mat("concrete", Vector3(6, 1, 1), 0.88, Color(0.56, 0.56, 0.54), 0.22)
	var park_lawn_mat := _pbr_mat("grass", Vector3(12, 12, 1), 0.94, Color(0.50, 0.66, 0.42), 0.28)
	var bw := 49.4
	var bd := 45.4
	for bx: float in [-128.0, -64.0, 0.0, 64.0, 128.0]:
		for bz: float in [-54.0, 6.0, 66.0, 126.0]:
			var is_park: bool = (bx == -128.0 and (bz == -54.0 or bz == 6.0)) or (bx == 0.0 and bz == 126.0)
			_static_box(Vector3(bw, 0.20, bd), Vector3(bx, 0.04, bz), park_lawn_mat if is_park else sw_mat)
			for sz_sign: float in [-1.0, 1.0]:
				_add_flat(Vector3(bw + 0.35, 0.22, 0.42), Vector3(bx, 0.05, bz + sz_sign * (bd * 0.5)), curb_mat)
			for sx_sign: float in [-1.0, 1.0]:
				_add_flat(Vector3(0.42, 0.22, bd + 0.35), Vector3(bx + sx_sign * (bw * 0.5), 0.05, bz), curb_mat)

	# Oceanfront Promenade Boardwalk
	_static_box(Vector3(390, 0.28, 7.0), Vector3(0, 0.06, -94.0), sw_mat)

	# Twin Wooden Piers extending over the bay
	var pier_mat := _pbr_mat("wood_pier", Vector3(2.5, 11, 1), 0.88, Color(0.76, 0.68, 0.60), 0.36)
	var rail_mat := _pbr_mat("wood_pier", Vector3(1.0, 10, 1), 0.90, Color(0.56, 0.48, 0.42), 0.32)
	for px in [-32.0, 32.0]:
		_static_box(Vector3(8.4, 0.28, 46.0), Vector3(px, 0.24, -118.0), pier_mat)
		for sx: float in [-3.95, 3.95]:
			_static_box(Vector3(0.20, 0.12, 45.0), Vector3(px + sx, 1.15, -118.0), rail_mat)
			_static_box(Vector3(0.14, 0.08, 45.0), Vector3(px + sx, 0.72, -118.0), rail_mat)
		for pz in [-100.0, -109.0, -118.0, -127.0, -136.0, -140.0]:
			for sx: float in [-3.95, 3.95]:
				_static_box(Vector3(0.24, 1.0, 0.24), Vector3(px + sx, 0.80, pz), rail_mat)
				_static_box(Vector3(0.55, 3.4, 0.55), Vector3(px + sx, -1.25, pz), rail_mat)


func _build_realistic_bay_water() -> void:
	var wm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 1000)
	pm.subdivide_width = 56
	pm.subdivide_depth = 32
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://assets/shaders/realistic_water.gdshader")
	_water_mat.set_shader_parameter("shore_z", -114.0)
	pm.material = _water_mat
	wm.mesh = pm
	wm.layers = 1 << 19  # Excluded from PlanarReflection camera cull_mask!
	wm.position = Vector3(0, -0.46, -320)
	add_child(wm)

	planar_refl = PlanarReflection.new()
	planar_refl.water_y = -0.46
	add_child(planar_refl)
	planar_refl.setup(_water_mat, [_road_mat])
	planar_refl.set_enabled(GameState.quality >= 1)
	GameState.planar_refl = planar_refl

	for ys in [[-68.0, -142.0, 72.0], [72.0, -148.0, -108.0], [-145.0, -162.0, 18.0]]:
		var y := _spawn_hd("luxury-motor-yacht", Vector3(ys[0], -0.62, ys[1]), ys[2], true, false, 0.82)
		_yachts.append(y)


func _build_districts_and_buildings() -> void:
	var buildings := [
		# --- OCEANFRONT ROW (Z = -54) ---
		["glass-office-building",     Vector3(-12.0, 0.14, -56.0), 0.0],
		["art-deco-skyscraper",       Vector3(14.0,  0.14, -56.0), 180.0],
		["apartment-tower-block",     Vector3(54.0,  0.14, -56.0), 180.0],
		["hotel-building",            Vector3(76.0,  0.14, -56.0), 180.0],
		["hotel-building",            Vector3(-54.0, 0.14, -56.0), 180.0],
		["art-deco-apartment-building", Vector3(-78.0, 0.14, -56.0), 0.0],
		["modern-gas-station",        Vector3(124.0, 0.14, -54.0), 180.0],
		["corner-cafe-building",      Vector3(142.0, 0.14, -44.0), -90.0],

		# --- MIDTOWN ROW (Z = 6) ---
		["art-deco-apartment-building", Vector3(-14.0, 0.14, 0.0), 0.0],
		["mid-rise-office-building",  Vector3(14.0,  0.14, 8.0), 90.0],
		["apartment-tower-block",     Vector3(-56.0, 0.14, 4.0), 0.0],
		["corner-cafe-building",      Vector3(-76.0, 0.14, 18.0), 90.0],
		["auto-repair-garage",        Vector3(52.0,  0.14, 4.0), 0.0],
		["small-retail-shop-building", Vector3(76.0, 0.14, 14.0), -90.0],
		["modern-police-station",     Vector3(128.0, 0.14, 2.0), 0.0],

		# --- PALM DRIVE HERO & CONSTRUCTION ROW (Z = 66) ---
		["building-under-construction", Vector3(-130.0, 0.14, 62.0), 0.0],
		["modern-house-exterior",     Vector3(-56.0, 0.14, 72.0), 180.0],
		["three-car-garage",          Vector3(-78.0, 0.14, 68.0), 180.0],
		["modern-house-exterior",     Vector3(-12.0, 0.14, 72.0), 180.0],
		["modern-house-exterior",     Vector3(14.0,  0.14, 72.0), 180.0],
		["stucco-apartment-building", Vector3(54.0,  0.14, 68.0), 180.0],
		["corner-cafe-building",      Vector3(76.0,  0.14, 64.0), 180.0],
		["mid-rise-office-building",  Vector3(128.0, 0.14, 68.0), 180.0],

		# --- SOUTH HIGHWAY & INDUSTRIAL ROW (Z = 126) ---
		["auto-repair-garage",        Vector3(-130.0, 0.14, 126.0), 90.0],
		["modern-house-exterior",     Vector3(-64.0,  0.14, 128.0), 180.0],
		["modern-house-exterior",     Vector3(64.0,   0.14, 128.0), 180.0],
		["stucco-apartment-building", Vector3(128.0,  0.14, 126.0), 180.0],
	]
	for b in buildings:
		_spawn_hd(b[0], b[1], b[2], true, true, 0.88)

	# Beachfront stilt houses & lifeguard tower on sand
	_spawn_hd("beach-house-on-stilts", Vector3(-124.0, -0.12, -104.0), 0.0, true, true, 0.85)
	_spawn_hd("beach-house-on-stilts", Vector3(-76.0,  -0.12, -104.0), 0.0, true, true, 0.85)
	_spawn_hd("beach-house-on-stilts", Vector3(76.0,   -0.12, -104.0), 0.0, true, true, 0.85)
	_spawn_hd("beach-house-on-stilts", Vector3(124.0,  -0.12, -104.0), 0.0, true, true, 0.85)
	_spawn_hd("lifeguard-tower",       Vector3(0.0,    -0.18, -107.0), 180.0, true, false, 0.72)

	# Central Park stone fountain centerpiece!
	_spawn_hd("stone-garden-fountain", Vector3(-128.0, 0.14, 6.0), 0.0, true, false, 0.85)
	_spawn_hd("stone-garden-fountain", Vector3(-128.0, 0.14, -54.0), 0.0, true, false, 0.85)

	# Auto Repair pad visual
	var sign_m := StandardMaterial3D.new()
	sign_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sign_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sign_m.albedo_color = Color(0.18, 0.92, 0.62, 0.34)
	var pad := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 4.2; pm.bottom_radius = 4.2; pm.height = 0.06; pm.material = sign_m
	pad.mesh = pm
	pad.position = GameState.repair_pos
	add_child(pad)


func _build_grass_and_landscaping() -> void:
	# REAL wind-animated 3D grass blades batched via MultiMeshInstance3D!
	grass_field = GrassField.new()
	add_child(grass_field)
	GameState.grass_field = grass_field

	var density := 0.55 if GameState.quality == 0 else (1.0 if GameState.quality == 1 else 1.45)
	var zones := [
		# Central Park lush lawn (excludes fountain center!)
		{"rect": Rect2(-150.0, -14.0, 44.0, 40.0), "y": 0.13, "count": 1900, "exclude_center": Vector2(-128.0, 6.0), "exclude_rad": 3.5},
		# Coastal West Park
		{"rect": Rect2(-150.0, -74.0, 44.0, 40.0), "y": 0.13, "count": 1400, "exclude_center": Vector2(-128.0, -54.0), "exclude_rad": 3.5},
		# South Metro Hub Park
		{"rect": Rect2(-22.0, 106.0, 44.0, 40.0), "y": 0.13, "count": 1200},
		# Hero Palm Drive Villa front lawns!
		{"rect": Rect2(-22.0, 56.0, 44.0, 9.0), "y": 0.13, "count": 480},
		{"rect": Rect2(-84.0, 56.0, 40.0, 9.0), "y": 0.13, "count": 320},
		# Promenade grass strips flanking palms
		{"rect": Rect2(-148.0, -96.5, 42.0, 3.0), "y": 0.19, "count": 200},
		{"rect": Rect2(44.0, -96.5, 48.0, 3.0), "y": 0.19, "count": 220},
	]
	grass_field.populate_zones(zones, density)

	# Coconut Palm rows with SOLID trunk cylinders!
	var palms := [
		-140.0, -110.0, -86.0, -58.0, -44.0, -14.0, 14.0, 44.0, 58.0, 86.0, 114.0, 142.0,
	]
	var palm_imposter_pts: Array[Vector3] = []
	for px in palms:
		var pp := Vector3(px, 0.14, -95.2)
		_spawn_hd("coconut-palm-tree", pp, randf_range(0, 360), true, false, 0.25, true, 108.0)
		palm_imposter_pts.append(pp)
	for pv in [
		Vector3(-22.0, 0.14, 57.5), Vector3(0.0, 0.14, 57.5), Vector3(22.0, 0.14, 57.5),
		Vector3(-42.0, 0.14, 57.5), Vector3(-114.0, 0.14, -6.0), Vector3(-142.0, 0.14, 18.0),
		Vector3(-142.0, 0.14, -40.0), Vector3(-114.0, 0.14, -66.0), Vector3(12.0, 0.14, 114.0),
	]:
		_spawn_hd("coconut-palm-tree", pv, randf_range(0, 360), true, false, 0.25, true, 108.0)
		palm_imposter_pts.append(pv)
	if imposters:
		imposters.build_palm_imposters(palm_imposter_pts, 92.0)

	# Hedges & 3D bushes lining parks & Palm Drive Showcase Plaza! (ALL solid!)
	for hx in [-18.0, -10.0, 6.0, 14.0]:
		_spawn_hd("boxwood-hedge-section", Vector3(hx, 0.14, 56.5), 0.0, true, false, 0.88, false, 110.0)
	for bp in [
		Vector3(-118.0, 0.14, 12.0), Vector3(-138.0, 0.14, 0.0), Vector3(-124.0, 0.14, -4.0),
		Vector3(-136.0, 0.14, -48.0), Vector3(-118.0, 0.14, -60.0), Vector3(-16.0, 0.14, 43.8),
		Vector3(16.0, 0.14, 43.8), Vector3(18.0, 0.14, 112.0), Vector3(-18.0, 0.14, 118.0),
	]:
		_spawn_hd("round-green-bush", bp, randf_range(0, 360), true, false, 0.78, false, 95.0)
		_spawn_hd("fern-bush", bp + Vector3(1.4, 0.0, 0.9), randf_range(0, 360), true, false, 0.65, false, 70.0)


func _build_street_dressing_and_props() -> void:
	# Hero Plaza & Cafe patio dressing (kills the sterile empty gray concrete look!)
	for up in [
		Vector3(-22.5, 0.14, 48.0), Vector3(21.5, 0.14, 48.0),
		Vector3(-70.0, 0.14, 16.0), Vector3(70.0, 0.14, 62.0),
		Vector3(138.0, 0.14, -40.0), Vector3(-18.0, 0.14, -93.0), Vector3(18.0, 0.14, -93.0),
	]:
		_spawn_hd("patio-umbrella", up, randf_range(0, 360), true, false, 0.45, true, 120.0)

	# Street Food Kiosks, Vending Machines, Recycling Bins, Trash Cans, Billboards!
	_spawn_hd("street-food-kiosk", Vector3(-20.0, 0.14, -12.0), 0.0, true, false, 0.85, false, 140.0)
	_spawn_hd("street-food-kiosk", Vector3(20.0, 0.14, 45.5), 180.0, true, false, 0.85, false, 140.0)
	for vm in [Vector3(-19.5, 0.14, 24.0), Vector3(19.5, 0.14, -46.0), Vector3(114.0, 0.14, -46.0)]:
		_spawn_hd("outdoor-vending-machine", vm, 0.0, true, false, 0.85, false, 95.0)
	for rb in [Vector3(-23.5, 0.14, 44.5), Vector3(23.5, 0.14, -14.5), Vector3(-108.0, 0.14, 20.0), Vector3(106.0, 0.14, 46.0)]:
		_spawn_hd("public-recycling-bin-station", rb, 0.0, true, false, 0.82, false, 90.0)
	for tb in [Vector3(-11.0, 0.14, -91.5), Vector3(11.0, 0.14, -91.5), Vector3(-39.5, 0.14, 27.0)]:
		_spawn_breakable("wheeled-trash-bin", tb, 0.0, 14.0)
	for bb in [
		[Vector3(24.0, 0.14, -44.5), -150.0],
		[Vector3(-24.0, 0.14, 26.5), 35.0],
		[Vector3(98.0, 0.14, 52.0), 180.0],
	]:
		_spawn_hd("blank-roadside-billboard", bb[0], bb[1], true, false, 0.35, true)

	# Construction Site props on West Palm block (-128, 66) — scaffolding, barriers, excavator, forklift!
	_spawn_hd("steel-scaffolding-section", Vector3(-121.0, 0.14, 62.0), 0.0, true, false, 0.85)
	_spawn_hd("steel-scaffolding-section", Vector3(-121.0, 0.14, 66.0), 0.0, true, false, 0.85)
	_spawn_hd("yellow-excavator", Vector3(-142.0, 0.14, 72.0), 40.0, true, false, 0.82)
	_spawn_hd("forklift", Vector3(-114.0, 0.14, 76.0), -65.0, true, false, 0.82)
	for bx in [-144.0, -138.0, -132.0, -126.0, -120.0, -114.0]:
		_spawn_hd("concrete-jersey-barrier", Vector3(bx, 0.14, 46.5), 0.0, true, false, 0.90)
	_spawn_hd("plastic-water-filled-barrier", Vector3(-106.0, 0.14, 56.0), 90.0, true, false, 0.90)
	_spawn_hd("road-barricade", Vector3(-106.0, 0.14, 64.0), 90.0, true, false, 0.90)

	# Bus stops, benches, planters — ALL WITH SOLID COLLISION!
	_spawn_hd("bus-stop-shelter", Vector3(-23.0, 0.14, -32.0), 0.0, true, false, 0.82)
	_spawn_hd("bus-stop-shelter", Vector3(23.0, 0.14, 27.5), 180.0, true, false, 0.82)
	_spawn_hd("bus-stop-shelter", Vector3(87.0, 0.14, 27.5), 180.0, true, false, 0.82)
	for bp in [
		Vector3(-18.0, 0.16, -92.0), Vector3(18.0, 0.16, -92.0), Vector3(50.0, 0.16, -92.0), Vector3(-50.0, 0.16, -92.0),
		Vector3(-121.0, 0.16, 4.0), Vector3(-135.0, 0.16, 8.0),
	]:
		_spawn_hd("wooden-park-bench", bp, 180.0, true, false, 0.88, false, 95.0)
	for cp in [Vector3(-18.5, 0.14, 52.0), Vector3(18.5, 0.14, 52.0), Vector3(-4.0, 0.14, 52.0)]:
		_spawn_hd("concrete-cube-planter", cp, 0.0, true, false, 0.90, false, 90.0)

	# Breakable fire hydrants, stop signs & traffic cones (no more pass-through!)
	for hp in [Vector3(-24.5, 0.14, 27.5), Vector3(24.5, 0.14, -16.0), Vector3(24.5, 0.14, 44.0), Vector3(-24.5, 0.14, -76.0), Vector3(104.5, 0.14, 27.5)]:
		_spawn_breakable("red-fire-hydrant", hp, 0.0, 22.0)
	for sp in [Vector3(-40.5, 0.14, 44.5), Vector3(40.5, 0.14, -16.0), Vector3(104.5, 0.14, 44.5)]:
		_spawn_breakable("red-octagonal-stop-sign", sp, 0.0, 14.0)
	var cone_ps := load("res://assets/models/cars/cone.glb") as PackedScene
	for cp in [
		Vector3(-22, 0.45, 43.0), Vector3(-20.2, 0.45, 43.0), Vector3(-116, 0.45, 44.5),
		Vector3(-118, 0.45, 44.5), Vector3(24, 0.45, -18.5), Vector3(-2, 0.45, -77.5), Vector3(2, 0.45, -77.5),
	]:
		var rb := RigidBody3D.new()
		rb.mass = 3.0; rb.collision_layer = 8; rb.collision_mask = 1 | 2 | 4 | 8
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new(); bs.size = Vector3(0.55, 0.85, 0.55); col.shape = bs; rb.add_child(col)
		if cone_ps:
			var m := cone_ps.instantiate() as Node3D; m.scale = Vector3.ONE * 1.4; m.position = Vector3(0, -0.4, 0); rb.add_child(m)
		add_child(rb)
		rb.global_position = cp


func _build_streetlamps_and_signals() -> void:
	var lamp_bulb_mat := StandardMaterial3D.new()
	lamp_bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_bulb_mat.albedo_color = Color(1.0, 0.90, 0.68)
	lamp_bulb_mat.emission_enabled = true
	lamp_bulb_mat.emission = Color(1.0, 0.86, 0.56)
	lamp_bulb_mat.emission_energy_multiplier = 4.6

	var placed_lights := 0
	for rx in [-104.0, -39.5, -24.5, 24.5, 39.5, 104.0]:
		var arm_dir: float = 1.0 if rx in [-104.0, -39.5, 24.5] else -1.0
		var lamp_yaw: float = 90.0 if arm_dir > 0.0 else -90.0
		for lz in [-76.0, -33.0, 27.5, 46.5, 104.0]:
			_spawn_hd("modern-led-street-light", Vector3(rx, 0.14, lz), lamp_yaw, true, false, 0.25, true, 165.0)
			if placed_lights < 10 and lz in [-33.0, 27.5, 46.5] and absf(rx) in [24.5, 104.0]:
				var omni := OmniLight3D.new()
				omni.position = Vector3(rx + arm_dir * 1.6, 6.6, lz)
				omni.light_color = Color(1.0, 0.84, 0.56)
				omni.light_energy = 7.4
				omni.omni_range = 34.0
				omni.shadow_enabled = false
				omni.visible = GameState.is_night
				add_child(omni)
				GameState.street_lights.append(omni)
				if fx_atmosphere:
					fx_atmosphere.add_lamp_volumetric_cone(Vector3(rx + arm_dir * 1.6, 7.1, lz))
				placed_lights += 1
			var bm := MeshInstance3D.new()
			var sm := BoxMesh.new(); sm.size = Vector3(0.45, 0.10, 0.22); sm.material = lamp_bulb_mat
			bm.mesh = sm
			bm.position = Vector3(rx + arm_dir * 1.6, 7.22, lz)
			bm.visible = GameState.is_night
			add_child(bm)
			GameState.street_bulbs.append(bm)

	for px in [-68.0, -32.0, 0.0, 32.0, 68.0]:
		_spawn_hd("double-arm-street-lamp", Vector3(px, 0.14, -91.0), 0.0, true, false, 0.25, true, 175.0)

	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.18, 0.20, 0.22); pole_mat.metallic = 0.72; pole_mat.roughness = 0.36
	for ix in [-96.0, -32.0, 32.0, 96.0]:
		for iz in [-24.0, 36.0, 96.0]:
			var base := Vector3(ix + 7.9, 0.14, iz + 7.9)
			_static_box(Vector3(0.26, 5.8, 0.26), base + Vector3(0, 2.9, 0), pole_mat)
			_spawn_hd("three-lamp-traffic-light", base + Vector3(0, 4.9, 0.26), 0.0)
			_spawn_hd("three-lamp-traffic-light", base + Vector3(0.26, 4.9, 0), 90.0)
			var bulbs := []
			for i in range(6):
				var b := MeshInstance3D.new()
				var s := SphereMesh.new(); s.radius = 0.14; s.height = 0.24
				var mm := StandardMaterial3D.new()
				mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mm.albedo_color = Color(1.0, 0.18, 0.14) if (i % 3 == 0) else (Color(1.0, 0.84, 0.18) if (i % 3 == 1) else Color(0.18, 0.98, 0.44))
				s.material = mm; b.mesh = s
				var row := i % 3; var is_ew := i >= 3
				b.position = base + Vector3(0.32 if is_ew else 0.0, 5.75 - row * 0.28, 0.0 if is_ew else 0.32)
				add_child(b); bulbs.append(b)
			_signal_bulbs.append(bulbs)


func _build_metro() -> void:
	metro = MetroSystem.new()
	add_child(metro)
	GameState.metro_system = metro


func _build_reflection_probes() -> void:
	# Local ReflectionProbes so car paint & glass reflect nearby skyscrapers/lamps on Mobile Vulkan!
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return
	for rp_pos in [
		[Vector3(0.0, 6.0, 36.0), Vector3(72, 26, 72)],
		[Vector3(0.0, 10.0, -32.0), Vector3(90, 36, 80)],
		[Vector3(-128.0, 6.0, 6.0), Vector3(60, 22, 60)],
	]:
		var probe := ReflectionProbe.new()
		probe.position = rp_pos[0]
		probe.size = rp_pos[1]
		probe.intensity = 0.85
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.box_projection = true
		add_child(probe)


func _spawn_vehicles_and_traffic() -> void:
	var list := [
		# Hero Showcase Plaza on Palm Drive facing North toward Elevated Metro + Glass Skyscrapers!
		["concept", "APEX CONCEPT", "car_concept", Vector3(-12.5, 0.22, 49.5), 180.0, false, Color(0.68, 0.06, 0.09), false, "x", 1.0],
		["race",    "GT3 RACE",     "gt-race-car", Vector3(-1.5,  0.22, 49.5), 180.0, false, Color(0.95, 0.42, 0.12), false, "x", 1.0],
		["bike",    "APEX R1",      "red-sport-bike-motorcycle", Vector3(-7.0, 0.22, 47.5), 160.0, false, Color(0.86, 0.14, 0.12), false, "x", 1.0],
		["sports",  "SOLARIS GT",   "red-sports-car", Vector3(-44.0, 0.22, 49.5), 180.0, false, Color(0.84, 0.14, 0.12), false, "x", 1.0],
		["sports",  "V8 MUSCLE",    "modern-muscle-car", Vector3(-68.0, 0.22, 49.5), 180.0, false, Color(0.32, 0.34, 0.36), false, "x", 1.0],
		["bike",    "COAST R6",     "blue-sport-bike-motorcycle", Vector3(23.5, 0.22, -88.5), 90.0, false, Color(0.14, 0.44, 0.88), false, "x", 1.0],
		["truck",   "CARGO TRUCK",  "white-box-truck", Vector3(-22.0, 0.22, 39.2), -90.0, false, Color(0.92, 0.92, 0.92), false, "x", 1.0],
		["truck",   "DELIVERY VAN", "white-delivery-van", Vector3(44.0, 0.22, -30.0), 0.0, false, Color(0.90, 0.90, 0.88), false, "x", 1.0],

		# Police HQ Parked Cruisers (REAL vehicles at the police station — no random foot cops!)
		["police",  "INTERCEPTOR",  "black-and-white-police-car", Vector3(118.0, 0.22, 16.0), 0.0, true, Color(0.10, 0.12, 0.16), false, "x", 1.0],
		["police",  "UNMARKED",     "unmarked-police-sedan",      Vector3(128.0, 0.22, 16.0), 0.0, true, Color(0.10, 0.11, 0.13), false, "x", 1.0],
		["police",  "SWAT SUV",     "police-suv",                 Vector3(138.0, 0.22, 16.0), 0.0, true, Color(0.08, 0.10, 0.14), false, "x", 1.0],
		["bike",    "POLICE MOTO",  "police-motorcycle",          Vector3(112.0, 0.22, 16.0), 0.0, true, Color(0.92, 0.93, 0.95), false, "x", 1.0],

		# Graph-based Smart Autonomous Traffic (turns at intersections with blinkers!)
		["bus",     "SUNBAY BUS",   "city-transit-bus",        Vector3(-64.0, 0.24, 39.4), 90.0,  false, Color(0.14, 0.48, 0.82), true, "x", 1.0],
		["sports",  "CITY TAXI",    "yellow-taxi-cab",         Vector3(-76.0, 0.22, -20.6), 90.0, false, Color(0.95, 0.78, 0.14), true, "x", 1.0],
		["suv",     "METRO SUV",    "black-suv",               Vector3(62.0,  0.22, -27.4), -90.0, false, Color(0.14, 0.15, 0.18), true, "x", -1.0],
		["sports",  "EXECUTIVE",    "black-sedan-car",         Vector3(-56.0, 0.22, 32.6), -90.0, false, Color(0.12, 0.13, 0.15), true, "x", -1.0],
		["suv",     "PARAMEDIC",    "paramedic-response-suv",  Vector3(35.4,  0.22, -60.0), 0.0,  false, Color(0.94, 0.94, 0.96), true, "z", 1.0],
		["suv",     "AMBULANCE",    "white-ambulance",         Vector3(-28.6, 0.22, 68.0), 180.0, false, Color(0.94, 0.94, 0.96), true, "z", -1.0],
		["sports",  "GRAND TOURER", "grand-tourer-coupe",      Vector3(99.4,  0.22, 58.0), 180.0, false, Color(0.45, 0.16, 0.18), true, "z", -1.0],
	]
	for spec in list:
		_create_vehicle(spec[0], spec[1], spec[2], spec[3], spec[4], spec[5], spec[6], spec[7], spec[8], spec[9])


func _create_vehicle(id: String, nm: String, slug: String, pos: Vector3, yaw_deg: float, pol: bool, tint: Color, traf: bool, ax: String, dr: float) -> DrivableVehicle:
	var v := DrivableVehicle.new()
	v.vehicle_id = id; v.display_name = nm; v.model_slug = slug
	v.model_path = "res://assets/models/hd/%s.glb" % slug
	v.is_police = pol; v.paint_tint = tint; v.is_traffic = traf
	v.traffic_axis = ax; v.traffic_dir = dr
	add_child(v)
	v.global_position = pos
	v.rotation_degrees = Vector3(0, yaw_deg, 0)
	GameState.vehicles.append(v)
	if pol: GameState.police_vehicles.append(v)
	if traf: GameState.traffic_vehicles.append(v)
	return v


func dispatch_police_unit(swat: bool) -> void:
	# Spawns a real cruiser on a distant avenue OUTSIDE camera view — drives in, brakes, opens doors, officers exit!
	var info := TrafficGraph.find_police_spawn_road(GameState.get_active_pos())
	var slug := "police-suv" if swat else ("unmarked-police-sedan" if randf() > 0.5 else "black-and-white-police-car")
	var nm := "SWAT SUV" if swat else "INTERCEPTOR"
	_create_vehicle("police", nm, slug, info["pos"], float(info["yaw"]), true, Color(0.08, 0.10, 0.14), false, str(info["axis"]), float(info["dir"]))
	GameState.toast.emit("DISPATCH: %s INBOUND" % nm)


func _spawn_workers_and_citizens() -> void:
	# Diverse cohesive realistic Mixamo PBR role archetypes (NO random floating foot cops!)
	var roster := [
		# Construction crew with yellow hardhats at West Palm Construction Site
		{"role": "construction", "pts": [Vector3(-124, 0.16, 48.0), Vector3(-110, 0.16, 48.0)]},
		{"role": "construction", "pts": [Vector3(-138, 0.16, 52.0), Vector3(-122, 0.16, 54.0)]},
		{"role": "construction", "pts": [Vector3(-118, 0.16, 70.0), Vector3(-132, 0.16, 70.0)]},

		# Street Cleaners / Maintenance crew with brooms
		{"role": "cleaner", "pts": [Vector3(-120, 0.16, 14.0), Vector3(-136, 0.16, 14.0)]},
		{"role": "cleaner", "pts": [Vector3(-18, 0.16, 44.5), Vector3(16, 0.16, 44.5)]},
		{"role": "cleaner", "pts": [Vector3(44, 0.16, 44.0), Vector3(76, 0.16, 44.0)]},

		# Paramedics near ambulance / plaza
		{"role": "paramedic", "pts": [Vector3(48, 0.16, 22.0), Vector3(64, 0.16, 22.0)]},
		{"role": "paramedic", "pts": [Vector3(122, 0.16, 24.0), Vector3(134, 0.16, 24.0)]},

		# Business Commuters with briefcases heading to/from Metro Stations!
		{"role": "commuter", "pts": [Vector3(-16, 0.16, -15.5), Vector3(16, 0.16, -15.5)]},
		{"role": "commuter", "pts": [Vector3(-16, 0.16, 86.0), Vector3(16, 0.16, 86.0)]},
		{"role": "commuter", "pts": [Vector3(-82, 0.16, 26.0), Vector3(-82, 0.16, 46.0)]},
		{"role": "commuter", "pts": [Vector3(18, 0.16, 42.5), Vector3(18, 0.16, -10.0)]},

		# Beachgoers & Promenade strollers
		{"role": "beach", "pts": [Vector3(-22, 0.16, -92.5), Vector3(22, 0.16, -92.5)]},
		{"role": "beach", "pts": [Vector3(-60, 0.16, -92.5), Vector3(-38, 0.16, -92.5)]},
		{"role": "beach", "pts": [Vector3(40, 0.16, -92.5), Vector3(72, 0.16, -92.5)]},
	]
	for item in roster:
		var n := PedNPC.new()
		n.is_police = false
		n.role = str(item["role"])
		n.model_path = "res://assets/models/chars/soldier.glb"
		n.faces_neg_z = true
		var pts: Array[Vector3] = []
		for p in item["pts"]:
			pts.append(p)
		n.patrol_points = pts
		add_child(n)
		n.global_position = pts[0]
		GameState.npcs.append(n)


func _build_mission_beacon() -> void:
	_mission_beacon = Node3D.new()
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new(); cyl.top_radius = 1.8; cyl.bottom_radius = 1.8; cyl.height = 28.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.98, 0.78, 0.22, 0.22)
	cyl.material = mat; beam.mesh = cyl; beam.position = Vector3(0, 14.0, 0)
	_mission_beacon.add_child(beam)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = 2.0; tm.outer_radius = 2.35
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.98, 0.82, 0.24)
	tm.material = rm; ring.mesh = tm; ring.position = Vector3(0, 0.28, 0)
	_mission_beacon.add_child(ring)
	_mission_beacon.visible = false
	add_child(_mission_beacon)


func _start_mission(idx: int) -> void:
	GameState.mission_idx = idx % MISSIONS.size()
	GameState.mission_cp_idx = 0
	GameState.mission_active = true
	var m: Dictionary = MISSIONS[GameState.mission_idx]
	GameState.mission_title = m.title
	GameState.mission_reward = m.reward
	var pts: Array = m.points
	GameState.mission_pos = pts[0]
	_mission_beacon.global_position = GameState.mission_pos
	_mission_beacon.visible = GameState.game_started
	GameState.mission_changed.emit(m.title, "CP 1 / %d  •  +$%d" % [pts.size(), m.reward], true)


func _setup_ocean_ambience() -> void:
	var a := AudioStreamPlayer.new()
	var st := load("res://assets/audio/ocean_ambience.wav") as AudioStreamWAV
	if st:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = int(st.get_length() * st.mix_rate)
		a.stream = st; a.volume_db = -16.0; a.autoplay = true
	add_child(a)


func _setup_player_and_hud() -> void:
	foot_player = FootPlayer.new()
	add_child(foot_player)
	foot_player.global_position = Vector3(-9.8, 0.24, 44.2)
	foot_player.set_yaw(0.0)
	foot_player.set_active(false)
	GameState.foot_player = foot_player

	_menu_cam = Camera3D.new()
	_menu_cam.fov = 56.0
	_menu_cam.far = 480.0
	add_child(_menu_cam)
	_menu_cam.look_at_from_position(Vector3(-17.5, 4.2, 57.5), Vector3(-4.0, 7.2, -16.0), Vector3.UP)
	_menu_cam.current = true

	hud = SunbayHUD.new()
	add_child(hud)
	hud.bind_foot_player(foot_player)
	metro.station_proximity_changed.connect(func(near: bool, st_name: String) -> void:
		_near_station = near
		_near_station_name = st_name
		hud.set_metro_prompt(near, st_name)
	)
	hud.play_pressed.connect(func() -> void:
		_menu_cam.current = false
		foot_player.set_active(true)
		if _mission_beacon: _mission_beacon.visible = true
	)


func _process(delta: float) -> void:
	_update_day_night_lighting()
	if fx_atmosphere:
		var cam := get_viewport().get_camera_3d()
		var cpos := cam.global_position if cam else GameState.get_active_pos()
		var h := GameState.time_of_day
		var elev := sin((h - 6.0) / 12.0 * PI)
		var st := clampf(1.0 - absf(elev - 0.16) / 0.30, 0.0, 1.0)
		fx_atmosphere.update_atmosphere(cpos, 1.0 if GameState.is_night else (st * 0.58))

	var t := Time.get_ticks_msec() * 0.001
	for i in range(_yachts.size()):
		if is_instance_valid(_yachts[i]):
			_yachts[i].position.y = -0.62 + sin(t * 1.1 + i * 2.1) * 0.14
			_yachts[i].rotation.z = sin(t * 0.8 + i) * 0.025

	var sig := GameState.signal_phase
	for bulbs in _signal_bulbs:
		bulbs[0].visible = (sig != 0 and sig != 1)
		bulbs[1].visible = (sig == 1)
		bulbs[2].visible = (sig == 0)
		bulbs[3].visible = (sig != 2 and sig != 3)
		bulbs[4].visible = (sig == 3)
		bulbs[5].visible = (sig == 2)

	if _menu_cam and _menu_cam.current:
		_menu_t += delta * 0.16
		var x := -15.5 + sin(_menu_t) * 7.5
		var z := 58.0 + cos(_menu_t * 0.65) * 2.2
		_menu_cam.position = Vector3(x, 4.0 + sin(_menu_t * 0.5) * 0.5, z)
		_menu_cam.look_at(Vector3(-3.0, 6.8, -16.0), Vector3.UP)

	if not GameState.game_started:
		return

	if GameState.mission_active:
		_mission_beacon.rotate_y(delta * 1.4)
		var ppos := GameState.get_active_pos()
		if Vector2(ppos.x - GameState.mission_pos.x, ppos.z - GameState.mission_pos.z).length() < 6.0:
			var m: Dictionary = MISSIONS[GameState.mission_idx]
			var pts: Array = m.points
			GameState.mission_cp_idx += 1
			GameState.play_sfx("res://assets/audio/car_door.wav", -2.0, 1.8)
			if GameState.mission_cp_idx >= pts.size():
				GameState.cash += int(m.reward)
				GameState.missions_completed += 1
				GameState.unlock_area(m.area)
				GameState.toast.emit("%s COMPLETE! +$%d" % [m.title, int(m.reward)])
				GameState.save_game()
				GameState.stats_changed.emit()
				_start_mission(GameState.mission_idx + 1)
			else:
				GameState.mission_pos = pts[GameState.mission_cp_idx]
				_mission_beacon.global_position = GameState.mission_pos
				GameState.mission_changed.emit(m.title, "CP %d / %d  •  +$%d" % [GameState.mission_cp_idx + 1, pts.size(), m.reward], true)

	_repair_cooldown = maxf(0.0, _repair_cooldown - delta)
	if GameState.active_vehicle and is_instance_valid(GameState.active_vehicle) and _repair_cooldown <= 0.0:
		var v := GameState.active_vehicle as DrivableVehicle
		if v and v.hull_hp < 98.0 and v.global_position.distance_to(GameState.repair_pos) < 5.6:
			v.repair_full()
			_repair_cooldown = 4.0
