class_name DrivableVehicle
extends VehicleBody3D

@export var vehicle_id: String = "sports"  # "concept", "sports", "race", "suv", "truck", "bike", "police"
@export var display_name: String = "SPORTS COUPE"
@export var model_slug: String = "red-sports-car"
@export var model_path: String = "res://assets/models/hd/red-sports-car.glb"
@export var paint_tint: Color = Color(0.84, 0.16, 0.15)
@export var max_engine_force: float = 380.0
@export var max_brake_force: float = 48.0
@export var max_speed_kmh: float = 152.0
@export var is_police: bool = false
@export var is_traffic: bool = false
@export var traffic_axis: String = "x"
@export var traffic_dir: float = 1.0

var is_driven: bool = false
var first_person: bool = false  # Default sleek 3P chase cam to showcase HD car body, reflections & drift smoke!
var hull_hp: float = 100.0
var speed_kmh: float = 0.0

var fp_cam: Camera3D
var tp_cam: Camera3D
var _cockpit_root: Node3D
var _steering_wheel: Node3D
var _visual_root: Node3D
var _model_root: Node3D
var _wheels: Array[VehicleWheel3D] = []
var _cc_wheels: Array[Node3D] = []  # FL, FR, RL, RR visual nodes for CarConcept
var _cc_wheel_spin: float = 0.0
var _prev_vel: Vector3 = Vector3.ZERO
var _spawn_grace: float = 1.4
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
var _police_light_r: OmniLight3D
var _police_light_b: OmniLight3D
var _siren_t: float = 0.0
var _stuck_timer: float = 0.0
var _bounds_sz: Vector3 = Vector3(2.05, 1.45, 4.55)
var _wheel_rad: float = 0.34
var _is_concept: bool = false

# Mobile / keyboard input overrides
var touch_steer: float = 0.0
var touch_gas: float = 0.0
var touch_brake: float = 0.0
var touch_drift: bool = false


func _ready() -> void:
	add_to_group("vehicle")
	collision_layer = 2
	collision_mask = 1 | 2 | 4 | 8
	_is_concept = (vehicle_id == "concept" or "car_concept" in model_path)
	_bounds_sz = GameState.get_asset_size(model_slug, Vector3(2.08, 1.48, 4.6))

	match vehicle_id:
		"truck":
			mass = 260.0
			max_engine_force = 680.0
			max_speed_kmh = 104.0
			_wheel_rad = 0.45
		"suv":
			mass = 165.0
			max_engine_force = 470.0
			max_speed_kmh = 128.0
			_wheel_rad = 0.39
		"race", "concept":
			mass = 118.0
			max_engine_force = 520.0
			max_speed_kmh = 182.0
			_wheel_rad = 0.35
		"bike":
			mass = 82.0
			max_engine_force = 330.0
			max_speed_kmh = 164.0
			_wheel_rad = 0.33
		"police":
			mass = 148.0
			max_engine_force = 480.0
			max_speed_kmh = 154.0
			_wheel_rad = 0.35
		_:
			mass = 128.0
			max_engine_force = 420.0
			max_speed_kmh = 148.0
			_wheel_rad = 0.34

	if "ambulance" in model_slug or "van" in model_slug:
		mass = 195.0
		max_engine_force = 510.0
		_wheel_rad = 0.39

	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.28, 0)
	linear_damp = 0.16
	angular_damp = 1.9

	_build_chassis_and_wheels()
	_build_cameras_and_cockpit()
	_build_lights()
	_build_fx_and_audio()
	if is_police:
		_build_police_lightbar()


func _build_chassis_and_wheels() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var cw := clampf(_bounds_sz.x * 0.88, 1.0, 2.55)
	if vehicle_id == "bike":
		cw = 0.88
	elif _is_concept:
		cw = 2.08
	var ch := clampf(_bounds_sz.y * 0.78, 0.82, 2.6)
	var cl := clampf(_bounds_sz.z * 0.90, 2.0, 6.4)
	box.size = Vector3(cw, ch, cl)
	col.shape = box
	col.position = Vector3(0, _wheel_rad * 0.65 + ch * 0.5, 0)
	add_child(col)

	_visual_root = Node3D.new()
	add_child(_visual_root)

	var ps := load(model_path) as PackedScene
	if ps:
		_model_root = ps.instantiate() as Node3D
		# Every HD GLB is normalized in Blender with bottom flush at y=0.0, nose facing Godot +Z!
		_model_root.position = Vector3(0, 0.0, 0)
		_enhance_hd_materials(_model_root)
		_visual_root.add_child(_model_root)

		if _is_concept:
			for wn in ["WheelFrontL", "WheelFrontR", "WheelRearL", "WheelRearR"]:
				var wnode := _find_node(_model_root, wn)
				if wnode:
					_cc_wheels.append(wnode)
			var stw := _find_node(_model_root, "InteriorSteeringWheel01")
			if stw:
				_steering_wheel = stw

	# Accurate wheel collider geometry proportional to measured asset size!
	var w_x := clampf(cw * 0.44, 0.42, 1.12)
	var w_z_f := _bounds_sz.z * 0.30
	var w_z_b := -_bounds_sz.z * 0.30
	if vehicle_id == "bike":
		w_x = 0.52  # Wide enough invisible stabilizer pair so physics bike never tips over
		w_z_f = 0.74
		w_z_b = -0.74

	var rest_len := 0.14
	var w_y := _wheel_rad + rest_len * 0.55

	var specs := [
		["wheel-front-left", Vector3(w_x, w_y, w_z_f), true],
		["wheel-front-right", Vector3(-w_x, w_y, w_z_f), true],
		["wheel-back-left", Vector3(w_x, w_y, w_z_b), false],
		["wheel-back-right", Vector3(-w_x, w_y, w_z_b), false],
	]

	for s in specs:
		var vw := VehicleWheel3D.new()
		vw.name = s[0]
		vw.position = s[1]
		vw.use_as_steering = s[2]
		vw.use_as_traction = true
		vw.wheel_radius = _wheel_rad
		vw.wheel_rest_length = rest_len
		vw.suspension_stiffness = 44.0 if vehicle_id != "truck" else 56.0
		vw.suspension_max_force = 11000.0 if vehicle_id != "truck" else 22000.0
		vw.damping_compression = 0.92
		vw.damping_relaxation = 1.15
		vw.wheel_friction_slip = 3.6 if vehicle_id in ["race", "concept"] else 3.2
		vw.wheel_roll_influence = 0.08
		add_child(vw)
		_wheels.append(vw)


func _enhance_hd_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for si in range(mi.mesh.get_surface_count()):
				var m := mi.mesh.surface_get_material(si)
				if m is StandardMaterial3D:
					var dup := m.duplicate() as StandardMaterial3D
					var mname := m.resource_name.to_lower()
					dup.cull_mode = BaseMaterial3D.CULL_BACK
					if _is_concept:
						if "paint" in mname:
							dup.roughness = 0.14
							dup.metallic = 0.72
							dup.clearcoat_enabled = true
							dup.clearcoat = 1.0
							dup.clearcoat_roughness = 0.08
						elif "tire" in mname or "floormat" in mname or "carpet" in mname:
							dup.roughness = 0.88
							dup.metallic = 0.0
						elif "glass" in mname:
							dup.roughness = 0.06
							dup.metallic = 0.18
							dup.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
							dup.albedo_color.a = 0.42
						elif "chrome" in mname or "disc" in mname or "mirror" in mname:
							dup.roughness = 0.16
							dup.metallic = 0.95
					else:
						# Preserve baked Mint ORM/Normal/Albedo textures, only add glossy automotive clearcoat!
						if vehicle_id != "bike" and not ("truck" in model_slug or "ambulance" in model_slug):
							dup.clearcoat_enabled = true
							dup.clearcoat = 0.65
							dup.clearcoat_roughness = 0.14
					mi.set_surface_override_material(si, dup)
	for c in node.get_children():
		_enhance_hd_materials(c)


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
	fp_cam.fov = 72.0
	fp_cam.near = 0.06
	fp_cam.far = 360.0
	var roof_y := _bounds_sz.y
	if _is_concept:
		# Driver's eye directly behind the steering wheel & digital gauge cluster with clear road sightline!
		fp_cam.position = Vector3(-0.36, 1.17, 0.34)
	elif vehicle_id == "bike":
		fp_cam.position = Vector3(0.0, roof_y + 0.18, -0.05)
	elif vehicle_id == "truck":
		fp_cam.position = Vector3(0.50, roof_y * 0.78, _bounds_sz.z * 0.34)
	elif vehicle_id == "suv":
		fp_cam.position = Vector3(0.38, roof_y * 0.80, _bounds_sz.z * 0.08)
	else:
		# Crisp hood/windshield driver cam looking cleanly over the real sculpted HD hood (zero fake boxes!)
		fp_cam.position = Vector3(0.0, roof_y + 0.08, _bounds_sz.z * 0.12)
	fp_cam.rotation_degrees = Vector3(-4.0, 180.0, 0.0)
	add_child(fp_cam)

	# Mount REAL CC0 racing steering wheel only on non-CarConcept cars when in 1P!
	if vehicle_id != "bike" and not _is_concept:
		_cockpit_root = Node3D.new()
		_cockpit_root.visible = false
		fp_cam.add_child(_cockpit_root)
		var sw_ps := load("res://assets/models/hd/racing-steering-wheel.glb") as PackedScene
		if sw_ps:
			_steering_wheel = sw_ps.instantiate() as Node3D
			_steering_wheel.position = Vector3(-0.22, -0.26, -0.52)
			_steering_wheel.rotation_degrees = Vector3(-14.0, 0.0, 0.0)
			_steering_wheel.scale = Vector3.ONE * 0.88
			_cockpit_root.add_child(_steering_wheel)

	tp_cam = Camera3D.new()
	tp_cam.fov = 62.0
	tp_cam.far = 360.0
	var back_d := _bounds_sz.z * 1.48 if vehicle_id != "bike" else 4.2
	var cam_h := clampf(_bounds_sz.y * 1.52, 2.05, 4.6)
	tp_cam.position = Vector3(0, cam_h, -back_d)
	add_child(tp_cam)
	tp_cam.look_at_from_position(tp_cam.position, Vector3(0, _bounds_sz.y * 0.55, 1.5), Vector3.UP)


func _build_lights() -> void:
	var z_f := _bounds_sz.z * 0.46
	var x_off := _bounds_sz.x * 0.33 if vehicle_id != "bike" else 0.0
	var ly := clampf(_bounds_sz.y * 0.42, 0.50, 1.02)

	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_mat.albedo_color = Color(1.0, 0.95, 0.82)

	var xs: Array[float] = []
	if vehicle_id == "bike":
		xs.append(0.0)
	else:
		xs.append(-x_off)
		xs.append(x_off)
	for hx: float in xs:
		var bulb := MeshInstance3D.new()
		var q := SphereMesh.new()
		q.radius = 0.09
		q.height = 0.12
		q.material = bulb_mat
		bulb.mesh = q
		bulb.position = Vector3(hx, ly, z_f)
		bulb.visible = false
		add_child(bulb)
		_head_bulbs.append(bulb)

	var spot := SpotLight3D.new()
	spot.position = Vector3(0, ly + 0.15, z_f + 0.08)
	spot.rotation_degrees = Vector3(-7.0, 180.0, 0.0)
	spot.light_color = Color(1.0, 0.93, 0.78)
	spot.light_energy = 7.0
	spot.spot_range = 34.0
	spot.spot_angle = 36.0
	spot.shadow_enabled = false
	spot.visible = false
	add_child(spot)
	_headlights.append(spot)

	var z_b := -_bounds_sz.z * 0.49
	var br_mat := StandardMaterial3D.new()
	br_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	br_mat.albedo_color = Color(1.0, 0.10, 0.08)
	var by := clampf(_bounds_sz.y * 0.48, 0.62, 1.15)
	var bxs: Array[float] = []
	if vehicle_id == "bike":
		bxs.append(0.0)
	else:
		bxs.append(-x_off)
		bxs.append(x_off)
	for bx: float in bxs:
		var bl := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.24, 0.09, 0.04)
		bm.material = br_mat
		bl.mesh = bm
		bl.position = Vector3(bx, by, z_b)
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
		_engine_player.volume_db = -12.0
	add_child(_engine_player)

	if is_police:
		_spatial_siren = AudioStreamPlayer3D.new()
		var sr := load("res://assets/audio/police_siren.wav") as AudioStreamWAV
		if sr:
			sr.loop_mode = AudioStreamWAV.LOOP_FORWARD
			sr.loop_end = int(sr.get_length() * sr.mix_rate)
			_spatial_siren.stream = sr
			_spatial_siren.unit_size = 18.0
			_spatial_siren.max_distance = 95.0
			_spatial_siren.volume_db = -5.0
		add_child(_spatial_siren)

	_smoke_fx = _make_smoke_emitter(Vector3(0, _bounds_sz.y * 0.65, _bounds_sz.z * 0.34), 14, Color(0.22, 0.23, 0.25, 0.50), 0.72)
	add_child(_smoke_fx)

	var ts_x := _bounds_sz.x * 0.40 if vehicle_id != "bike" else 0.0
	var ts_z := -_bounds_sz.z * 0.30
	_tire_smoke_l = _make_smoke_emitter(Vector3(ts_x, 0.16, ts_z), 16, Color(0.90, 0.90, 0.92, 0.46), 0.64)
	_tire_smoke_r = _make_smoke_emitter(Vector3(-ts_x, 0.16, ts_z), 16, Color(0.90, 0.90, 0.92, 0.46), 0.64)
	add_child(_tire_smoke_l)
	add_child(_tire_smoke_r)


func _make_smoke_emitter(pos: Vector3, amt: int, col: Color, sz: float) -> CPUParticles3D:
	var fx := CPUParticles3D.new()
	fx.emitting = false
	fx.amount = amt
	fx.lifetime = 0.78
	fx.position = pos
	fx.direction = Vector3(0, 1, -0.35)
	fx.spread = 36.0
	fx.initial_velocity_min = 0.9
	fx.initial_velocity_max = 2.2
	fx.gravity = Vector3(0, 0.85, 0)
	fx.scale_amount_min = 0.7
	fx.scale_amount_max = 1.6

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	grad.colors = PackedColorArray([col, Color(col.r, col.g, col.b, col.a * 0.44), Color(col.r, col.g, col.b, 0.0)])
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
	var roof_y := _bounds_sz.y + 0.04
	for info in [[0.32, Color(1.0, 0.14, 0.14)], [-0.32, Color(0.14, 0.48, 1.0)]]:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.36, 0.08, 0.20)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = info[1]
		bm.material = mat
		m.mesh = bm
		m.position = Vector3(info[0], roof_y, 0.12)
		m.visible = false
		add_child(m)

		var ol := OmniLight3D.new()
		ol.light_color = info[1]
		ol.light_energy = 3.8
		ol.omni_range = 12.0
		ol.position = Vector3(info[0], roof_y + 0.25, 0.12)
		ol.visible = false
		add_child(ol)

		if info[0] > 0:
			_police_bar_r = m
			_police_light_r = ol
		else:
			_police_bar_b = m
			_police_light_b = ol


func repair_full() -> void:
	hull_hp = 100.0
	_smoke_fx.emitting = false
	GameState.play_sfx("res://assets/audio/car_door.wav", -4.0, 1.5)
	GameState.toast.emit("VEHICLE REPAIRED — 100%")
	GameState.stats_changed.emit()


func enter_vehicle() -> void:
	is_driven = true
	is_traffic = false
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
	touch_steer = 0.0
	touch_gas = 0.0
	touch_brake = 0.0
	touch_drift = false
	if _engine_player.playing:
		_engine_player.stop()
	if _cockpit_root:
		_cockpit_root.visible = false
	if _visual_root:
		_visual_root.visible = true

	var p := GameState.foot_player as FootPlayer
	if p:
		var space := get_world_3d().direct_space_state
		var side_d := _bounds_sz.x * 0.5 + 1.15
		var offsets: Array[Vector3] = [
			global_transform.basis.x * side_d,
			-global_transform.basis.x * side_d,
			-global_transform.basis.z * (_bounds_sz.z * 0.5 + 1.4),
			Vector3(0, _bounds_sz.y + 0.8, 0),
		]
		var chosen: Vector3 = global_position + offsets[3]
		for off: Vector3 in offsets:
			var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.0, 0), global_position + off + Vector3(0, 1.0, 0), 1, [get_rid()])
			if space.intersect_ray(q).is_empty():
				var cand := global_position + off
				# Raycast straight down to exact ground surface!
				var gq := PhysicsRayQueryParameters3D.create(cand + Vector3(0, 1.8, 0), cand + Vector3(0, -3.0, 0), 1, [get_rid()])
				var ghit := space.intersect_ray(gq)
				if not ghit.is_empty():
					cand.y = (ghit["position"] as Vector3).y + 0.08
				chosen = cand
				break
		p.global_position = chosen
		p.set_yaw(rotation.y + PI)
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
	fp_cam.current = fp
	tp_cam.current = not fp
	if _cockpit_root:
		_cockpit_root.visible = fp
	if _visual_root:
		_visual_root.visible = true


func take_bullet_hit(hit_pos: Vector3) -> void:
	hull_hp = max(10.0, hull_hp - 6.0)
	GameState.spawn_fx_burst(hit_pos, Color(1.0, 0.78, 0.25))
	if is_police:
		GameState.add_wanted(1)
	if hull_hp < 52.0:
		_smoke_fx.emitting = true


func _physics_process(delta: float) -> void:
	var vel := linear_velocity
	speed_kmh = vel.length() * 3.6
	if _spawn_grace > 0.0:
		_spawn_grace -= delta
		_prev_vel = vel

	# Automatic headlights at dusk/night
	var night := GameState.is_night
	for hl in _headlights:
		hl.visible = night and (is_driven or is_traffic or is_police)
	for hb in _head_bulbs:
		hb.visible = night and not (is_driven and first_person)

	# Keep out of deep ocean bay / map edge
	if global_position.z < -100.5 and global_position.y < 1.2:
		linear_velocity.z = maxf(linear_velocity.z, 6.0)
	if absf(global_position.x) > 144.0 or global_position.z > 130.0:
		linear_velocity *= -0.35

	# Crash detection (skipped during spawn settle!)
	if _spawn_grace <= 0.0:
		var dv := (vel - _prev_vel).length()
		if dv > 9.5 and (is_driven or _prev_vel.length() > 8.0):
			var dmg := clampf((dv - 7.5) * 2.1, 4.0, 26.0)
			hull_hp = maxf(8.0, hull_hp - dmg)
			_shake_amt = minf(0.24, dv * 0.015)
			GameState.spawn_fx_burst(global_position + global_transform.basis.z * (_bounds_sz.z * 0.4) + Vector3(0, 0.7, 0), Color(1.0, 0.78, 0.28))
			if hull_hp < 52.0:
				_smoke_fx.emitting = true
			if is_driven:
				GameState.crashes += 1
				GameState.play_sfx("res://assets/audio/crash_impact.wav", -2.0, randf_range(0.88, 1.12))
				GameState.stats_changed.emit()
	_prev_vel = vel

	# Animate real CarConcept wheels (spin + steer)
	if not _cc_wheels.is_empty():
		var fwd_v := vel.dot(global_transform.basis.z)
		_cc_wheel_spin += (fwd_v / maxf(_wheel_rad, 0.2)) * delta
		for i in range(_cc_wheels.size()):
			var wn := _cc_wheels[i]
			if is_instance_valid(wn):
				if i < 2:
					wn.rotation = Vector3(_cc_wheel_spin, steering, 0.0)
				else:
					wn.rotation = Vector3(_cc_wheel_spin, 0.0, 0.0)

	# Police flashing strobes + 3D spatial siren
	if is_police:
		var chase := GameState.wanted_level > 0 and GameState.game_started
		_siren_t += delta * (12.0 if chase else 2.0)
		var flash := sin(_siren_t) > 0.0
		if _police_bar_r:
			_police_bar_r.visible = chase and flash
		if _police_bar_b:
			_police_bar_b.visible = chase and not flash
		if _police_light_r:
			_police_light_r.visible = chase and flash
		if _police_light_b:
			_police_light_b.visible = chase and not flash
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
	# Speed-sensitive steering (stable at 150 KM/H, snappy at low speed!)
	var max_ang := lerpf(0.48, 0.22, clampf(speed_kmh / 145.0, 0.0, 1.0))
	if vehicle_id == "truck":
		max_ang *= 0.82
	steering = lerp(steering, steer * max_ang, 7.5 * delta)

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

	for bb in _brake_bars:
		bb.visible = (brk > 0.05 or drift or GameState.is_night)

	for i in range(_wheels.size()):
		if i >= 2:
			_wheels[i].wheel_friction_slip = 1.25 if drift else (3.6 if vehicle_id in ["race", "concept"] else 3.2)
	if drift:
		brake = 12.0
	var smoking := (drift and speed_kmh > 14.0) or (lat_speed > 2.8 and speed_kmh > 20.0)
	_tire_smoke_l.emitting = smoking
	_tire_smoke_r.emitting = smoking

	if vehicle_id == "bike" and _visual_root:
		var target_lean := -steering * clampf(speed_kmh / 55.0, 0.0, 1.0) * 0.50
		_visual_root.rotation.z = lerp(_visual_root.rotation.z, target_lean, 8.0 * delta)

	if _steering_wheel:
		if _is_concept:
			_steering_wheel.rotation.y = lerp(_steering_wheel.rotation.y, steering * 2.1, 10.0 * delta)
		else:
			_steering_wheel.rotation.z = lerp(_steering_wheel.rotation.z, steering * 2.4, 10.0 * delta)

	if _engine_player.playing:
		# Simulated 5-speed transmission RPM curve for realistic gear-shift audio!
		var gear_mod := fmod(speed_kmh, 34.0) / 34.0
		var pitch := 0.72 + (speed_kmh / 180.0) * 0.65 + gear_mod * 0.55
		_engine_player.pitch_scale = clampf(pitch, 0.68, 2.2)

	if _shake_amt > 0.002:
		_shake_amt = maxf(0.0, _shake_amt - delta * 0.85)
		fp_cam.h_offset = randf_range(-_shake_amt, _shake_amt)
		fp_cam.v_offset = randf_range(-_shake_amt, _shake_amt)
	else:
		fp_cam.h_offset = 0.0
		fp_cam.v_offset = 0.0

	if not first_person:
		var anchor := global_position + Vector3(0, _bounds_sz.y * 0.85, 0)
		var back_d := _bounds_sz.z * 1.48 if vehicle_id != "bike" else 4.2
		var cam_h := clampf(_bounds_sz.y * 1.52, 2.05, 4.6)
		var desired := global_position - global_transform.basis.z * back_d + Vector3(0, cam_h, 0)
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(anchor, desired, 1, [get_rid()])
		var hit := space.intersect_ray(q)
		var cam_pos: Vector3 = desired if hit.is_empty() else (hit["position"] as Vector3).lerp(anchor, 0.14)
		tp_cam.global_position = tp_cam.global_position.lerp(cam_pos, 10.0 * delta)
		tp_cam.look_at(global_position + Vector3(0, _bounds_sz.y * 0.55, 0) + global_transform.basis.z * 2.0, Vector3.UP)

	if global_transform.basis.y.dot(Vector3.UP) < 0.25 and speed_kmh < 6.0:
		rotation.z = lerp_angle(rotation.z, 0.0, 4.0 * delta)
		rotation.x = lerp_angle(rotation.x, 0.0, 4.0 * delta)


func _drive_traffic_ai(delta: float) -> void:
	var stop_now := false
	var sig := GameState.signal_phase
	var pos := global_position
	var fwd := global_transform.basis.z
	if traffic_axis == "x":
		for ix in [-32.0, 32.0]:
			var dx: float = (ix - pos.x) * traffic_dir
			if dx > 6.5 and dx < 15.0 and sig != 2:
				stop_now = true
		if traffic_dir > 0 and pos.x > 132.0:
			global_position.x = -128.0
		elif traffic_dir < 0 and pos.x < -132.0:
			global_position.x = 128.0
	else:
		for iz in [-24.0, 36.0]:
			var dz: float = (iz - pos.z) * traffic_dir
			if dz > 6.5 and dz < 15.0 and sig != 0:
				stop_now = true
		if traffic_dir > 0 and pos.z > 120.0:
			global_position.z = -84.0
		elif traffic_dir < 0 and pos.z < -84.0:
			global_position.z = 120.0

	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.9, 0) + fwd * (_bounds_sz.z * 0.5 + 0.3), pos + Vector3(0, 0.9, 0) + fwd * 11.0, 1 | 2 | 4, [get_rid()])
	if not space.intersect_ray(q).is_empty():
		stop_now = true

	var target_yaw := (PI * 0.5 if traffic_dir > 0 else -PI * 0.5) if traffic_axis == "x" else (0.0 if traffic_dir > 0 else PI)
	var yaw_err := wrapf(target_yaw - rotation.y, -PI, PI)
	steering = lerp(steering, clampf(yaw_err * 1.4, -0.35, 0.35), 6.0 * delta)

	for bb in _brake_bars:
		bb.visible = stop_now or GameState.is_night
	if stop_now:
		engine_force = 0.0
		brake = 28.0
	elif speed_kmh < 42.0:
		engine_force = max_engine_force * 0.58
		brake = 0.0
	else:
		engine_force = 0.0
		brake = 2.0


func _drive_police_ai(delta: float) -> void:
	var target := GameState.get_active_pos()
	var to_t := target - global_position
	to_t.y = 0
	var dist := to_t.length()
	if dist < 5.5:
		engine_force = 0.0
		brake = 20.0
		return
	var local_dir := global_transform.basis.inverse() * to_t.normalized()
	var steer_val := clampf(atan2(local_dir.x, local_dir.z) * 1.4, -0.46, 0.46)

	# Whisker obstacle avoidance so police cruisers steer AROUND skyscrapers instead of ramming walls!
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 1.0, 0)
	var fwd := global_transform.basis.z
	var q_f := PhysicsRayQueryParameters3D.create(origin + fwd * 2.4, origin + fwd * 10.0, 1, [get_rid()])
	if not space.intersect_ray(q_f).is_empty():
		var ql := PhysicsRayQueryParameters3D.create(origin, origin + fwd.rotated(Vector3.UP, 0.65) * 9.0, 1, [get_rid()])
		var qr := PhysicsRayQueryParameters3D.create(origin, origin + fwd.rotated(Vector3.UP, -0.65) * 9.0, 1, [get_rid()])
		if space.intersect_ray(ql).is_empty():
			steer_val = 0.46
		elif space.intersect_ray(qr).is_empty():
			steer_val = -0.46

	steering = lerp(steering, steer_val, 5.0 * delta)
	engine_force = max_engine_force * 0.82 if speed_kmh < 98.0 else 0.0
	brake = 0.0
	if speed_kmh < 2.0:
		_stuck_timer += delta
		if _stuck_timer > 2.2:
			_stuck_timer = 0.0
			linear_velocity = -global_transform.basis.z * 6.0
	else:
		_stuck_timer = 0.0
