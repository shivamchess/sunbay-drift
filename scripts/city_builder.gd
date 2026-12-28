extends Node3D

var foot_player: FootPlayer
var hud: SunbayHUD
var _menu_cam: Camera3D
var _menu_t: float = 0.0

const ROAD_XS := [-96.0, -32.0, 32.0, 96.0]
const ROAD_ZS := [-84.0, -24.0, 36.0, 96.0]
const ROAD_W := 12.0


func _ready() -> void:
	GameState.reset_refs()
	GameState.world_root = self
	_setup_sun_and_sky()
	_build_ground_roads_and_beach()
	_build_realistic_bay_water()
	_build_residential_houses_and_garages()
	_build_downtown_skyscrapers()
	_build_streetlamps_and_props()
	_spawn_vehicles()
	_spawn_npcs_and_police()
	_setup_ocean_ambience()
	_setup_player_and_hud()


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
	# Bright golden-coastal California daylight sky + REAL crisp sun shadows!
	var sky := Sky.new()
	var smat := ProceduralSkyMaterial.new()
	smat.sky_top_color = Color(0.14, 0.36, 0.68)
	smat.sky_horizon_color = Color(0.54, 0.70, 0.86)
	smat.ground_bottom_color = Color(0.20, 0.24, 0.30)
	smat.ground_horizon_color = Color(0.48, 0.62, 0.76)
	smat.sun_angle_max = 14.0
	sky.sky_material = smat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.28
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.76
	env.fog_enabled = true
	env.fog_light_color = Color(0.54, 0.70, 0.84)
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.22

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.05
	sun.rotation_degrees = Vector3(-40, -34, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)
	GameState.sun_light = sun


func _build_ground_roads_and_beach() -> void:
	# Lush coastal ground base covering the entire city district (Z: -94 .. +145)
	var grass := _tex_mat("res://assets/textures/coastal_grass.png", "", Vector3(36, 32, 1), 0.92)
	_static_box(Vector3(340, 1.0, 240), Vector3(0, -0.5, 26), grass)

	# Warm sandy beach sloping smoothly down to bay waterline
	var sand := _tex_mat("res://assets/textures/beach_sand.png", "", Vector3(28, 6, 1), 0.96)
	sand.albedo_color = Color(0.76, 0.69, 0.56)
	_static_box(Vector3(360, 0.8, 22), Vector3(0, -0.46, -101), sand, Vector3(2.8, 0, 0))

	# Crisp asphalt roads + yellow center lines + white crosswalks
	var asphalt := _tex_mat("res://assets/textures/asphalt.png", "res://assets/textures/asphalt_normal.png", Vector3(1, 22, 1), 0.84)
	var asphalt_ew := _tex_mat("res://assets/textures/asphalt.png", "res://assets/textures/asphalt_normal.png", Vector3(22, 1, 1), 0.84)
	var stripe_y := StandardMaterial3D.new()
	stripe_y.albedo_color = Color(0.86, 0.70, 0.18)
	stripe_y.roughness = 0.78
	var stripe_w := StandardMaterial3D.new()
	stripe_w.albedo_color = Color(0.84, 0.84, 0.82)
	stripe_w.roughness = 0.80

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
		_add_flat(Vector3(ROAD_W, 0.04, 240), Vector3(rx, 0.018, 18), asphalt)
		var z := -90.0
		while z < 126.0:
			var near_iz := false
			for rz in ROAD_ZS:
				if abs(z - rz) < 8.5:
					near_iz = true
			if not near_iz:
				_add_flat(Vector3(0.24, 0.02, 4.2), Vector3(rx, 0.040, z), stripe_y)
			z += 9.5

	# Sidewalk pads lining every block (muted concrete so it never blows out in sunlight)
	var sw_mat := _tex_mat("res://assets/textures/sidewalk.png", "", Vector3(8, 8, 1), 0.90)
	sw_mat.albedo_color = Color(0.68, 0.67, 0.65)
	for bx in [-64.0, 0.0, 64.0]:
		for bz in [-54.0, 6.0, 66.0]:
			_static_box(Vector3(50, 0.14, 46), Vector3(bx, 0.02, bz), sw_mat)

	# Coastal seawall boardwalk strip overlooking the oceanfront bay (Z = -92)
	_static_box(Vector3(300, 0.24, 5.5), Vector3(0, 0.08, -92.5), sw_mat)

	# 2 Wooden boardwalk piers flush with coastal promenade stretching over bay water!
	var pier_mat := StandardMaterial3D.new()
	pier_mat.albedo_color = Color(0.38, 0.26, 0.16)
	pier_mat.roughness = 0.88
	for px in [-32.0, 32.0]:
		_static_box(Vector3(8.4, 0.24, 42.0), Vector3(px, 0.14, -116.0), pier_mat)
		for pz in [-102.0, -114.0, -126.0, -135.0]:
			for sx in [-3.6, 3.6]:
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
	pm.size = Vector2(520, 220)
	pm.subdivide_width = 48
	pm.subdivide_depth = 24
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/shaders/realistic_water.gdshader")
	pm.material = sm
	wm.mesh = pm
	wm.position = Vector3(0, -0.35, -206)
	add_child(wm)


func _build_residential_houses_and_garages() -> void:
	# Residential blocks: houses WITH OPEN GARAGES holding stealable sports cars, SUVs, trucks & bikes!
	var house_slots := [
		[-50.0, 58.0, 180.0, "a"],
		[-76.0, 58.0, 180.0, "b"],
		[-50.0, 76.0, 0.0, "c"],
		[-76.0, 76.0, 0.0, "d"],
		[-12.0, 58.0, 180.0, "e"],
		[14.0, 58.0, 180.0, "f"],
		[-12.0, 76.0, 0.0, "g"],
		[14.0, 76.0, 0.0, "h"],
	]
	for h in house_slots:
		var path: String = "res://assets/models/suburban/building-type-%s.glb" % h[3]
		_spawn_glb(path, Vector3(h[0], 0.09, h[1]), h[2], 9.2, Vector3(11.0, 7.5, 9.5))
		_spawn_glb("res://assets/models/suburban/tree-large.glb", Vector3(h[0] + 8.0, 0.09, h[1] + 2.5), randf_range(0, 360), 8.2)

	# Modern open garages directly facing Palm Drive (Z = +36!) with supercars & bikes clearly visible inside!
	for g in [
		[-14.0, 50.0, 180.0],
		[6.0, 50.0, 180.0],
		[-44.0, 50.0, 180.0],
		[-68.0, 50.0, 180.0],
	]:
		_spawn_glb("res://assets/models/custom/open_garage.glb", Vector3(g[0], 0.02, g[1]), g[2], 1.0)
		# Garage back & side wall collisions
		_static_box(Vector3(6.2, 3.2, 0.4), Vector3(g[0], 1.6, g[1] + 3.4))
		_static_box(Vector3(0.4, 3.2, 7.2), Vector3(g[0] - 2.9, 1.6, g[1]))
		_static_box(Vector3(0.4, 3.2, 7.2), Vector3(g[0] + 2.9, 1.6, g[1]))


func _build_downtown_skyscrapers() -> void:
	# Towering commercial downtown blocks framing coastal skyline!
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
		_spawn_glb("res://assets/models/commercial/%s.glb" % t[2], Vector3(t[0], 0.09, t[1]), randf_range(0, 3) * 90.0, t[3], t[4])


func _build_streetlamps_and_props() -> void:
	# Coastal streetlamps lining boulevards
	for rx in [-39.0, -25.0, 25.0, 39.0]:
		for lz in [-76.0, -32.0, 28.0, 46.0]:
			_spawn_glb("res://assets/models/custom/coastal_lamp.glb", Vector3(rx, 0.08, lz), 90.0 if rx < 0 else -90.0, 1.0)

	# Coastal palm tree rows aligned strictly parallel along beach promenade (zero road clipping!)
	for px in [-78.0, -50.0, -14.0, 14.0, 50.0, 78.0]:
		_spawn_glb("res://assets/models/nature/palm_trees.glb", Vector3(px, 0.04, -95.0), 0.0, 0.68)

	# Smashable physics crates & traffic cones for fun high-speed truck/car crashes!
	var cone_ps := load("res://assets/models/cars/cone.glb") as PackedScene
	var box_ps := load("res://assets/models/cars/box.glb") as PackedScene
	for cp in [
		Vector3(-26, 0.5, 36), Vector3(-24, 0.5, 37.5), Vector3(-22, 0.5, 36),
		Vector3(24, 0.5, -24), Vector3(26, 0.5, -22.5), Vector3(0, 0.5, -24),
		Vector3(2, 0.5, -24), Vector3(-2, 0.5, -84), Vector3(0, 0.5, -84),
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


func _spawn_vehicles() -> void:
	var list := [
		# Parked RIGHT INSIDE OPEN HOUSE GARAGES (steal & ride!)
		["race", "APEX RACE", "res://assets/models/cars/race.glb", 1.50, Vector3(-14.0, 0.55, 50.0), 180.0, false],
		["sports", "TURBO COUPE", "res://assets/models/cars/sedan-sports.glb", 1.42, Vector3(6.0, 0.55, 50.0), 180.0, false],
		["suv", "LUXURY SUV", "res://assets/models/cars/suv-luxury.glb", 1.38, Vector3(-44.0, 0.55, 50.0), 180.0, false],
		["sports", "GT SEDAN", "res://assets/models/cars/sedan.glb", 1.42, Vector3(-68.0, 0.55, 50.0), 180.0, false],

		# Sport Bike right beside player spawn driveway!
		["bike", "SPORT BIKE", "res://assets/models/custom/sport_bike.glb", 1.0, Vector3(-9.0, 0.55, 42.5), 160.0, false],
		# Second bike parked cleanly beside ocean boulevard!
		["bike", "COAST BIKE", "res://assets/models/custom/sport_bike.glb", 1.0, Vector3(23.5, 0.55, -86.0), 90.0, false],

		# Heavy Trucks parked on commercial strip & residential corner!
		["truck", "HEAVY TRUCK", "res://assets/models/cars/truck.glb", 1.65, Vector3(-21.0, 0.65, 36.0), -90.0, false],
		["truck", "CARGO VAN", "res://assets/models/cars/delivery.glb", 1.58, Vector3(44.0, 0.65, -24.0), 0.0, false],

		# Sports taxi parked downtown
		["sports", "CITY TAXI", "res://assets/models/cars/taxi.glb", 1.40, Vector3(12.0, 0.55, -24.0), 90.0, false],

		# Active Police Cruisers!
		["police", "POLICE CRUISER", "res://assets/models/cars/police.glb", 1.35, Vector3(26.0, 0.55, 36.0), -90.0, true],
		["police", "POLICE CRUISER", "res://assets/models/cars/police.glb", 1.35, Vector3(-32.0, 0.55, -36.0), 180.0, true],
		["police", "POLICE INTERCEPTOR", "res://assets/models/cars/police.glb", 1.35, Vector3(32.0, 0.55, -62.0), 0.0, true],
	]

	for spec in list:
		var v := DrivableVehicle.new()
		v.vehicle_id = spec[0]
		v.display_name = spec[1]
		v.model_path = spec[2]
		v.model_scale = spec[3]
		v.is_police = spec[6]
		add_child(v)
		v.global_position = spec[4]
		v.rotation_degrees = Vector3(0, spec[5], 0)
		GameState.vehicles.append(v)
		if v.is_police:
			GameState.police_vehicles.append(v)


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

	# 4 SWAT Officers who chase & shoot back during Wanted Level >= 1!
	for sp in [Vector3(28, 0.1, 32), Vector3(-28, 0.1, -26), Vector3(24, 0.1, -74), Vector3(-42, 0.1, 32)]:
		var cop := PedNPC.new()
		cop.is_police = true
		cop.model_path = "res://assets/models/chars/swat.glb"
		cop.patrol_points = [sp, sp + Vector3(12, 0, 0)]
		add_child(cop)
		cop.global_position = sp
		GameState.npcs.append(cop)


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
	# Spawn right in front of the open house garage (red race car!) & parked sport bike facing street!
	foot_player.global_position = Vector3(-12.5, 0.25, 41.5)
	foot_player.rotation_degrees = Vector3(0, 180, 0)
	foot_player.set_active(false)
	GameState.foot_player = foot_player

	_menu_cam = Camera3D.new()
	_menu_cam.fov = 58.0
	_menu_cam.far = 300.0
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
	if _menu_cam and _menu_cam.current:
		_menu_t += delta * 0.16
		var x := sin(_menu_t) * 24.0 - 6.0
		var z := -142.0 + cos(_menu_t * 0.8) * 10.0
		_menu_cam.position = Vector3(x, 14.5, z)
		_menu_cam.look_at(Vector3(0.0, 8.0, -48.0), Vector3.UP)
