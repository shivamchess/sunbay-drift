extends Node3D

var foot_player: FootPlayer
var hud: SunbayHUD
var _menu_cam: Camera3D
var _menu_t: float = 0.0
var _sky_mat: ShaderMaterial
var _env: Environment
var _sun: DirectionalLight3D

# Live Traffic Signal bulbs [ns_red, ns_yel, ns_grn, ew_red, ew_yel, ew_grn]
var _signal_bulbs: Array[Array] = []

# Mission checkpoint beacon & repair bay
var _mission_beacon: Node3D
var _repair_pos := Vector3(54.0, 0.2, -35.0)
var _repair_cooldown: float = 0.0

const ROAD_XS := [-96.0, -32.0, 32.0, 96.0]
const ROAD_ZS := [-84.0, -24.0, 36.0, 96.0]
const ROAD_W := 12.0

const MISSIONS := [
	{
		"title": "COASTAL SPRINT",
		"reward": 400,
		"area": "PIER DISTRICT",
		"points": [Vector3(0.0, 0.2, 36.0), Vector3(32.0, 0.2, -24.0), Vector3(32.0, 0.2, -108.0)],
	},
	{
		"title": "GARAGE DELIVERY",
		"reward": 550,
		"area": "EAST PLAZA",
		"points": [Vector3(-14.0, 0.2, 36.0), Vector3(32.0, 0.2, 36.0), Vector3(76.0, 0.2, -24.0)],
	},
	{
		"title": "BAYSIDE RUN",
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
	_build_residential_houses_and_garages()
	_build_downtown_skyscrapers()
	_build_repair_bay_interior()
	_build_streetlamps_and_signals()
	_spawn_vehicles_and_traffic()
	_spawn_npcs_and_police()
	_build_mission_beacon()
	_setup_ocean_ambience()
	_setup_player_and_hud()
	_start_mission(GameState.missions_completed % MISSIONS.size())


func _tex_mat(albedo_path: String, normal_path: String = "", uv := Vector3(1, 1, 1), rough: float = 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(albedo_path)
	if normal_path != "":
		m.normal_enabled = true
		m.normal_texture = load(normal_path)
		m.normal_scale = 0.7
	m.uv1_scale = uv
	m.roughness = rough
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


func _spawn_glb(path: String, pos: Vector3, rot_y: float = 0.0, sc: float = 1.0, add_col_size := Vector3.ZERO) -> Node3D:
	var ps := load(path) as PackedScene
	if not ps:
		return Node3D.new()
	var inst := ps.instantiate() as Node3D
	inst.position = pos
	inst.rotation_degrees = Vector3(0, rot_y, 0)
	inst.scale = Vector3.ONE * sc
	add_child(inst)
	if add_col_size != Vector3.ZERO:
		_static_box(add_col_size, pos + Vector3(0, add_col_size.y * 0.5, 0))
	return inst


func _setup_sun_and_sky() -> void:
	# Real procedural volumetric-style cloud & atmospheric scattering sky!
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://assets/shaders/volumetric_sky.gdshader")
	sky.sky_material = _sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.30
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 0.78
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.08
	_env.adjustment_saturation = 1.12
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.68, 0.58, 0.54)
	_env.fog_density = 0.0022
	_env.fog_sky_affect = 0.25

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 120.0
	add_child(_sun)
	GameState.sun_light = _sun
	_update_day_night_lighting()


func _update_day_night_lighting() -> void:
	var h := GameState.time_of_day
	# Sun elevation arc (0h=midnight, 6h=sunrise, 12h=noon, 18h=sunset)
	var angle_rad := (h - 6.0) / 12.0 * PI
	var elev := sin(angle_rad)
	var azim := cos(angle_rad)
	var sdir := Vector3(-azim * 0.85, elev, -0.52).normalized()

	if _sky_mat:
		_sky_mat.set_shader_parameter("time_of_day", h)
		_sky_mat.set_shader_parameter("sun_dir", sdir)

	var day_t := clampf(elev * 2.2, 0.0, 1.0)
	var sunset_t := clampf(1.0 - absf(elev - 0.16) / 0.28, 0.0, 1.0)

	# Dynamic sun light angle, color & energy
	if elev > -0.05:
		_sun.light_energy = lerpf(0.55, 1.12, day_t)
		_sun.light_color = Color(1.0, 0.94, 0.82).lerp(Color(1.0, 0.52, 0.26), sunset_t * 0.88)
		_sun.rotation_degrees = Vector3(-clampf(rad_to_deg(asin(clampf(elev, 0.08, 0.95))), 8.0, 72.0), rad_to_deg(atan2(-azim, -0.52)), 0.0)
	else:
		# Cool moon fill at night (keeps buildings readable without crushing blacks)
		_sun.light_energy = 0.38
		_sun.light_color = Color(0.54, 0.66, 0.92)
		_sun.rotation_degrees = Vector3(-42.0, 28.0, 0.0)

	_env.ambient_light_energy = lerpf(0.26, 0.32, day_t)
	_env.fog_light_color = Color(0.06, 0.10, 0.20).lerp(Color(0.56, 0.72, 0.86), day_t).lerp(Color(0.92, 0.54, 0.34), sunset_t * 0.75)

	# Auto-toggle street lights & glowing LED bulbs at dusk/night!
	var lamps_on := GameState.is_night or sunset_t > 0.55
	for l in GameState.street_lights:
		if is_instance_valid(l):
			l.visible = lamps_on
	for b in GameState.street_bulbs:
		if is_instance_valid(b):
			b.visible = lamps_on


func _build_ground_roads_and_beach() -> void:
	var grass := _tex_mat("res://assets/textures/coastal_grass.png", "", Vector3(36, 32, 1), 0.92)
	_static_box(Vector3(340, 1.0, 240), Vector3(0, -0.5, 26), grass)

	var sand := _tex_mat("res://assets/textures/beach_sand.png", "", Vector3(28, 6, 1), 0.96)
	sand.albedo_color = Color(0.76, 0.69, 0.56)
	# Negative X tilt slopes gently down toward -Z ocean bay (meets promenade at y=+0.10 and water at z=-115)
	_static_box(Vector3(360, 0.9, 28), Vector3(0, -0.69, -108), sand, Vector3(-1.4, 0, 0))

	var asphalt := _tex_mat("res://assets/textures/asphalt.png", "res://assets/textures/asphalt_normal.png", Vector3(1, 22, 1), 0.80)
	var asphalt_ew := _tex_mat("res://assets/textures/asphalt.png", "res://assets/textures/asphalt_normal.png", Vector3(22, 1, 1), 0.80)
	var stripe_y := StandardMaterial3D.new()
	stripe_y.albedo_color = Color(0.86, 0.70, 0.18)
	stripe_y.roughness = 0.78

	for rz in ROAD_ZS:
		_add_flat(Vector3(310, 0.04, ROAD_W), Vector3(0, 0.015, rz), asphalt_ew)
		var x := -140.0
		while x < 140.0:
			var near_ix := false
			for rx in ROAD_XS:
				if abs(x - rx) < 8.5:
					near_ix = true
			if not near_ix:
				_add_flat(Vector3(4.2, 0.02, 0.24), Vector3(x, 0.038, rz), stripe_y)
			x += 9.5

	for rx in ROAD_XS:
		_add_flat(Vector3(ROAD_W, 0.04, 224), Vector3(rx, 0.018, 22), asphalt)
		var z := -90.0
		while z < 126.0:
			var near_iz := false
			for rz in ROAD_ZS:
				if abs(z - rz) < 8.5:
					near_iz = true
			if not near_iz:
				_add_flat(Vector3(0.24, 0.02, 4.2), Vector3(rx, 0.040, z), stripe_y)
			z += 9.5

	var sw_mat := _tex_mat("res://assets/textures/sidewalk.png", "", Vector3(8, 8, 1), 0.90)
	sw_mat.albedo_color = Color(0.68, 0.67, 0.65)
	for bx in [-64.0, 0.0, 64.0]:
		for bz in [-54.0, 6.0, 66.0]:
			_static_box(Vector3(50, 0.14, 46), Vector3(bx, 0.02, bz), sw_mat)

	_static_box(Vector3(300, 0.24, 5.5), Vector3(0, 0.08, -92.5), sw_mat)

	var pier_mat := StandardMaterial3D.new()
	pier_mat.albedo_color = Color(0.38, 0.26, 0.16)
	pier_mat.roughness = 0.88
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.46, 0.34, 0.22)
	rail_mat.roughness = 0.86
	for px in [-32.0, 32.0]:
		_static_box(Vector3(8.4, 0.26, 44.0), Vector3(px, 0.28, -116.0), pier_mat)
		for sx in [-3.9, 3.9]:
			_static_box(Vector3(0.18, 0.12, 42.0), Vector3(px + sx, 1.18, -116.0), rail_mat)
		for pz in [-98.0, -106.0, -114.0, -122.0, -130.0, -137.0]:
			for sx in [-3.9, 3.9]:
				_static_box(Vector3(0.24, 1.0, 0.24), Vector3(px + sx, 0.82, pz), rail_mat)
				_static_box(Vector3(0.55, 3.2, 0.55), Vector3(px + sx, -1.2, pz), pier_mat)


func _add_flat(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	add_child(mi)


func _build_realistic_bay_water() -> void:
	var wm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(540, 220)
	pm.subdivide_width = 48
	pm.subdivide_depth = 24
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/shaders/realistic_water.gdshader")
	pm.material = sm
	wm.mesh = pm
	wm.position = Vector3(0, -0.42, -222)
	add_child(wm)


func _build_residential_houses_and_garages() -> void:
	# Spaced cleanly behind garages (Z=60..79) so ZERO wall overlap with garages at Z=47.0!
	var house_slots := [
		[-50.0, 61.5, 180.0, "a"],
		[-76.0, 61.5, 180.0, "b"],
		[-50.0, 79.0, 0.0, "c"],
		[-76.0, 79.0, 0.0, "d"],
		[-12.0, 61.5, 180.0, "e"],
		[14.0, 61.5, 180.0, "f"],
		[-12.0, 79.0, 0.0, "g"],
		[14.0, 79.0, 0.0, "h"],
	]
	for h in house_slots:
		var path: String = "res://assets/models/suburban/building-type-%s.glb" % h[3]
		_spawn_glb(path, Vector3(h[0], 0.09, h[1]), h[2], 9.0, Vector3(10.8, 7.5, 9.2))
		_spawn_glb("res://assets/models/suburban/tree-large.glb", Vector3(h[0] + 8.0, 0.09, h[1] + 1.5), randf_range(0, 360), 8.2)

	# Open modern car garages right off Palm Drive (Z = 47.0 facing north toward road!)
	for g in [
		[-14.0, 47.0, 180.0],
		[6.0, 47.0, 180.0],
		[-44.0, 47.0, 180.0],
		[-68.0, 47.0, 180.0],
	]:
		_spawn_glb("res://assets/models/custom/open_garage.glb", Vector3(g[0], 0.02, g[1]), g[2], 1.0)
		_static_box(Vector3(6.2, 3.2, 0.35), Vector3(g[0], 1.6, g[1] + 3.42))
		_static_box(Vector3(0.35, 3.2, 7.2), Vector3(g[0] - 2.94, 1.6, g[1]))
		_static_box(Vector3(0.35, 3.2, 7.2), Vector3(g[0] + 2.94, 1.6, g[1]))


func _build_repair_bay_interior() -> void:
	# Walkable / drive-through AUTO REPAIR SHOP bay off Central Ave (X=54, Z=-35) with neon cyan strip!
	_spawn_glb("res://assets/models/custom/open_garage.glb", _repair_pos, 0.0, 1.35)
	var sign_m := StandardMaterial3D.new()
	sign_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sign_m.albedo_color = Color(0.24, 0.85, 0.95)
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(4.6, 0.25, 0.18)
	bm.material = sign_m
	bar.mesh = bm
	bar.position = _repair_pos + Vector3(0, 4.1, 4.8)
	add_child(bar)


func _build_downtown_skyscrapers() -> void:
	var towers := [
		[-14.0, -54.0, "building-skyscraper-a", 13.5, Vector3(17, 36, 17)],
		[14.0, -54.0, "building-skyscraper-b", 13.0, Vector3(16, 32, 16)],
		[-14.0, -6.0, "building-skyscraper-c", 13.2, Vector3(16, 34, 16)],
		[14.0, 16.0, "building-skyscraper-d", 12.8, Vector3(16, 30, 16)],
		[52.0, -54.0, "building-skyscraper-e", 13.5, Vector3(17, 38, 17)],
		[76.0, -54.0, "building-a", 12.0, Vector3(12, 15, 12)],
		[52.0, -4.0, "building-b", 12.0, Vector3(12, 15, 12)],
		[76.0, -4.0, "building-c", 12.0, Vector3(12, 16, 12)],
		[52.0, 16.0, "building-d", 12.0, Vector3(12, 14, 12)],
		[76.0, 16.0, "building-e", 12.0, Vector3(12, 16, 12)],
		[-56.0, -54.0, "building-f", 12.0, Vector3(12, 15, 12)],
		[-76.0, -54.0, "building-g", 12.0, Vector3(12, 16, 12)],
		[56.0, 62.0, "building-a", 11.5, Vector3(12, 15, 12)],
		[76.0, 62.0, "building-d", 11.5, Vector3(12, 14, 12)],
	]
	for t in towers:
		_spawn_glb("res://assets/models/commercial/%s.glb" % t[2], Vector3(t[0], 0.09, t[1]), randi() % 4 * 90.0, t[3], t[4])


func _build_streetlamps_and_signals() -> void:
	var lamp_bulb_mat := StandardMaterial3D.new()
	lamp_bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_bulb_mat.albedo_color = Color(1.0, 0.88, 0.62)

	var placed_lights := 0
	for rx in [-39.0, -25.0, 25.0, 39.0]:
		for lz in [-76.0, -32.0, 28.0, 46.0]:
			_spawn_glb("res://assets/models/custom/coastal_lamp.glb", Vector3(rx, 0.08, lz), 90.0 if rx < 0 else -90.0, 1.0)
			# Limit active dynamic OmniLights to 6 key boulevard lamps for smooth mobile FPS!
			if placed_lights < 6 and (lz == -32.0 or lz == 28.0) and abs(rx) == 25.0:
				var omni := OmniLight3D.new()
				omni.position = Vector3(rx + (1.2 if rx < 0 else -1.2), 5.8, lz)
				omni.light_color = Color(1.0, 0.80, 0.50)
				omni.light_energy = 5.4
				omni.omni_range = 28.0
				omni.shadow_enabled = false
				omni.visible = GameState.is_night
				add_child(omni)
				GameState.street_lights.append(omni)
				placed_lights += 1
			var bm := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.24
			sm.height = 0.28
			sm.material = lamp_bulb_mat
			bm.mesh = sm
			bm.position = Vector3(rx + (1.28 if rx < 0 else -1.28), 6.26, lz)
			bm.visible = GameState.is_night
			add_child(bm)
			GameState.street_bulbs.append(bm)

	# REAL TRAFFIC SIGNAL POLES at the 4 central intersections!
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.14, 0.16, 0.18)
	for ix in [-32.0, 32.0]:
		for iz in [-24.0, 36.0]:
			var base := Vector3(ix + 7.2, 0.08, iz + 7.2)
			_static_box(Vector3(0.26, 5.4, 0.26), base + Vector3(0, 2.7, 0), pole_mat)
			_static_box(Vector3(0.68, 1.65, 0.48), base + Vector3(0, 4.75, 0), pole_mat)
			var bulbs := []
			for i in range(6):
				var b := MeshInstance3D.new()
				var s := SphereMesh.new()
				s.radius = 0.21
				s.height = 0.40
				var mm := StandardMaterial3D.new()
				mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mm.albedo_color = Color(1.0, 0.20, 0.16) if (i % 3 == 0) else (Color(1.0, 0.84, 0.20) if (i % 3 == 1) else Color(0.20, 0.96, 0.42))
				s.material = mm
				b.mesh = s
				var row := i % 3
				var is_ew := i >= 3
				b.position = base + Vector3(0.35 if is_ew else 0.0, 5.22 - row * 0.47, 0.0 if is_ew else 0.26)
				add_child(b)
				bulbs.append(b)
			_signal_bulbs.append(bulbs)

	# Coastal palm tree rows spaced cleanly BETWEEN piers at X=-32 and X=+32 (zero trees growing through piers!)
	for px in [-82.0, -56.0, 0.0, 56.0, 82.0]:
		_spawn_glb("res://assets/models/nature/palm_trees.glb", Vector3(px, 0.04, -95.0), 0.0, 0.68)

	# Smashable physics props
	var cone_ps := load("res://assets/models/cars/cone.glb") as PackedScene
	var box_ps := load("res://assets/models/cars/box.glb") as PackedScene
	for cp in [
		Vector3(-24, 0.5, 39.5), Vector3(-22, 0.5, 39.5),
		Vector3(24, 0.5, -20.5), Vector3(0, 0.5, -20.5),
		Vector3(-2, 0.5, -80.5), Vector3(2, 0.5, -80.5),
	]:
		var rb := RigidBody3D.new()
		rb.mass = 2.5
		rb.collision_layer = 8
		rb.collision_mask = 1 | 2 | 4 | 8
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.65, 0.85, 0.65)
		col.shape = bs
		rb.add_child(col)
		var ps := cone_ps if int(abs(cp.x)) % 2 == 0 else box_ps
		if ps:
			var m := ps.instantiate() as Node3D
			m.scale = Vector3.ONE * 1.4
			m.position = Vector3(0, -0.4, 0)
			rb.add_child(m)
		add_child(rb)
		rb.global_position = cp


func _spawn_vehicles_and_traffic() -> void:
	# [id, name, path, scale, pos, yaw, police, paint_color, traffic, axis, dir]
	var list := [
		# Parked inside OPEN HOUSE GARAGES (facing north toward Palm Drive!)
		["race", "APEX RACE", "res://assets/models/cars/race.glb", 1.50, Vector3(-14.0, 0.55, 47.0), 180.0, false, Color(0.86, 0.16, 0.14), false, "x", 1.0],
		["sports", "TURBO COUPE", "res://assets/models/cars/sedan-sports.glb", 1.42, Vector3(6.0, 0.55, 47.0), 180.0, false, Color(0.84, 0.24, 0.14), false, "x", 1.0],
		["suv", "LUXURY SUV", "res://assets/models/cars/suv-luxury.glb", 1.38, Vector3(-44.0, 0.55, 47.0), 180.0, false, Color(0.24, 0.28, 0.34), false, "x", 1.0],
		["sports", "GT SEDAN", "res://assets/models/cars/sedan.glb", 1.42, Vector3(-68.0, 0.55, 47.0), 180.0, false, Color(0.82, 0.84, 0.86), false, "x", 1.0],

		# Sport Bikes!
		["bike", "SPORT BIKE", "res://assets/models/custom/sport_bike.glb", 1.0, Vector3(-9.0, 0.55, 41.5), 160.0, false, Color(0.86, 0.14, 0.12), false, "x", 1.0],
		["bike", "COAST BIKE", "res://assets/models/custom/sport_bike.glb", 1.0, Vector3(23.5, 0.55, -86.0), 90.0, false, Color(0.86, 0.14, 0.12), false, "x", 1.0],

		# Heavy Trucks parked on side lots
		["truck", "HEAVY TRUCK", "res://assets/models/cars/truck.glb", 1.65, Vector3(-21.0, 0.65, 39.0), -90.0, false, Color(0.18, 0.52, 0.34), false, "x", 1.0],
		["truck", "CARGO VAN", "res://assets/models/cars/delivery.glb", 1.58, Vector3(44.0, 0.65, -27.0), 0.0, false, Color(0.86, 0.84, 0.78), false, "x", 1.0],

		# Active Police Cruisers!
		["police", "POLICE CRUISER", "res://assets/models/cars/police.glb", 1.35, Vector3(26.0, 0.55, 33.0), -90.0, true, Color(0.12, 0.18, 0.32), false, "x", 1.0],
		["police", "POLICE CRUISER", "res://assets/models/cars/police.glb", 1.35, Vector3(-35.0, 0.55, -38.0), 180.0, true, Color(0.12, 0.18, 0.32), false, "x", 1.0],

		# AUTONOMOUS AI TRAFFIC CARS (stop at red lights, avoid collisions, stealable!)
		["sports", "CITY TAXI", "res://assets/models/cars/taxi.glb", 1.40, Vector3(-68.0, 0.55, -21.0), 90.0, false, Color(0.94, 0.74, 0.14), true, "x", 1.0],
		["suv", "METRO SUV", "res://assets/models/cars/suv-luxury.glb", 1.38, Vector3(58.0, 0.55, -27.0), -90.0, false, Color(0.32, 0.36, 0.42), true, "x", -1.0],
		["sports", "COMMUTER", "res://assets/models/cars/sedan.glb", 1.40, Vector3(-56.0, 0.55, 33.0), 90.0, false, Color(0.76, 0.78, 0.82), true, "x", 1.0],
		["sports", "AMBULANCE", "res://assets/models/cars/ambulance.glb", 1.36, Vector3(35.0, 0.55, -62.0), 0.0, false, Color(0.92, 0.92, 0.94), true, "z", 1.0],
		["sports", "COUPE", "res://assets/models/cars/sedan-sports.glb", 1.42, Vector3(-29.0, 0.55, 62.0), 180.0, false, Color(0.18, 0.46, 0.78), true, "z", -1.0],
	]

	for spec in list:
		var v := DrivableVehicle.new()
		v.vehicle_id = spec[0]
		v.display_name = spec[1]
		v.model_path = spec[2]
		v.model_scale = spec[3]
		v.is_police = spec[6]
		v.paint_tint = spec[7]
		v.is_traffic = spec[8]
		v.traffic_axis = spec[9]
		v.traffic_dir = spec[10]
		add_child(v)
		v.global_position = spec[4]
		v.rotation_degrees = Vector3(0, spec[5], 0)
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
		[Vector3(-18, 0.1, 42), Vector3(18, 0.1, 42)],
		[Vector3(-8, 0.1, 40), Vector3(-48, 0.1, 40)],
		[Vector3(-22, 0.1, -18), Vector3(22, 0.1, -18)],
		[Vector3(38, 0.1, -12), Vector3(38, 0.1, 24)],
		[Vector3(-38, 0.1, -78), Vector3(28, 0.1, -78)],
		[Vector3(-12, 0.1, -89), Vector3(18, 0.1, -89)],
		[Vector3(44, 0.1, 42), Vector3(80, 0.1, 42)],
		[Vector3(-60, 0.1, 42), Vector3(-36, 0.1, 42)],
	]
	for i in range(spots.size()):
		var n := PedNPC.new()
		n.is_police = false
		n.model_path = civ_models[i % civ_models.size()]
		n.patrol_points = [spots[i][0], spots[i][1]]
		add_child(n)
		n.global_position = spots[i][0]
		GameState.npcs.append(n)

	for sp in [Vector3(28, 0.1, 32), Vector3(-28, 0.1, -26), Vector3(24, 0.1, -74), Vector3(-42, 0.1, 32)]:
		var cop := PedNPC.new()
		cop.is_police = true
		cop.model_path = "res://assets/models/chars/swat.glb"
		cop.patrol_points = [sp, sp + Vector3(12, 0, 0)]
		add_child(cop)
		cop.global_position = sp
		GameState.npcs.append(cop)


func _build_mission_beacon() -> void:
	_mission_beacon = Node3D.new()
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.0
	cyl.bottom_radius = 2.0
	cyl.height = 24.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.24, 0.85, 0.96, 0.24)
	cyl.material = mat
	beam.mesh = cyl
	beam.position = Vector3(0, 12.0, 0)
	_mission_beacon.add_child(beam)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.2
	tm.outer_radius = 2.5
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.24, 0.88, 0.98)
	tm.material = rm
	ring.mesh = tm
	ring.position = Vector3(0, 0.3, 0)
	_mission_beacon.add_child(ring)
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
	_mission_beacon.visible = true
	GameState.mission_changed.emit(m.title, "CHECKPOINT 1 / %d  •  +$%d" % [pts.size(), m.reward], true)


func _setup_ocean_ambience() -> void:
	var a := AudioStreamPlayer.new()
	var st := load("res://assets/audio/ocean_ambience.wav") as AudioStreamWAV
	if st:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = int(st.get_length() * st.mix_rate)
		a.stream = st
		a.volume_db = -14.0
		a.autoplay = true
	add_child(a)


func _setup_player_and_hud() -> void:
	foot_player = FootPlayer.new()
	add_child(foot_player)
	foot_player.global_position = Vector3(-12.5, 0.25, 41.5)
	foot_player.rotation_degrees = Vector3(0, 180, 0)
	foot_player.set_active(false)
	GameState.foot_player = foot_player

	_menu_cam = Camera3D.new()
	_menu_cam.fov = 58.0
	_menu_cam.far = 320.0
	add_child(_menu_cam)
	_menu_cam.look_at_from_position(Vector3(-8.0, 14.0, -142.0), Vector3(0.0, 8.0, -48.0), Vector3.UP)
	_menu_cam.current = true

	hud = SunbayHUD.new()
	add_child(hud)
	hud.bind_foot_player(foot_player)
	hud.play_pressed.connect(func() -> void:
		_menu_cam.current = false
		foot_player.set_active(true)
	)


func _process(delta: float) -> void:
	_update_day_night_lighting()

	# Update glowing traffic signal lamps every frame
	var sig := GameState.signal_phase
	for bulbs in _signal_bulbs:
		bulbs[0].visible = (sig != 0 and sig != 1)  # NS Red
		bulbs[1].visible = (sig == 1)               # NS Yellow
		bulbs[2].visible = (sig == 0)               # NS Green
		bulbs[3].visible = (sig != 2 and sig != 3)  # EW Red
		bulbs[4].visible = (sig == 3)               # EW Yellow
		bulbs[5].visible = (sig == 2)               # EW Green

	if _menu_cam and _menu_cam.current:
		_menu_t += delta * 0.16
		var x := sin(_menu_t) * 24.0 - 6.0
		var z := -142.0 + cos(_menu_t * 0.8) * 10.0
		_menu_cam.position = Vector3(x, 14.5, z)
		_menu_cam.look_at(Vector3(0.0, 8.0, -48.0), Vector3.UP)

	if not GameState.game_started:
		return

	# Check active mission checkpoint reach!
	if GameState.mission_active:
		_mission_beacon.rotate_y(delta * 1.4)
		var ppos := GameState.get_active_pos()
		if Vector2(ppos.x - GameState.mission_pos.x, ppos.z - GameState.mission_pos.z).length() < 5.5:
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

	# Drive-through Repair Bay healing!
	_repair_cooldown = maxf(0.0, _repair_cooldown - delta)
	if GameState.active_vehicle and _repair_cooldown <= 0.0:
		var v := GameState.active_vehicle as DrivableVehicle
		if v and v.hull_hp < 98.0 and v.global_position.distance_to(_repair_pos) < 5.2:
			v.repair_full()
			_repair_cooldown = 4.0
