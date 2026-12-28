class_name DrivableVehicle
extends VehicleBody3D

@export var vehicle_id: String = "sports"  # "sports", "race", "suv", "truck", "bike", "police"
@export var display_name: String = "SPORTS COUPE"
@export var model_path: String = "res://assets/models/cars/sedan-sports.glb"
@export var model_scale: float = 1.42
@export var paint_tint: Color = Color(0.84, 0.16, 0.15)
@export var max_engine_force: float = 360.0
@export var max_brake_force: float = 42.0
@export var max_speed_kmh: float = 138.0
@export var is_police: bool = false
@export var is_traffic: bool = false
@export var traffic_axis: String = "x"  # "x" (East-West) or "z" (North-South)
@export var traffic_dir: float = 1.0
@export var traffic_lane_coord: float = 36.0

var is_driven: bool = false
var first_person: bool = true  # Default FP cockpit
var hull_hp: float = 100.0
var speed_kmh: float = 0.0

var fp_cam: Camera3D
var tp_cam: Camera3D
var _cockpit_root: Node3D
var _steering_wheel: Node3D
var _visual_root: Node3D
var _wheels: Array[VehicleWheel3D] = []
var _prev_vel: Vector3 = Vector3.ZERO
var _shake_amt: float = 0.0
var _engine_player: AudioStreamPlayer
var _spatial_siren: AudioStreamPlayer3D
var _smoke_fx: CPUParticles3D
var _tire_smoke_l: CPUParticles3D
var _tire_smoke_r: CPUParticles3D
var _headlights: Array[SpotLight3D] = []
var _head_bulbs: Array[MeshInstance3D] = []
var _brake_bars: Array[MeshInstance3D] = []
var _police_bar_r: MeshInstance3D
var _police_bar_b: MeshInstance3D
var _siren_t: float = 0.0
var _stuck_timer: float = 0.0

# Mobile input overrides set by HUD
var touch_steer: float = 0.0
var touch_gas: float = 0.0
var touch_brake: float = 0.0
var touch_drift: bool = false

const DEBRIS_MODELS := [
	"res://assets/models/cars/debris-bumper.glb",
	"res://assets/models/cars/debris-door.glb",
	"res://assets/models/cars/debris-tire.glb",
	"res://assets/models/cars/debris-spoiler-a.glb",
]


func _ready() -> void:
	add_to_group("vehicle")
	collision_layer = 2
	collision_mask = 1 | 2 | 4 | 8

	match vehicle_id:
		"truck":
			mass = 240.0
			max_engine_force = 540.0
			max_speed_kmh = 102.0
		"suv":
			mass = 155.0
			max_engine_force = 400.0
			max_speed_kmh = 122.0
		"race":
			mass = 115.0
			max_engine_force = 440.0
			max_speed_kmh = 166.0
		"bike":
			mass = 78.0
			max_engine_force = 300.0
			max_speed_kmh = 154.0
		"police":
			mass = 140.0
			max_engine_force = 430.0
			max_speed_kmh = 144.0
		_:
			mass = 122.0
			max_engine_force = 370.0
			max_speed_kmh = 140.0

	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.22, 0)
	linear_damp = 0.14
	angular_damp = 1.65

	_build_chassis_and_wheels()
	_build_cameras_and_cockpit()
	_build_lights()
	_build_fx_and_audio()
	if is_police:
		_build_police_lightbar()


func _build_chassis_and_wheels() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	if vehicle_id == "truck":
		box.size = Vector3(2.35, 1.55, 4.75)
		col.position = Vector3(0, 1.15, 0)
	elif vehicle_id == "bike":
		box.size = Vector3(1.10, 1.05, 2.20)
		col.position = Vector3(0, 0.84, 0)
	elif vehicle_id == "race":
		box.size = Vector3(1.90, 0.90, 3.65)
		col.position = Vector3(0, 0.72, 0)
	else:
		box.size = Vector3(1.88, 1.12, 3.70)
		col.position = Vector3(0, 0.88, 0)
	col.shape = box
	add_child(col)

	_visual_root = Node3D.new()
	add_child(_visual_root)

	var ps := load(model_path) as PackedScene
	var model: Node3D = null
	if ps:
		model = ps.instantiate() as Node3D
		model.scale = Vector3.ONE * model_scale
		if vehicle_id == "bike":
			model.position.y = 0.06
		# CULL_BACK keeps exterior paint crisp while preventing inner triangles from blocking FP windshield!
		_style_car_materials(model, false)
		_visual_root.add_child(model)

	var w_x := 0.92 if vehicle_id != "truck" else 1.14
	var w_z_f := 1.16 if vehicle_id != "truck" else 1.48
	var w_z_b := -1.16 if vehicle_id != "truck" else -1.52
	var w_rad := 0.42 if vehicle_id != "truck" else 0.50
	if vehicle_id == "bike":
		w_x = 0.62
		w_z_f = 0.82
		w_z_b = -0.82
		w_rad = 0.36

	var specs := [
		["wheel-front-left", Vector3(w_x, 0.44, w_z_f), true],
		["wheel-front-right", Vector3(-w_x, 0.44, w_z_f), true],
		["wheel-back-left", Vector3(w_x, 0.44, w_z_b), false],
		["wheel-back-right", Vector3(-w_x, 0.44, w_z_b), false],
	]

	for s in specs:
		var vw := VehicleWheel3D.new()
		vw.name = s[0]
		vw.position = s[1]
		vw.use_as_steering = s[2]
		vw.use_as_traction = true
		vw.wheel_radius = w_rad
		vw.wheel_rest_length = 0.16
		vw.suspension_stiffness = 38.0 if vehicle_id != "truck" else 48.0
		vw.suspension_max_force = 9500.0 if vehicle_id != "truck" else 18000.0
		vw.damping_compression = 0.88
		vw.damping_relaxation = 1.05
		vw.wheel_friction_slip = 3.2 if vehicle_id != "race" else 3.6
		vw.wheel_roll_influence = 0.14
		add_child(vw)
		_wheels.append(vw)

		if model and vehicle_id != "bike":
			var wm := _find_node(model, s[0])
			if wm:
				var keep_scale := wm.scale
				wm.get_parent().remove_child(wm)
				wm.position = Vector3.ZERO
				wm.rotation = Vector3.ZERO
				wm.scale = keep_scale * model_scale
				# Wheels can be mirrored negatively in Kenney GLB, so double-sided prevents missing rims
				_style_car_materials(wm, true)
				vw.add_child(wm)


func _style_car_materials(node: Node, double_sided: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for si in range(mi.mesh.get_surface_count()):
				var m := mi.mesh.surface_get_material(si)
				if m is StandardMaterial3D:
					var dup := m.duplicate() as StandardMaterial3D
					dup.cull_mode = BaseMaterial3D.CULL_DISABLED if double_sided else BaseMaterial3D.CULL_BACK
					dup.roughness = 0.28  # Realistic glossy car clearcoat reflections!
					dup.metallic = 0.35
					mi.set_surface_override_material(si, dup)
	for c in node.get_children():
		_style_car_materials(c, double_sided)


func _find_node(root: Node, target_name: String) -> Node3D:
	if root.name.to_lower() == target_name.to_lower() and root is Node3D:
		return root
	for c in root.get_children():
		var r := _find_node(c, target_name)
		if r:
			return r
	return null


func _build_cameras_and_cockpit() -> void:
	fp_cam = Camera3D.new()
	fp_cam.fov = 74.0
	fp_cam.near = 0.08
	fp_cam.far = 280.0
	if vehicle_id == "truck":
		fp_cam.position = Vector3(0.38, 2.18, 0.86)
	elif vehicle_id == "bike":
		fp_cam.position = Vector3(0.0, 1.46, -0.02)
	elif vehicle_id == "race":
		fp_cam.position = Vector3(0.20, 1.18, 0.36)
	elif vehicle_id == "suv":
		fp_cam.position = Vector3(0.28, 1.82, 0.42)
	elif vehicle_id == "police":
		fp_cam.position = Vector3(0.28, 1.68, 0.44)
	elif "sedan-sports" in model_path:
		fp_cam.position = Vector3(0.26, 1.54, 0.46)
	else:
		fp_cam.position = Vector3(0.26, 1.80, 0.46)
	fp_cam.rotation_degrees = Vector3(-5, 180, 0)
	add_child(fp_cam)

	if vehicle_id != "bike":
		_cockpit_root = Node3D.new()
		_cockpit_root.visible = false
		fp_cam.add_child(_cockpit_root)

		var dash_ps := load("res://assets/models/custom/car_cockpit.glb") as PackedScene
		if dash_ps:
			var dash := dash_ps.instantiate() as Node3D
			dash.position = Vector3(0, -0.14, -0.06)
			_cockpit_root.add_child(dash)

		var sw_ps := load("res://assets/models/custom/steering_wheel.glb") as PackedScene
		if sw_ps:
			_steering_wheel = sw_ps.instantiate() as Node3D
			_steering_wheel.position = Vector3(-0.32, -0.19, -0.52)
			_steering_wheel.scale = Vector3.ONE * 0.78
			_steering_wheel.rotation_degrees = Vector3(-16, 0, 0)
			_cockpit_root.add_child(_steering_wheel)

		# Sleek paint-matched EXTERIOR HOOD (narrow nose for F1 race car!)
		var hood_mat := StandardMaterial3D.new()
		hood_mat.albedo_color = paint_tint
		hood_mat.roughness = 0.24
		hood_mat.metallic = 0.45
		var hood_mi := MeshInstance3D.new()
		var hbm := BoxMesh.new()
		if vehicle_id == "race":
			hbm.size = Vector3(0.56, 0.06, 1.38)
			hood_mi.position = Vector3(0.0, -0.46, -1.32)
			hood_mi.rotation_degrees = Vector3(8.0, 0, 0)
		elif vehicle_id == "truck":
			hbm.size = Vector3(1.98, 0.08, 1.15)
			hood_mi.position = Vector3(0.0, -0.46, -1.36)
			hood_mi.rotation_degrees = Vector3(7.0, 0, 0)
		else:
			hbm.size = Vector3(1.52, 0.065, 1.28)
			hood_mi.position = Vector3(0.0, -0.46, -1.42)
			hood_mi.rotation_degrees = Vector3(9.5, 0, 0)
		hbm.material = hood_mat
		hood_mi.mesh = hbm
		_cockpit_root.add_child(hood_mi)

		var dark_mat := StandardMaterial3D.new()
		dark_mat.albedo_color = Color(0.08, 0.09, 0.11)
		dark_mat.roughness = 0.52
		var glass_mat := StandardMaterial3D.new()
		glass_mat.albedo_color = Color(0.46, 0.62, 0.78)
		glass_mat.metallic = 0.90
		glass_mat.roughness = 0.08

		# Subtle A-pillar windshield frame (street cars & trucks) so cabin feels real!
		if vehicle_id != "race":
			for px in [-0.78, 0.78]:
				var pil := MeshInstance3D.new()
				var pm := BoxMesh.new()
				pm.size = Vector3(0.065, 0.62, 0.075)
				pm.material = dark_mat
				pil.mesh = pm
				pil.position = Vector3(px, 0.05, -0.60)
				pil.rotation_degrees = Vector3(14.0, 0.0, -16.0 if px < 0 else 16.0)
				_cockpit_root.add_child(pil)

		# Sleek left & right side-view mirror housings flanking the doors
		var mx := 0.58 if vehicle_id == "race" else (1.06 if vehicle_id == "truck" else 0.90)
		var mw := 0.16 if vehicle_id == "race" else 0.19
		for sx: float in [-mx, mx]:
			var m_body := MeshInstance3D.new()
			var mb := BoxMesh.new()
			mb.size = Vector3(mw, 0.085, 0.075)
			mb.material = hood_mat
			m_body.mesh = mb
			m_body.position = Vector3(sx, -0.24, -0.82)
			_cockpit_root.add_child(m_body)
			var m_gl := MeshInstance3D.new()
			var mg := BoxMesh.new()
			mg.size = Vector3(mw - 0.03, 0.058, 0.015)
			mg.material = glass_mat
			m_gl.mesh = mg
			m_gl.position = Vector3(sx, -0.24, -0.778)
			_cockpit_root.add_child(m_gl)

	tp_cam = Camera3D.new()
	tp_cam.fov = 66.0
	tp_cam.far = 290.0
	tp_cam.position = Vector3(0, 3.4 if vehicle_id == "truck" else 2.6, -6.8 if vehicle_id != "bike" else -4.4)
	add_child(tp_cam)
	tp_cam.look_at_from_position(tp_cam.position, Vector3(0, 1.1, 2.0), Vector3.UP)


func _build_lights() -> void:
	# Dynamic headlights (turn ON automatically at sunset/night!)
	var z_f := 1.95 if vehicle_id != "truck" else 2.45
	var x_off := 0.62 if vehicle_id != "bike" else 0.0
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_mat.albedo_color = Color(1.0, 0.94, 0.76)

	var xs: Array[float] = []
	if vehicle_id == "bike":
		xs.append(0.0)
	else:
		xs.append(-x_off)
		xs.append(x_off)
	for hx: float in xs:
		var bulb := MeshInstance3D.new()
		var q := BoxMesh.new()
		q.size = Vector3(0.24, 0.12, 0.06)
		q.material = bulb_mat
		bulb.mesh = q
		bulb.position = Vector3(hx, 0.58, z_f + 0.02)
		bulb.visible = false
		add_child(bulb)
		_head_bulbs.append(bulb)

	# Single efficient merged SpotLight3D headlight cone per car (fast on Android!)
	var spot := SpotLight3D.new()
	spot.position = Vector3(0, 0.85, z_f + 0.1)
	spot.rotation_degrees = Vector3(-8, 180, 0)
	spot.light_color = Color(1.0, 0.92, 0.72)
	spot.light_energy = 5.5
	spot.spot_range = 28.0
	spot.spot_angle = 34.0
	spot.shadow_enabled = false
	spot.visible = false
	add_child(spot)
	_headlights.append(spot)

	# Rear brake lights
	var z_b := -1.85 if vehicle_id != "truck" else -2.35
	var br_mat := StandardMaterial3D.new()
	br_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	br_mat.albedo_color = Color(1.0, 0.10, 0.08)
	var bxs: Array[float] = []
	if vehicle_id == "bike":
		bxs.append(0.0)
	else:
		bxs.append(-0.62)
		bxs.append(0.62)
	for bx: float in bxs:
		var bl := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.26, 0.12, 0.06)
		bm.material = br_mat
		bl.mesh = bm
		bl.position = Vector3(bx, 0.76, z_b)
		bl.visible = false
		add_child(bl)
		_brake_bars.append(bl)


func _build_fx_and_audio() -> void:
	_engine_player = AudioStreamPlayer.new()
	var apath := "res://assets/audio/engine_car.wav"
	if vehicle_id == "bike":
		apath = "res://assets/audio/engine_bike.wav"
	elif vehicle_id == "truck":
		apath = "res://assets/audio/engine_truck.wav"
	var st := load(apath) as AudioStreamWAV
	if st:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = int(st.get_length() * st.mix_rate)
		_engine_player.stream = st
		_engine_player.volume_db = -11.0
	add_child(_engine_player)

	# Spatial 3D police siren (gets louder as cops close in!)
	if is_police:
		_spatial_siren = AudioStreamPlayer3D.new()
		var sr := load("res://assets/audio/police_siren.wav") as AudioStreamWAV
		if sr:
			sr.loop_mode = AudioStreamWAV.LOOP_FORWARD
			sr.loop_end = int(sr.get_length() * sr.mix_rate)
			_spatial_siren.stream = sr
			_spatial_siren.unit_size = 16.0
			_spatial_siren.max_distance = 85.0
			_spatial_siren.volume_db = -6.0
		add_child(_spatial_siren)

	# Hood smoke when damaged
	_smoke_fx = _make_smoke_emitter(Vector3(0, 1.1, 1.35), 12, Color(0.24, 0.25, 0.27, 0.45), 0.70)
	add_child(_smoke_fx)

	# Rear-wheel drift tire smoke!
	var ts_x := 0.90 if vehicle_id != "bike" else 0.0
	_tire_smoke_l = _make_smoke_emitter(Vector3(ts_x, 0.22, -1.2), 14, Color(0.86, 0.87, 0.88, 0.42), 0.58)
	_tire_smoke_r = _make_smoke_emitter(Vector3(-ts_x, 0.22, -1.2), 14, Color(0.86, 0.87, 0.88, 0.42), 0.58)
	add_child(_tire_smoke_l)
	add_child(_tire_smoke_r)


func _make_smoke_emitter(pos: Vector3, amt: int, col: Color, sz: float) -> CPUParticles3D:
	var fx := CPUParticles3D.new()
	fx.emitting = false
	fx.amount = amt + 6
	fx.lifetime = 0.72
	fx.position = pos
	fx.direction = Vector3(0, 1, -0.35)
	fx.spread = 36.0
	fx.initial_velocity_min = 0.9
	fx.initial_velocity_max = 2.0
	fx.gravity = Vector3(0, 0.9, 0)
	fx.scale_amount_min = 0.65
	fx.scale_amount_max = 1.35

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([col, Color(col.r, col.g, col.b, col.a * 0.42), Color(col.r, col.g, col.b, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64

	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.albedo_color = Color(1, 1, 1, 1)
	m.albedo_texture = tex
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var q := QuadMesh.new()
	q.size = Vector2(sz * 1.15, sz * 1.15)
	q.material = m
	fx.mesh = q
	return fx


func _build_police_lightbar() -> void:
	for info in [[0.34, Color(1.0, 0.12, 0.12)], [-0.34, Color(0.14, 0.45, 1.0)]]:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.42, 0.14, 0.24)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = info[1]
		bm.material = mat
		m.mesh = bm
		m.position = Vector3(info[0], 1.78, 0.08)
		add_child(m)
		if info[0] > 0:
			_police_bar_r = m
		else:
			_police_bar_b = m


func repair_full() -> void:
	hull_hp = 100.0
	_smoke_fx.emitting = false
	GameState.play_sfx("res://assets/audio/car_door.wav", -4.0, 1.5)
	GameState.toast.emit("VEHICLE REPAIRED — 100%")
	GameState.stats_changed.emit()


func enter_vehicle() -> void:
	is_driven = true
	is_traffic = false  # Player stole it!
	GameState.active_vehicle = self
	GameState.play_sfx("res://assets/audio/car_door.wav", -2.0)
	if _engine_player.stream:
		_engine_player.play()
	set_camera_mode(first_person)
	GameState.stats_changed.emit()


func exit_vehicle() -> void:
	is_driven = false
	engine_force = 0.0
	brake = 14.0
	if _engine_player.playing:
		_engine_player.stop()
	if _cockpit_root:
		_cockpit_root.visible = false
	if _visual_root:
		_visual_root.visible = true

	# Safe wall-checked exit spot (prevents spawning inside garages or skyscrapers!)
	var p := GameState.foot_player
	if p:
		var space := get_world_3d().direct_space_state
		var offsets: Array[Vector3] = [
			global_transform.basis.x * 2.15,
			-global_transform.basis.x * 2.15,
			-global_transform.basis.z * 2.8,
			Vector3(0, 2.2, 0),
		]
		var chosen: Vector3 = global_position + offsets[3]
		for off: Vector3 in offsets:
			var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.9, 0), global_position + off + Vector3(0, 0.9, 0), 1, [get_rid()])
			if space.intersect_ray(q).is_empty():
				chosen = global_position + off + Vector3(0, 0.4, 0)
				break
		p.global_position = chosen
		p.set_active(true)

	GameState.active_vehicle = null
	GameState.play_sfx("res://assets/audio/car_door.wav", -4.0, 0.9)
	GameState.save_game()
	GameState.stats_changed.emit()


func toggle_camera() -> void:
	first_person = not first_person
	set_camera_mode(first_person)


func set_camera_mode(fp: bool) -> void:
	first_person = fp
	if not is_driven:
		return
	if fp:
		fp_cam.current = true
		tp_cam.current = false
		if _cockpit_root:
			_cockpit_root.visible = true
		# KEEP _visual_root VISIBLE so the car's real body, fenders, doors, wheels & shadows are always present!
		if _visual_root:
			_visual_root.visible = true
	else:
		fp_cam.current = false
		tp_cam.current = true
		if _cockpit_root:
			_cockpit_root.visible = false
		if _visual_root:
			_visual_root.visible = true


func take_bullet_hit(hit_pos: Vector3) -> void:
	hull_hp = max(10.0, hull_hp - 6.0)
	GameState.spawn_fx_burst(hit_pos, Color(1.0, 0.78, 0.25))
	if is_police:
		GameState.add_wanted(1)
	if hull_hp < 52.0:
		_smoke_fx.emitting = true


func _spawn_crash_debris(impact_speed: float) -> void:
	if not GameState.world_root:
		return
	var count := 2 if impact_speed > 13.0 else 1
	for _i in range(count):
		var rb := RigidBody3D.new()
		rb.mass = 4.0
		rb.collision_layer = 8
		rb.collision_mask = 1 | 2
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.7, 0.25, 0.4)
		col.shape = bs
		rb.add_child(col)
		var path: String = DEBRIS_MODELS[randi() % DEBRIS_MODELS.size()]
		var ps := load(path) as PackedScene
		if ps:
			var m := ps.instantiate() as Node3D
			m.scale = Vector3.ONE * 1.25
			_style_car_materials(m, true)
			rb.add_child(m)
		GameState.world_root.add_child(rb)
		rb.global_position = global_position + global_transform.basis.z * 1.6 + Vector3(randf_range(-0.6, 0.6), 1.0, randf_range(-0.6, 0.6))
		rb.linear_velocity = Vector3(randf_range(-6, 6), randf_range(3.5, 7.5), randf_range(-6, 6))
		rb.angular_velocity = Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5))
		get_tree().create_timer(10.0).timeout.connect(func() -> void:
			if is_instance_valid(rb):
				rb.queue_free()
		)


func _physics_process(delta: float) -> void:
	var vel := linear_velocity
	speed_kmh = vel.length() * 3.6

	# Automatic headlights at dusk/night!
	var night := GameState.is_night
	for hl in _headlights:
		hl.visible = night and (is_driven or is_traffic or is_police)
	for hb in _head_bulbs:
		hb.visible = night and not (is_driven and first_person)

	# Boundary safety
	if global_position.z < -100.0 and global_position.y < 1.2:
		linear_velocity.z = max(linear_velocity.z, 8.0)
	if abs(global_position.x) > 148.0 or global_position.z > 132.0:
		linear_velocity *= -0.45

	# Crash detection using pooled sparks + real flying CC0 debris
	var dv := (vel - _prev_vel).length()
	if dv > 7.8 and (is_driven or _prev_vel.length() > 7.0):
		var dmg := clampf((dv - 6.0) * 2.2, 4.0, 26.0)
		hull_hp = max(8.0, hull_hp - dmg)
		_shake_amt = min(0.28, dv * 0.018)
		GameState.spawn_fx_burst(global_position + global_transform.basis.z * 1.4 + Vector3(0, 0.8, 0), Color(1.0, 0.78, 0.25))
		_spawn_crash_debris(dv)
		if hull_hp < 52.0:
			_smoke_fx.emitting = true
		if is_driven:
			GameState.crashes += 1
			GameState.play_sfx("res://assets/audio/crash_impact.wav", -2.0, randf_range(0.85, 1.15))
			GameState.stats_changed.emit()
	_prev_vel = vel

	# Police lightbar flash & 3D spatial siren
	if is_police:
		var chase := GameState.wanted_level > 0 and GameState.game_started
		_siren_t += delta * (10.0 if chase else 2.2)
		var flash := sin(_siren_t) > 0.0
		if _police_bar_r:
			_police_bar_r.visible = flash or not chase
		if _police_bar_b:
			_police_bar_b.visible = (not flash) or not chase
		if _spatial_siren:
			if chase and not _spatial_siren.playing:
				_spatial_siren.play()
			elif not chase and _spatial_siren.playing:
				_spatial_siren.stop()

	if is_driven:
		_drive_player(delta)
	elif is_police and GameState.wanted_level > 0 and GameState.game_started:
		_drive_police_ai(delta)
	elif is_traffic:
		_drive_traffic_ai(delta)
	else:
		engine_force = 0.0
		brake = 10.0
		steering = lerp(steering, 0.0, 6.0 * delta)
		_tire_smoke_l.emitting = false
		_tire_smoke_r.emitting = false


func _drive_player(delta: float) -> void:
	var steer := touch_steer
	var gas := touch_gas
	var brk := touch_brake
	var drift := touch_drift
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		steer += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		steer -= 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		gas = 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		brk = 1.0
	if Input.is_key_pressed(KEY_SPACE):
		drift = true

	steer = clampf(steer, -1.0, 1.0)
	var fwd_speed := linear_velocity.dot(global_transform.basis.z)
	var lat_speed := absf(linear_velocity.dot(global_transform.basis.x))
	steering = lerp(steering, steer * (0.48 if vehicle_id != "truck" else 0.40), 7.5 * delta)

	if gas > 0.05 and speed_kmh < max_speed_kmh:
		engine_force = gas * max_engine_force
		brake = 0.0
	elif brk > 0.05:
		if fwd_speed > 1.8:
			engine_force = 0.0
			brake = brk * max_brake_force
		else:
			engine_force = -brk * max_engine_force * 0.62
			brake = 0.0
	else:
		engine_force = 0.0
		brake = 3.5

	# Brake lights glow when braking or drifting!
	for bb in _brake_bars:
		bb.visible = (brk > 0.05 or drift or GameState.is_night)

	# Drift grip & billowing rear tire smoke!
	for i in range(_wheels.size()):
		if i >= 2:
			_wheels[i].wheel_friction_slip = 1.25 if drift else (3.2 if vehicle_id != "race" else 3.6)
	if drift:
		brake = 13.0
	var smoking := (drift and speed_kmh > 16.0) or (lat_speed > 3.0 and speed_kmh > 22.0)
	_tire_smoke_l.emitting = smoking
	_tire_smoke_r.emitting = smoking

	# Bike lean tilt!
	if vehicle_id == "bike" and _visual_root:
		var target_lean := -steering * clampf(speed_kmh / 55.0, 0.0, 1.0) * 0.52
		_visual_root.rotation.z = lerp(_visual_root.rotation.z, target_lean, 8.0 * delta)

	# FIXED STEERING WHEEL ROTATION DIRECTION!
	# Positive steering = LEFT turn (+X in VehicleBody3D). Camera faces -Z, so +Z points back toward driver.
	# Right-hand rule: +rotation.z rotates CCW = LEFT!
	if _steering_wheel:
		_steering_wheel.rotation.z = lerp(_steering_wheel.rotation.z, steering * 2.6, 10.0 * delta)

	if _engine_player.playing:
		_engine_player.pitch_scale = clampf(0.75 + speed_kmh / 92.0, 0.75, 2.35)

	if _shake_amt > 0.002:
		_shake_amt = max(0.0, _shake_amt - delta * 0.85)
		fp_cam.h_offset = randf_range(-_shake_amt, _shake_amt)
		fp_cam.v_offset = randf_range(-_shake_amt, _shake_amt)
	else:
		fp_cam.h_offset = 0.0
		fp_cam.v_offset = 0.0

	# Wall-collision Spring-Arm pull-in for 3P camera (ZERO wall clipping!)
	if not first_person:
		var anchor := global_position + Vector3(0, 1.6, 0)
		var desired := global_position - global_transform.basis.z * (7.2 if vehicle_id != "bike" else 4.6) + Vector3(0, 3.2 if vehicle_id == "truck" else 2.5, 0)
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(anchor, desired, 1, [get_rid()])
		var hit := space.intersect_ray(q)
		var cam_pos: Vector3 = desired if hit.is_empty() else (hit["position"] as Vector3).lerp(anchor, 0.14)
		tp_cam.global_position = tp_cam.global_position.lerp(cam_pos, 10.0 * delta)
		tp_cam.look_at(global_position + Vector3(0, 1.2, 0), Vector3.UP)

	# Auto-upright if flipped
	if global_transform.basis.y.dot(Vector3.UP) < 0.25 and speed_kmh < 6.0:
		rotation.z = lerp_angle(rotation.z, 0.0, 4.0 * delta)
		rotation.x = lerp_angle(rotation.x, 0.0, 4.0 * delta)


func _drive_traffic_ai(delta: float) -> void:
	# Smooth autonomous lane cruising + traffic light stops + forward obstacle collision avoidance!
	var stop_now := false
	var sig := GameState.signal_phase
	# Check nearest signal intersection ahead on road
	var pos := global_position
	var fwd := global_transform.basis.z
	if traffic_axis == "x":
		for ix in [-32.0, 32.0]:
			var dx: float = (ix - pos.x) * traffic_dir
			if dx > 5.5 and dx < 14.0 and sig != 2:  # Stop unless EW is GREEN!
				stop_now = true
		# Wrap cleanly around city loop
		if traffic_dir > 0 and pos.x > 136.0:
			global_position.x = -132.0
		elif traffic_dir < 0 and pos.x < -136.0:
			global_position.x = 132.0
	else:
		for iz in [-24.0, 36.0]:
			var dz: float = (iz - pos.z) * traffic_dir
			if dz > 5.5 and dz < 14.0 and sig != 0:  # Stop unless NS is GREEN!
				stop_now = true
		if traffic_dir > 0 and pos.z > 122.0:
			global_position.z = -90.0
		elif traffic_dir < 0 and pos.z < -90.0:
			global_position.z = 122.0

	# Forward raycast obstacle avoidance (cars / player / NPCs!)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.9, 0) + fwd * 2.1, pos + Vector3(0, 0.9, 0) + fwd * 9.5, 2 | 4, [get_rid()])
	if not space.intersect_ray(q).is_empty():
		stop_now = true

	# Mild steering back to exact lane center
	var target_yaw := (PI * 0.5 if traffic_dir > 0 else -PI * 0.5) if traffic_axis == "x" else (0.0 if traffic_dir > 0 else PI)
	var yaw_err := wrapf(target_yaw - rotation.y, -PI, PI)
	steering = lerp(steering, clampf(yaw_err * 1.4, -0.35, 0.35), 6.0 * delta)

	for bb in _brake_bars:
		bb.visible = stop_now or GameState.is_night
	if stop_now:
		engine_force = 0.0
		brake = 24.0
	elif speed_kmh < 42.0:
		engine_force = max_engine_force * 0.56
		brake = 0.0
	else:
		engine_force = 0.0
		brake = 2.0


func _drive_police_ai(delta: float) -> void:
	var target := GameState.get_active_pos()
	var to_t := target - global_position
	to_t.y = 0
	var dist := to_t.length()
	if dist < 4.8:
		engine_force = 0.0
		brake = 18.0
		return
	var local_dir := global_transform.basis.inverse() * to_t.normalized()
	var steer_val := clampf(atan2(local_dir.x, local_dir.z) * 1.4, -0.5, 0.5)
	steering = lerp(steering, steer_val, 5.0 * delta)
	engine_force = max_engine_force * 0.80 if speed_kmh < 94.0 else 0.0
	brake = 0.0
	if speed_kmh < 2.0:
		_stuck_timer += delta
		if _stuck_timer > 2.2:
			_stuck_timer = 0.0
			linear_velocity = -global_transform.basis.z * 5.0
	else:
		_stuck_timer = 0.0
