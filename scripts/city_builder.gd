extends Node3D

var foot_player: FootPlayer
var hud: SunbayHUD
var _menu_cam: Camera3D
var _menu_t: float = 0.0
var _sky_mat: PanoramaSkyMaterial
var _env: Environment
var _sun: DirectionalLight3D
var _water_mat: ShaderMaterial
var _yachts: Array[Node3D] = []
var _hdris: Dictionary = {}
var _active_hdri_key: String = ""

# Live Traffic Signal bulbs [ns_red, ns_yel, ns_grn, ew_red, ew_yel, ew_grn]
var _signal_bulbs: Array[Array] = []

# Mission checkpoint beacon & repair bay
var _mission_beacon: Node3D
var _repair_pos := Vector3(49.0, 0.2, 16.0)
var _repair_cooldown: float = 0.0

const ROAD_XS := [-96.0, -32.0, 32.0, 96.0]
const ROAD_ZS := [-84.0, -24.0, 36.0, 96.0]
const ROAD_W := 13.0

const MISSIONS := [
	{
		"title": "COASTAL SPRINT",
		"reward": 400,
		"area": "PIER DISTRICT",
		"points": [Vector3(0.0, 0.2, 36.0), Vector3(32.0, 0.2, -24.0), Vector3(32.0, 0.2, -108.0)],
	},
	{
		"title": "AUTO REPAIR RUN",
		"reward": 550,
		"area": "EAST PLAZA",
		"points": [Vector3(-14.0, 0.2, 36.0), Vector3(32.0, 0.2, 36.0), Vector3(49.0, 0.2, 16.0)],
	},
	{
		"title": "BAYSIDE CIRCUIT",
		"reward": 800,
		"area": "SOUTH HIGHWAY",
		"points": [Vector3(-32.0, 0.2, -84.0), Vector3(-96.0, 0.2, -24.0), Vector3(-32.0, 0.2, 96.0)],
	},
]


func _ready() -> void:
	GameState.reset_refs()
	GameState.world_root = self
	GameState.init_fx_pool(self)
	_setup_sun_and_sky()
	_build_ground_roads_and_beach()
	_build_realistic_bay_water()
	_build_downtown_and_villas()
	_build_repair_bay_and_props()
	_build_streetlamps_and_signals()
	_spawn_vehicles_and_traffic()
	_spawn_npcs_and_police()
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
	if ResourceLoader.exists(c_path):
		m.albedo_texture = load(c_path)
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
		m.ao_light_affect = 0.42
	m.uv1_scale = uv
	return m


func _static_box(size: Vector3, pos: Vector3, mat: Material = null, rot_deg := Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.rotation_degrees = rot_deg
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
	add_child(mi)


func _spawn_hd(slug: String, pos: Vector3, rot_y: float = 0.0, add_col := false, add_to_minimap := false, col_inset: float = 0.90) -> Node3D:
	var path := "res://assets/models/hd/%s.glb" % slug
	var ps := load(path) as PackedScene
	if not ps:
		return Node3D.new()
	var inst := ps.instantiate() as Node3D
	inst.position = pos
	inst.rotation_degrees = Vector3(0, rot_y, 0)
	add_child(inst)

	if add_col or add_to_minimap:
		var sz := GameState.get_asset_size(slug, Vector3(12, 18, 12))
		var swapped := (int(abs(round(rot_y))) % 180) == 90
		var w := sz.z if swapped else sz.x
		var d := sz.x if swapped else sz.z
		if add_col:
			_static_box(Vector3(w * col_inset, sz.y, d * col_inset), pos + Vector3(0, sz.y * 0.5, 0))
		if add_to_minimap:
			GameState.building_rects.append(Rect2(pos.x - w * 0.45, pos.z - d * 0.45, w * 0.9, d * 0.9))
	return inst


func _setup_sun_and_sky() -> void:
	_hdris["day"] = load("res://assets/hdri/sky_noon.hdr")
	_hdris["sunset"] = load("res://assets/hdri/sky_sunset.hdr")
	_hdris["night"] = load("res://assets/hdri/sky_night.hdr")

	var sky := Sky.new()
	_sky_mat = PanoramaSkyMaterial.new()
	_sky_mat.panorama = _hdris["sunset"]
	_sky_mat.energy_multiplier = 0.82
	sky.sky_material = _sky_mat
	_active_hdri_key = "sunset"

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.ambient_light_energy = 0.36
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 0.72
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.08
	_env.adjustment_saturation = 1.06
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.84, 0.62, 0.48)
	_env.fog_density = 0.0014
	_env.fog_sky_affect = 0.16

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 140.0
	_sun.shadow_blur = 1.3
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
	var sunset_t := clampf(1.0 - absf(elev - 0.14) / 0.28, 0.0, 1.0)

	# Swap real Poly Haven HDRI panorama seamlessly by time of day!
	var want_key := "night" if GameState.is_night else ("sunset" if sunset_t > 0.42 else "day")
	if want_key != _active_hdri_key and _hdris.has(want_key) and _hdris[want_key]:
		_sky_mat.panorama = _hdris[want_key]
		_active_hdri_key = want_key

	var sky_horizon := Color(0.05, 0.08, 0.16).lerp(Color(0.56, 0.70, 0.86), day_t).lerp(Color(0.88, 0.52, 0.32), sunset_t * 0.82)
	var sky_zenith := Color(0.02, 0.04, 0.10).lerp(Color(0.12, 0.34, 0.68), day_t).lerp(Color(0.20, 0.24, 0.48), sunset_t * 0.65)

	if elev > -0.04:
		_sun.light_energy = lerpf(0.66, 1.18, day_t)
		_sun.light_color = Color(1.0, 0.96, 0.88).lerp(Color(1.0, 0.66, 0.40), sunset_t * 0.72)
		_sun.rotation_degrees = Vector3(-clampf(rad_to_deg(asin(clampf(elev, 0.10, 0.94))), 10.0, 70.0), rad_to_deg(atan2(-azim, -0.58)), 0.0)
		_sky_mat.energy_multiplier = lerpf(0.78, 0.94, day_t)
		_env.ambient_light_energy = lerpf(0.36, 0.46, day_t)
	else:
		# Crisp starlight coastal midnight — buildings & cars stay richly legible!
		_sun.light_energy = 0.72
		_sun.light_color = Color(0.66, 0.78, 1.0)
		_sun.rotation_degrees = Vector3(-36.0, 32.0, 0.0)
		_sky_mat.energy_multiplier = 0.92
		_env.ambient_light_energy = 0.48

	_env.fog_light_color = sky_horizon

	if _water_mat:
		_water_mat.set_shader_parameter("sun_dir", sdir)
		_water_mat.set_shader_parameter("sun_color", _sun.light_color)
		_water_mat.set_shader_parameter("sky_horizon", sky_horizon)
		_water_mat.set_shader_parameter("sky_zenith", sky_zenith)

	var lamps_on := GameState.is_night or sunset_t > 0.50
	for l in GameState.street_lights:
		if is_instance_valid(l):
			l.visible = lamps_on
	for b in GameState.street_bulbs:
		if is_instance_valid(b):
			b.visible = lamps_on


func _build_ground_roads_and_beach() -> void:
	var grass := _pbr_mat("grass", Vector3(42, 34, 1), 0.94, Color(0.72, 0.80, 0.68), 0.25)
	_static_box(Vector3(340, 1.0, 240), Vector3(0, -0.5, 26), grass)

	var sand := _pbr_mat("sand", Vector3(36, 8, 1), 0.96, Color(0.90, 0.83, 0.68), 0.30)
	_static_box(Vector3(360, 0.9, 30), Vector3(0, -0.72, -108), sand, Vector3(-1.8, 0, 0))

	var asphalt_ew := _pbr_mat("asphalt", Vector3(24, 1.1, 1), 0.84, Color(0.54, 0.55, 0.58), 0.30)
	var asphalt_ns := _pbr_mat("asphalt", Vector3(1.1, 18, 1), 0.84, Color(0.54, 0.55, 0.58), 0.30)
	var stripe_y := StandardMaterial3D.new()
	stripe_y.albedo_color = Color(0.88, 0.72, 0.18)
	stripe_y.roughness = 0.74
	var stripe_w := StandardMaterial3D.new()
	stripe_w.albedo_color = Color(0.88, 0.88, 0.86)
	stripe_w.roughness = 0.76

	for rz in ROAD_ZS:
		_add_flat(Vector3(310, 0.04, ROAD_W), Vector3(0, 0.015, rz), asphalt_ew)
		var x := -140.0
		while x < 140.0:
			var near_ix := false
			for rx in ROAD_XS:
				if absf(x - rx) < 9.5:
					near_ix = true
			if not near_ix:
				_add_flat(Vector3(4.0, 0.015, 0.20), Vector3(x, 0.038, rz), stripe_y)
			x += 9.0

	for rx in ROAD_XS:
		_add_flat(Vector3(ROAD_W, 0.04, 218), Vector3(rx, 0.019, 18.5), asphalt_ns)
		var z := -84.0
		while z < 126.0:
			var near_iz := false
			for rz in ROAD_ZS:
				if absf(z - rz) < 9.5:
					near_iz = true
			if not near_iz:
				_add_flat(Vector3(0.20, 0.015, 4.0), Vector3(rx, 0.041, z), stripe_y)
			z += 9.0

	for ix in [-32.0, 32.0]:
		for iz in [-24.0, 36.0]:
			for k in range(-2, 3):
				var off := float(k) * 2.0
				_add_flat(Vector3(0.85, 0.012, 2.8), Vector3(ix + off, 0.044, iz + 8.1), stripe_w)
				_add_flat(Vector3(0.85, 0.012, 2.8), Vector3(ix + off, 0.044, iz - 8.1), stripe_w)
				_add_flat(Vector3(2.8, 0.012, 0.85), Vector3(ix + 8.1, 0.044, iz + off), stripe_w)
				_add_flat(Vector3(2.8, 0.012, 0.85), Vector3(ix - 8.1, 0.044, iz + off), stripe_w)

	var sw_mat := _pbr_mat("sidewalk_slab", Vector3(14, 14, 1), 0.90, Color(0.84, 0.83, 0.81), 0.08)
	for bx in [-64.0, 0.0, 64.0]:
		for bz in [-54.0, 6.0, 66.0]:
			_static_box(Vector3(49.5, 0.16, 45.5), Vector3(bx, 0.025, bz), sw_mat)

	_static_box(Vector3(300, 0.24, 6.5), Vector3(0, 0.06, -93.0), sw_mat)

	var conc := _pbr_mat("sidewalk_slab", Vector3(16, 4, 1), 0.88, Color(0.76, 0.76, 0.74), 0.06)
	_add_flat(Vector3(44, 0.05, 11.5), Vector3(-14.0, 0.095, 48.0), conc)

	var pier_mat := _pbr_mat("wood_pier", Vector3(2.5, 11, 1), 0.88, Color(0.78, 0.72, 0.66), 0.38)
	var rail_mat := _pbr_mat("wood_pier", Vector3(1.0, 10, 1), 0.90, Color(0.60, 0.54, 0.48), 0.35)
	for px in [-32.0, 32.0]:
		_static_box(Vector3(8.4, 0.28, 44.0), Vector3(px, 0.24, -115.5), pier_mat)
		for sx in [-3.95, 3.95]:
			_static_box(Vector3(0.20, 0.12, 43.0), Vector3(px + sx, 1.15, -115.5), rail_mat)
			_static_box(Vector3(0.14, 0.08, 43.0), Vector3(px + sx, 0.72, -115.5), rail_mat)
		for pz in [-98.0, -106.0, -114.0, -122.0, -130.0, -137.0]:
			for sx in [-3.95, 3.95]:
				_static_box(Vector3(0.24, 1.0, 0.24), Vector3(px + sx, 0.80, pz), rail_mat)
				_static_box(Vector3(0.55, 3.4, 0.55), Vector3(px + sx, -1.25, pz), rail_mat)


func _build_realistic_bay_water() -> void:
	var wm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1200, 900)
	pm.subdivide_width = 56
	pm.subdivide_depth = 32
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://assets/shaders/realistic_water.gdshader")
	pm.material = _water_mat
	wm.mesh = pm
	wm.position = Vector3(0, -0.46, -250)
	add_child(wm)

	# Real HD Luxury Motor Yachts gently bobbing in the bay!
	for ys in [[-60.0, -138.0, 72.0], [64.0, -144.0, -108.0]]:
		var y := _spawn_hd("luxury-motor-yacht", Vector3(ys[0], -0.62, ys[1]), ys[2])
		_yachts.append(y)


func _build_downtown_and_villas() -> void:
	# Downtown Coastal Skyline (ALL real HD CC0 architecture!)
	var buildings := [
		# Oceanfront Skyline (Z = -54)
		["modern-office-skyscraper", Vector3(-14.0, 0.10, -54.0), 0.0],
		["art-deco-skyscraper", Vector3(14.0, 0.10, -54.0), 180.0],
		["apartment-tower-block", Vector3(54.0, 0.10, -54.0), 180.0],
		["hotel-building", Vector3(76.0, 0.10, -54.0), 180.0],
		["hotel-building", Vector3(-52.0, 0.10, -54.0), 180.0],
		["art-deco-apartment-building", Vector3(-76.0, 0.10, -54.0), 0.0],

		# Midtown Boulevard (Z = 6) — windowed facades face main boulevard & Palm Drive!
		["art-deco-apartment-building", Vector3(-14.0, 0.10, -2.0), 0.0],
		["modern-office-skyscraper", Vector3(14.0, 0.10, 12.0), 90.0],
		["stucco-apartment-building", Vector3(76.0, 0.10, -4.0), -90.0],
		["small-retail-shop-building", Vector3(76.0, 0.10, 18.0), -90.0],
		["apartment-tower-block", Vector3(-54.0, 0.10, 4.0), 0.0],
		["stucco-apartment-building", Vector3(-76.0, 0.10, 14.0), 90.0],

		# Palm Drive Modern Villas (Z = 66, facing North toward Palm Drive!)
		["modern-house-exterior", Vector3(-12.0, 0.10, 68.0), 180.0],
		["modern-house-exterior", Vector3(14.0, 0.10, 68.0), 180.0],
		["modern-house-exterior", Vector3(-54.0, 0.10, 68.0), 180.0],
		["three-car-garage", Vector3(-78.0, 0.10, 64.0), 180.0],
		["stucco-apartment-building", Vector3(54.0, 0.10, 64.0), 180.0],
		["small-retail-shop-building", Vector3(76.0, 0.10, 64.0), 180.0],
	]
	for b in buildings:
		_spawn_hd(b[0], b[1], b[2], true, true, 0.90)

	# Coastal Beachfront Stilt Houses & Lifeguard Tower on golden sand!
	_spawn_hd("beach-house-on-stilts", Vector3(-72.0, -0.35, -101.0), 0.0, true, true, 0.85)
	_spawn_hd("beach-house-on-stilts", Vector3(74.0, -0.35, -101.0), 0.0, true, true, 0.85)
	_spawn_hd("lifeguard-tower", Vector3(0.0, -0.45, -105.0), 180.0, true, false, 0.72)


func _build_repair_bay_and_props() -> void:
	# Real HD Auto Repair Shop building off East Ave (drive onto front apron at X=49, Z=16 to heal to 100%!)
	_spawn_hd("auto-repair-garage", Vector3(50.0, 0.10, 2.0), 0.0, true, true, 0.90)
	var sign_m := StandardMaterial3D.new()
	sign_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sign_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sign_m.albedo_color = Color(0.18, 0.92, 0.62, 0.34)
	var pad := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 4.0
	pm.bottom_radius = 4.0
	pm.height = 0.06
	pm.material = sign_m
	pad.mesh = pm
	pad.position = _repair_pos
	add_child(pad)

	# Real HD Coconut Palm rows lining the oceanfront promenade (spaced cleanly away from piers!)
	for px in [-86.0, -56.0, -44.0, -14.0, 14.0, 44.0, 56.0, 86.0]:
		_spawn_hd("coconut-palm-tree", Vector3(px, 0.10, -94.0), randf_range(0, 360))
	# Blvd accent palms near Palm Drive villas
	for pv in [Vector3(-24.0, 0.10, 56.0), Vector3(2.0, 0.10, 56.0), Vector3(22.0, 0.10, 56.0), Vector3(-42.0, 0.10, 56.0)]:
		_spawn_hd("coconut-palm-tree", pv, randf_range(0, 360))

	# Street furniture: Bus stops, benches, fire hydrants, stop signs!
	_spawn_hd("bus-stop-shelter", Vector3(-22.0, 0.10, -32.0), 0.0, true, false, 0.8)
	_spawn_hd("bus-stop-shelter", Vector3(22.0, 0.10, 27.5), 180.0, true, false, 0.8)
	for bp in [Vector3(-18.0, 0.16, -91.5), Vector3(18.0, 0.16, -91.5), Vector3(50.0, 0.16, -91.5), Vector3(-50.0, 0.16, -91.5)]:
		_spawn_hd("wooden-park-bench", bp, 180.0)
	for hp in [Vector3(-24.5, 0.10, 27.5), Vector3(24.5, 0.10, -16.0), Vector3(24.5, 0.10, 44.0), Vector3(-24.5, 0.10, -76.0)]:
		_spawn_hd("red-fire-hydrant", hp, 0.0)
	for sp in [Vector3(-40.0, 0.10, 44.5), Vector3(40.0, 0.10, -16.0)]:
		_spawn_hd("red-octagonal-stop-sign", sp, 0.0)

	# Smashable physics cones/barrels for shooting/driving impact fun
	var cone_ps := load("res://assets/models/cars/cone.glb") as PackedScene
	for cp in [
		Vector3(-22, 0.45, 42.5), Vector3(-20.2, 0.45, 42.5),
		Vector3(24, 0.45, -18.5), Vector3(-2, 0.45, -77.5), Vector3(2, 0.45, -77.5),
	]:
		var rb := RigidBody3D.new()
		rb.mass = 3.0
		rb.collision_layer = 8
		rb.collision_mask = 1 | 2 | 4 | 8
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.55, 0.85, 0.55)
		col.shape = bs
		rb.add_child(col)
		if cone_ps:
			var m := cone_ps.instantiate() as Node3D
			m.scale = Vector3.ONE * 1.4
			m.position = Vector3(0, -0.4, 0)
			rb.add_child(m)
		add_child(rb)
		rb.global_position = cp


func _build_streetlamps_and_signals() -> void:
	var lamp_bulb_mat := StandardMaterial3D.new()
	lamp_bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_bulb_mat.albedo_color = Color(1.0, 0.90, 0.68)

	var placed_lights := 0
	for rx in [-39.5, -24.5, 24.5, 39.5]:
		for lz in [-76.0, -32.0, 28.0, 46.0]:
			_spawn_hd("modern-led-street-light", Vector3(rx, 0.10, lz), -90.0 if rx < 0 else 90.0)
			if placed_lights < 8 and (lz == -32.0 or lz == 28.0 or lz == 46.0) and absf(rx) == 24.5:
				var omni := OmniLight3D.new()
				omni.position = Vector3(rx + (1.6 if rx < 0 else -1.6), 6.6, lz)
				omni.light_color = Color(1.0, 0.84, 0.56)
				omni.light_energy = 7.2
				omni.omni_range = 32.0
				omni.shadow_enabled = false
				omni.visible = GameState.is_night
				add_child(omni)
				GameState.street_lights.append(omni)
				placed_lights += 1
			var bm := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.45, 0.10, 0.22)
			sm.material = lamp_bulb_mat
			bm.mesh = sm
			bm.position = Vector3(rx + (1.6 if rx < 0 else -1.6), 7.22, lz)
			bm.visible = GameState.is_night
			add_child(bm)
			GameState.street_bulbs.append(bm)

	# Double-arm lamps along the oceanfront promenade!
	for px in [-68.0, -32.0, 0.0, 32.0, 68.0]:
		_spawn_hd("double-arm-street-lamp", Vector3(px, 0.10, -90.5), 0.0)

	# REAL HD Traffic Signal Heads mounted on steel mast poles at 4 central intersections!
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.18, 0.20, 0.22)
	pole_mat.metallic = 0.72
	pole_mat.roughness = 0.36
	for ix in [-32.0, 32.0]:
		for iz in [-24.0, 36.0]:
			var base := Vector3(ix + 7.6, 0.10, iz + 7.6)
			_static_box(Vector3(0.24, 5.8, 0.24), base + Vector3(0, 2.9, 0), pole_mat)
			_spawn_hd("three-lamp-traffic-light", base + Vector3(0, 4.9, 0.26), 0.0)
			_spawn_hd("three-lamp-traffic-light", base + Vector3(0.26, 4.9, 0), 90.0)
			var bulbs := []
			for i in range(6):
				var b := MeshInstance3D.new()
				var s := SphereMesh.new()
				s.radius = 0.14
				s.height = 0.24
				var mm := StandardMaterial3D.new()
				mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mm.albedo_color = Color(1.0, 0.18, 0.14) if (i % 3 == 0) else (Color(1.0, 0.84, 0.18) if (i % 3 == 1) else Color(0.18, 0.98, 0.44))
				s.material = mm
				b.mesh = s
				var row := i % 3
				var is_ew := i >= 3
				b.position = base + Vector3(0.32 if is_ew else 0.0, 5.75 - row * 0.28, 0.0 if is_ew else 0.32)
				add_child(b)
				bulbs.append(b)
			_signal_bulbs.append(bulbs)


func _spawn_vehicles_and_traffic() -> void:
	# [id, name, slug, pos, yaw, police, paint_color, traffic, axis, dir]
	var list := [
		# HERO SUPERCAR & SPORT BIKES right on Palm Drive showcase apron!
		["concept", "APEX CONCEPT", "car_concept", Vector3(-14.0, 0.20, 46.5), 180.0, false, Color(0.68, 0.06, 0.09), false, "x", 1.0],
		["race", "GT3 RACE", "gt-race-car", Vector3(-2.5, 0.20, 46.5), 180.0, false, Color(0.95, 0.42, 0.12), false, "x", 1.0],
		["sports", "SOLARIS GT", "red-sports-car", Vector3(-44.0, 0.20, 46.5), 180.0, false, Color(0.84, 0.14, 0.12), false, "x", 1.0],
		["sports", "V8 MUSCLE", "modern-muscle-car", Vector3(-68.0, 0.20, 46.5), 180.0, false, Color(0.32, 0.34, 0.36), false, "x", 1.0],

		# REAL HD Sport Bikes!
		["bike", "APEX R1", "red-sport-bike-motorcycle", Vector3(-7.8, 0.20, 44.5), 158.0, false, Color(0.86, 0.14, 0.12), false, "x", 1.0],
		["bike", "COAST R6", "blue-sport-bike-motorcycle", Vector3(23.5, 0.20, -86.5), 90.0, false, Color(0.14, 0.44, 0.88), false, "x", 1.0],

		# Heavy Cargo Truck & Delivery Van
		["truck", "CARGO TRUCK", "white-box-truck", Vector3(-22.5, 0.20, 40.5), -90.0, false, Color(0.92, 0.92, 0.92), false, "x", 1.0],
		["truck", "DELIVERY VAN", "white-delivery-van", Vector3(44.0, 0.20, -28.0), 0.0, false, Color(0.90, 0.90, 0.88), false, "x", 1.0],

		# Active Police Cruisers (black & white Interceptor + black SWAT SUV!)
		["police", "INTERCEPTOR", "black-and-white-police-car", Vector3(24.0, 0.20, 33.0), -90.0, true, Color(0.10, 0.12, 0.16), false, "x", 1.0],
		["police", "SWAT SUV", "police-suv", Vector3(-35.0, 0.20, -36.0), 180.0, true, Color(0.08, 0.10, 0.14), false, "x", 1.0],

		# Autonomous AI Traffic Cars (follow lane, obey red lights, stealable!)
		["sports", "CITY TAXI", "yellow-taxi-cab", Vector3(-68.0, 0.20, -21.0), 90.0, false, Color(0.95, 0.78, 0.14), true, "x", 1.0],
		["suv", "METRO SUV", "black-suv", Vector3(58.0, 0.20, -27.0), -90.0, false, Color(0.14, 0.15, 0.18), true, "x", -1.0],
		["sports", "EXECUTIVE", "black-sedan-car", Vector3(-56.0, 0.20, 33.0), 90.0, false, Color(0.12, 0.13, 0.15), true, "x", 1.0],
		["suv", "AMBULANCE", "white-ambulance", Vector3(35.0, 0.20, -62.0), 0.0, false, Color(0.94, 0.94, 0.96), true, "z", 1.0],
		["sports", "GRAND TOURER", "grand-tourer-coupe", Vector3(-29.0, 0.20, 62.0), 180.0, false, Color(0.45, 0.16, 0.18), true, "z", -1.0],
	]

	for spec in list:
		var v := DrivableVehicle.new()
		v.vehicle_id = spec[0]
		v.display_name = spec[1]
		v.model_slug = spec[2]
		v.model_path = "res://assets/models/hd/%s.glb" % spec[2]
		v.is_police = spec[5]
		v.paint_tint = spec[6]
		v.is_traffic = spec[7]
		v.traffic_axis = spec[8]
		v.traffic_dir = spec[9]
		add_child(v)
		v.global_position = spec[3]
		v.rotation_degrees = Vector3(0, spec[4], 0)
		GameState.vehicles.append(v)
		if v.is_police:
			GameState.police_vehicles.append(v)
		if v.is_traffic:
			GameState.traffic_vehicles.append(v)


func _spawn_npcs_and_police() -> void:
	var civ_models := [
		"res://assets/models/chars/casual.glb",
		"res://assets/models/chars/hoodie.glb",
		"res://assets/models/chars/business.glb",
	]
	var spots := [
		[Vector3(14, 0.12, 43.2), Vector3(-18, 0.12, 43.2)],
		[Vector3(-42, 0.12, 42.8), Vector3(-68, 0.12, 42.8)],
		[Vector3(-22, 0.12, -16.5), Vector3(22, 0.12, -16.5)],
		[Vector3(39.5, 0.12, -10), Vector3(39.5, 0.12, 24)],
		[Vector3(-38, 0.12, -76), Vector3(26, 0.12, -76)],
		[Vector3(-16, 0.12, -91.5), Vector3(18, 0.12, -91.5)],
		[Vector3(44, 0.12, 43), Vector3(78, 0.12, 43)],
		[Vector3(-60, 0.12, 43), Vector3(-38, 0.12, 43)],
	]
	for i in range(spots.size()):
		var n := PedNPC.new()
		n.is_police = false
		n.model_path = civ_models[i % civ_models.size()]
		n.model_scale = 1.0  # Real 1.80m adult human height!
		n.patrol_points = [spots[i][0], spots[i][1]]
		add_child(n)
		n.global_position = spots[i][0]
		GameState.npcs.append(n)

	# Realistic tactical Soldier.glb police officers!
	for sp in [Vector3(24.5, 0.12, 28.5), Vector3(-26, 0.12, -31), Vector3(22, 0.12, -74), Vector3(-42, 0.12, 29)]:
		var cop := PedNPC.new()
		cop.is_police = true
		cop.model_path = "res://assets/models/chars/soldier.glb"
		cop.model_scale = 1.0
		cop.faces_neg_z = true
		cop.patrol_points = [sp, sp + Vector3(10, 0, 0)]
		add_child(cop)
		cop.global_position = sp
		GameState.npcs.append(cop)


func _build_mission_beacon() -> void:
	_mission_beacon = Node3D.new()
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.8
	cyl.bottom_radius = 1.8
	cyl.height = 26.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.98, 0.78, 0.22, 0.22)
	cyl.material = mat
	beam.mesh = cyl
	beam.position = Vector3(0, 13.0, 0)
	_mission_beacon.add_child(beam)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.0
	tm.outer_radius = 2.35
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.98, 0.82, 0.24)
	tm.material = rm
	ring.mesh = tm
	ring.position = Vector3(0, 0.26, 0)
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
	GameState.mission_changed.emit(m.title, "CHECKPOINT 1 / %d  •  +$%d" % [pts.size(), m.reward], true)


func _setup_ocean_ambience() -> void:
	var a := AudioStreamPlayer.new()
	var st := load("res://assets/audio/ocean_ambience.wav") as AudioStreamWAV
	if st:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = int(st.get_length() * st.mix_rate)
		a.stream = st
		a.volume_db = -16.0
		a.autoplay = true
	add_child(a)


func _setup_player_and_hud() -> void:
	foot_player = FootPlayer.new()
	add_child(foot_player)
	foot_player.global_position = Vector3(-11.5, 0.22, 41.2)
	foot_player.set_yaw(0.0)
	foot_player.set_active(false)
	GameState.foot_player = foot_player

	_menu_cam = Camera3D.new()
	_menu_cam.fov = 56.0
	_menu_cam.far = 380.0
	add_child(_menu_cam)
	_menu_cam.look_at_from_position(Vector3(-19.0, 3.6, 54.5), Vector3(-7.0, 3.8, 12.0), Vector3.UP)
	_menu_cam.current = true

	hud = SunbayHUD.new()
	add_child(hud)
	hud.bind_foot_player(foot_player)
	hud.play_pressed.connect(func() -> void:
		_menu_cam.current = false
		foot_player.set_active(true)
		if _mission_beacon:
			_mission_beacon.visible = true
	)


func _process(delta: float) -> void:
	_update_day_night_lighting()

	# Gently bob bay yachts on waves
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
		_menu_t += delta * 0.18
		var x := -16.5 + sin(_menu_t) * 8.0
		var z := 55.0 + cos(_menu_t * 0.7) * 2.0
		_menu_cam.position = Vector3(x, 3.4 + sin(_menu_t * 0.5) * 0.5, z)
		_menu_cam.look_at(Vector3(-8.0, 4.2, 12.0), Vector3.UP)

	if not GameState.game_started:
		return

	if GameState.mission_active:
		_mission_beacon.rotate_y(delta * 1.4)
		var ppos := GameState.get_active_pos()
		if Vector2(ppos.x - GameState.mission_pos.x, ppos.z - GameState.mission_pos.z).length() < 5.8:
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
				GameState.mission_changed.emit(m.title, "CHECKPOINT %d / %d  •  +$%d" % [GameState.mission_cp_idx + 1, pts.size(), m.reward], true)

	_repair_cooldown = maxf(0.0, _repair_cooldown - delta)
	if GameState.active_vehicle and is_instance_valid(GameState.active_vehicle) and _repair_cooldown <= 0.0:
		var v := GameState.active_vehicle as DrivableVehicle
		if v and v.hull_hp < 98.0 and v.global_position.distance_to(_repair_pos) < 5.5:
			v.repair_full()
			_repair_cooldown = 4.0
