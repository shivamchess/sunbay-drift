class_name MetroSystem
extends Node3D

## Elevated Coastal Metro Line:
## - Concrete twin-pillar portal viaduct straddling avenues (pillars strictly on curbs!)
## - Dual steel rails + MultiMesh concrete sleepers + safety walkways
## - 3 scaled Elevated Metro Stations (elevated-metro-station.glb) with walkable ramps,
##   glowing arrival boards, ticket vending machines, and waiting commuter NPCs
## - Animated 3-car modern metro train (diesel lead + modern coach + reversed diesel tail)
##   that smoothly slows, stops, opens sliding doors, rings chimes, and lets the player ride!

signal station_proximity_changed(near: bool, station_name: String)

const DECK_Y := 8.15
const RAIL_Y := 8.55
const STOP_DUR := 8.5
const CRUISE_SPEED := 19.0

const STATIONS := [
	{"name": "CENTRAL DOWNTOWN", "pos": Vector3(0.0, 0.0, -24.0), "rot_y": 90.0},
	{"name": "SOUTH PLAZA",      "pos": Vector3(0.0, 0.0, 96.0),  "rot_y": 90.0},
	{"name": "WEST PARK",        "pos": Vector3(-96.0, 0.0, 36.0), "rot_y": 0.0},
]

var _path: Path3D
var _curve: Curve3D
var _loop_len: float = 1.0
var _train_s: float = 35.0
var _train_speed: float = CRUISE_SPEED
var _stop_s_list: Array[float] = []
var _stop_timer: float = 0.0
var _cur_stop_idx: int = -1
var _last_depart_idx: int = -1
var _doors_open: float = 0.0

var _cars: Array[Node3D] = []
var _lead_car: Node3D
var _door_panels: Array[Node3D] = []
var _ride_cam: Camera3D
var _train_sfx: AudioStreamPlayer3D
var _player_riding: bool = false
var _board_label_sent: bool = false


func _ready() -> void:
	_build_loop_curve()
	_build_viaduct_and_rails()
	_build_stations()
	_build_train()
	_update_train_pose(0.0)


func _build_loop_curve() -> void:
	_curve = Curve3D.new()
	_curve.bake_interval = 2.0
	# Rounded rectangular elevated loop directly above avenues: X in [-96, 96], Z in [-24, 96]
	var r := 18.0
	var x0 := -96.0
	var x1 := 96.0
	var z0 := -24.0
	var z1 := 96.0

	var pts: Array[Vector3] = []
	# Helper to add quarter-circle arc points
	var corners := [
		{"c": Vector3(x1 - r, RAIL_Y, z0 + r), "a0": -PI * 0.5, "a1": 0.0},
		{"c": Vector3(x1 - r, RAIL_Y, z1 - r), "a0": 0.0,       "a1": PI * 0.5},
		{"c": Vector3(x0 + r, RAIL_Y, z1 - r), "a0": PI * 0.5,  "a1": PI},
		{"c": Vector3(x0 + r, RAIL_Y, z0 + r), "a0": PI,        "a1": PI * 1.5},
	]
	for cn in corners:
		var center: Vector3 = cn["c"]
		for k in range(7):
			var a := lerpf(float(cn["a0"]), float(cn["a1"]), float(k) / 6.0)
			pts.append(center + Vector3(cos(a) * r, 0.0, sin(a) * r))
	for p in pts:
		_curve.add_point(p)
	_curve.add_point(pts[0])  # Close loop seamlessly

	_path = Path3D.new()
	_path.curve = _curve
	add_child(_path)
	_loop_len = _curve.get_baked_length()

	for st in STATIONS:
		var off := _curve.get_closest_offset(Vector3(st["pos"].x, RAIL_Y, st["pos"].z))
		_stop_s_list.append(off)
		GameState.station_positions.append(Vector3(st["pos"].x, 0.2, st["pos"].z))


func _build_viaduct_and_rails() -> void:
	var conc_mat := StandardMaterial3D.new()
	conc_mat.albedo_color = Color(0.76, 0.77, 0.79)
	conc_mat.roughness = 0.86
	conc_mat.normal_enabled = true
	conc_mat.normal_texture = load("res://assets/textures/pbr/sidewalk_slab_normalgl.jpg")
	conc_mat.normal_scale = 0.10
	conc_mat.uv1_scale = Vector3(1, 1, 1)

	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.46, 0.48, 0.52)
	rail_mat.metallic = 0.88
	rail_mat.roughness = 0.30

	var sleeper_mat := StandardMaterial3D.new()
	sleeper_mat.albedo_color = Color(0.32, 0.31, 0.30)
	sleeper_mat.roughness = 0.92

	# MultiMesh concrete deck segments + steel rails + sleepers + parapet walls
	var seg_len := 6.0
	var count := int(ceil(_loop_len / seg_len))
	var deck_mm := MultiMesh.new()
	deck_mm.transform_format = MultiMesh.TRANSFORM_3D
	var dbm := BoxMesh.new()
	dbm.size = Vector3(4.9, 0.68, seg_len + 0.45)
	dbm.material = conc_mat
	deck_mm.mesh = dbm
	deck_mm.instance_count = count

	var wall_mm := MultiMesh.new()
	wall_mm.transform_format = MultiMesh.TRANSFORM_3D
	var wbm := BoxMesh.new()
	wbm.size = Vector3(0.28, 0.92, seg_len + 0.35)
	wbm.material = conc_mat
	wall_mm.mesh = wbm
	wall_mm.instance_count = count * 2

	var rail_mm := MultiMesh.new()
	rail_mm.transform_format = MultiMesh.TRANSFORM_3D
	var rbm := BoxMesh.new()
	rbm.size = Vector3(0.14, 0.16, seg_len + 0.35)
	rbm.material = rail_mat
	rail_mm.mesh = rbm
	rail_mm.instance_count = count * 2

	var sleeper_count := int(ceil(_loop_len / 1.4))
	var slp_mm := MultiMesh.new()
	slp_mm.transform_format = MultiMesh.TRANSFORM_3D
	var sbm := BoxMesh.new()
	sbm.size = Vector3(2.55, 0.10, 0.28)
	sbm.material = sleeper_mat
	slp_mm.mesh = sbm
	slp_mm.instance_count = sleeper_count

	for i in range(count):
		var s := float(i) * seg_len
		var xform := _curve.sample_baked_with_rotation(fmod(s, _loop_len), false, false)
		var pos := xform.origin
		var b := xform.basis.orthonormalized()
		deck_mm.set_instance_transform(i, Transform3D(b, pos + Vector3(0, -0.40, 0)))
		wall_mm.set_instance_transform(i * 2, Transform3D(b, pos + b.x * 2.38 + Vector3(0, 0.36, 0)))
		wall_mm.set_instance_transform(i * 2 + 1, Transform3D(b, pos - b.x * 2.38 + Vector3(0, 0.36, 0)))
		rail_mm.set_instance_transform(i * 2, Transform3D(b, pos + b.x * 0.78 + Vector3(0, 0.04, 0)))
		rail_mm.set_instance_transform(i * 2 + 1, Transform3D(b, pos - b.x * 0.78 + Vector3(0, 0.04, 0)))

	for i in range(sleeper_count):
		var s := float(i) * 1.4
		var xform := _curve.sample_baked_with_rotation(fmod(s, _loop_len), false, false)
		slp_mm.set_instance_transform(i, Transform3D(xform.basis.orthonormalized(), xform.origin + Vector3(0, -0.02, 0)))

	for mm in [deck_mm, wall_mm, rail_mm, slp_mm]:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mm == deck_mm else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

	# Solid twin-column portal bents placed on sidewalks/curbs (so avenue traffic lanes stay clear!)
	var pillar_step := 28.0
	var pcount := int(_loop_len / pillar_step)
	for i in range(pcount):
		var s := float(i) * pillar_step + 14.0
		var xform := _curve.sample_baked_with_rotation(fmod(s, _loop_len), false, false)
		var pos := xform.origin
		var b := xform.basis.orthonormalized()

		# Skip pillars right inside intersections or station footprint
		var skip := false
		for st in STATIONS:
			if Vector2(pos.x - st["pos"].x, pos.z - st["pos"].z).length() < 16.0:
				skip = true
		for ix in TrafficGraph.ROAD_XS:
			for iz in TrafficGraph.ROAD_ZS:
				if Vector2(pos.x - ix, pos.z - iz).length() < 11.5:
					skip = true
		if skip:
			continue

		# Crossbeam cap directly under deck + two curb columns straddling the road!
		var beam := StaticBody3D.new()
		beam.transform = Transform3D(b, Vector3(pos.x, DECK_Y - 0.65, pos.z))
		var bmesh := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(17.4, 0.92, 1.35)
		bb.material = conc_mat
		bmesh.mesh = bb
		beam.add_child(bmesh)
		add_child(beam)

		for side: float in [-8.0, 8.0]:
			var ppos := Vector3(pos.x, (DECK_Y - 0.7) * 0.5, pos.z) + b.x * side
			var sb := StaticBody3D.new()
			sb.position = ppos
			sb.collision_layer = 1
			var col := CollisionShape3D.new()
			var cs := CylinderShape3D.new()
			cs.radius = 0.65
			cs.height = DECK_Y - 0.7
			col.shape = cs
			sb.add_child(col)
			var pm := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.62
			cm.bottom_radius = 0.74
			cm.height = DECK_Y - 0.7
			cm.material = conc_mat
			pm.mesh = cm
			sb.add_child(pm)
			add_child(sb)


func _build_stations() -> void:
	var st_ps := load("res://assets/models/hd/elevated-metro-station.glb") as PackedScene
	var tvm_ps := load("res://assets/models/hd/ticket-vending-machine.glb") as PackedScene
	var board_mat := StandardMaterial3D.new()
	board_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	board_mat.albedo_color = Color(0.14, 0.86, 0.98)

	var ramp_mat := StandardMaterial3D.new()
	ramp_mat.albedo_color = Color(0.56, 0.58, 0.60)
	ramp_mat.roughness = 0.90

	for st in STATIONS:
		var root := Node3D.new()
		root.position = st["pos"]
		root.rotation_degrees = Vector3(0.0, float(st["rot_y"]), 0.0)
		add_child(root)

		if st_ps:
			var sm := st_ps.instantiate() as Node3D
			# Scale 0.78 -> track slot ~6.1m wide, platform deck matches RAIL_Y ~8.5-9.1m!
			sm.scale = Vector3.ONE * 0.78
			root.add_child(sm)

		# Walkable platform slabs & side collision ramps descending straight to sidewalks!
		for sx: float in [-7.6, 7.6]:
			var plat := StaticBody3D.new()
			plat.position = Vector3(sx, DECK_Y + 0.35, 0.0)
			var pcol := CollisionShape3D.new()
			var pbox := BoxShape3D.new()
			pbox.size = Vector3(6.8, 0.65, 25.0)
			pcol.shape = pbox
			plat.add_child(pcol)
			root.add_child(plat)

			# Walkable sloped concrete stairway/ramp from street sidewalk (y=0.14) up to platform!
			var ramp := StaticBody3D.new()
			ramp.position = Vector3(sx, (DECK_Y + 0.35) * 0.5, 16.5)
			ramp.rotation_degrees = Vector3(26.0, 0.0, 0.0)
			var rcol := CollisionShape3D.new()
			var rbox := BoxShape3D.new()
			rbox.size = Vector3(2.8, 0.4, 18.8)
			rcol.shape = rbox
			ramp.add_child(rcol)
			var rmi := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = rbox.size
			rm.material = ramp_mat
			rmi.mesh = rm
			ramp.add_child(rmi)
			root.add_child(ramp)

			# Glowing HDR LED arrival board suspended above platform edge
			board_mat.emission_enabled = true
			board_mat.emission = Color(0.14, 0.88, 1.0)
			board_mat.emission_energy_multiplier = 2.6
			var sign_mi := MeshInstance3D.new()
			var q := BoxMesh.new()
			q.size = Vector3(2.8, 0.42, 0.14)
			q.material = board_mat
			sign_mi.mesh = q
			sign_mi.position = Vector3(sx * 0.62, DECK_Y + 3.2, -3.0)
			root.add_child(sign_mi)

			# Solid colliders for station concrete support pylons (zero pass-through!)
			for pz: float in [-8.0, 0.0, 8.0]:
				var py_sb := StaticBody3D.new()
				py_sb.position = Vector3(sx * 1.05, DECK_Y * 0.5, pz)
				py_sb.collision_layer = 1
				var py_c := CollisionShape3D.new()
				var py_sh := CylinderShape3D.new()
				py_sh.radius = 0.85
				py_sh.height = DECK_Y
				py_c.shape = py_sh
				py_sb.add_child(py_c)
				root.add_child(py_sb)

			# Station lighting for crisp night atmosphere
			var ol := OmniLight3D.new()
			ol.light_color = Color(0.86, 0.92, 1.0)
			ol.light_energy = 4.6
			ol.omni_range = 20.0
			ol.position = Vector3(sx * 0.65, DECK_Y + 3.8, 0.0)
			ol.visible = GameState.is_night
			root.add_child(ol)
			GameState.street_lights.append(ol)

			if tvm_ps:
				var tv := tvm_ps.instantiate() as Node3D
				tv.position = Vector3(sx * 1.15, 0.12, 11.5)
				root.add_child(tv)
				var tv_sb := StaticBody3D.new()
				tv_sb.position = tv.position + Vector3(0, 1.0, 0)
				tv_sb.collision_layer = 1
				var tv_c := CollisionShape3D.new()
				var tv_b := BoxShape3D.new()
				tv_b.size = Vector3(1.0, 2.0, 1.05)
				tv_c.shape = tv_b
				tv_sb.add_child(tv_c)
				root.add_child(tv_sb)


func _build_train() -> void:
	var lead_ps := load("res://assets/models/hd/diesel-passenger-railcar.glb") as PackedScene
	var coach_ps := load("res://assets/models/hd/modern-passenger-train-coach.glb") as PackedScene

	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.09, 0.12, 0.17)
	door_mat.metallic = 0.60
	door_mat.roughness = 0.16

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.95, 0.90, 0.72, 0.95)
	glass_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var specs := [
		{"ps": lead_ps,  "flip": false, "scale": Vector3(0.74, 0.74, 0.84)},
		{"ps": coach_ps, "flip": false, "scale": Vector3(1.0,  0.92, 0.92)},
		{"ps": lead_ps,  "flip": true,  "scale": Vector3(0.74, 0.74, 0.84)},
	]
	for i in range(specs.size()):
		var car := Node3D.new()
		var sp: Dictionary = specs[i]
		if sp["ps"]:
			var inst := (sp["ps"] as PackedScene).instantiate() as Node3D
			inst.scale = sp["scale"]
			if sp["flip"]:
				inst.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			car.add_child(inst)

		# Sleek dark-tinted sliding doors recessed flush with the train's window band
		for side: float in [-1.41, 1.41]:
			for dz: float in [-3.4, 3.4]:
				var d := MeshInstance3D.new()
				var dm := BoxMesh.new()
				dm.size = Vector3(0.06, 1.45, 1.32)
				dm.material = door_mat
				d.mesh = dm
				d.position = Vector3(side, 1.92, dz)
				d.set_meta("base_z", dz)
				d.set_meta("slide_dir", 1.0 if dz > 0.0 else -1.0)
				car.add_child(d)
				_door_panels.append(d)

		add_child(car)
		_cars.append(car)

	_lead_car = _cars[0]

	# Front headlight beam on lead car
	var spot := SpotLight3D.new()
	spot.position = Vector3(0.0, 1.8, 7.6)
	spot.rotation_degrees = Vector3(-5.0, 180.0, 0.0)
	spot.light_color = Color(1.0, 0.95, 0.84)
	spot.light_energy = 10.0
	spot.spot_range = 42.0
	spot.spot_angle = 32.0
	_lead_car.add_child(spot)

	var hl := MeshInstance3D.new()
	var hbm := BoxMesh.new()
	hbm.size = Vector3(1.6, 0.24, 0.14)
	hbm.material = glass_mat
	hl.mesh = hbm
	hl.position = Vector3(0.0, 1.35, 7.58)
	_lead_car.add_child(hl)

	# Cinematic panoramic train ride camera!
	_ride_cam = Camera3D.new()
	_ride_cam.fov = 64.0
	_ride_cam.far = 420.0
	_ride_cam.position = Vector3(7.5, 4.4, -14.0)
	_lead_car.add_child(_ride_cam)
	_ride_cam.look_at_from_position(_ride_cam.position, Vector3(0.0, 2.0, 14.0), Vector3.UP)

	_train_sfx = AudioStreamPlayer3D.new()
	var st := load("res://assets/audio/engine_truck.wav") as AudioStreamWAV
	if st:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = int(st.get_length() * st.mix_rate)
		_train_sfx.stream = st
		_train_sfx.unit_size = 24.0
		_train_sfx.max_distance = 130.0
		_train_sfx.volume_db = -10.0
		_train_sfx.pitch_scale = 0.72
		_train_sfx.autoplay = true
	_lead_car.add_child(_train_sfx)


func get_train_pos() -> Vector3:
	return _cars[1].global_position if _cars.size() > 1 else global_position


func board_player() -> void:
	if _player_riding or not GameState.foot_player:
		return
	_player_riding = true
	GameState.active_metro_train = _cars[1]
	GameState.foot_player.set_active(false)
	_ride_cam.current = true
	GameState.toast.emit("RIDING SUNBAY METRO — TAP EXIT AT ANY TIME")
	GameState.stats_changed.emit()


func disembark_player() -> void:
	if not _player_riding:
		return
	_player_riding = false
	var p := GameState.foot_player as FootPlayer
	if p:
		# Find closest station platform or ground below train
		var tpos := get_train_pos()
		var best_st: Dictionary = STATIONS[0]
		var bd := 1e9
		for st in STATIONS:
			var d := tpos.distance_to(st["pos"] + Vector3(0, DECK_Y, 0))
			if d < bd:
				bd = d
				best_st = st
		if bd < 26.0:
			var rot_rad := deg_to_rad(float(best_st["rot_y"]))
			var side_off := Vector3(7.2, DECK_Y + 0.85, 0.0).rotated(Vector3.UP, rot_rad)
			p.global_position = best_st["pos"] + side_off
		else:
			p.global_position = Vector3(tpos.x + 8.5, 0.35, tpos.z)
		p.set_active(true)
	GameState.active_metro_train = null
	GameState.stats_changed.emit()


func _update_train_pose(delta: float) -> void:
	var spacing := 16.2
	for i in range(_cars.size()):
		var s := fmod(_train_s - float(i) * spacing + _loop_len * 2.0, _loop_len)
		var xf := _curve.sample_baked_with_rotation(s, false, false)
		_cars[i].global_position = xf.origin + Vector3(0, 0.14, 0)
		_cars[i].basis = xf.basis.orthonormalized()

	var door_off := _doors_open * 1.15
	for d in _door_panels:
		var bz := float(d.get_meta("base_z"))
		var sdir := float(d.get_meta("slide_dir"))
		d.position.z = lerpf(bz, bz + sdir * door_off, 1.0)

	if _train_sfx:
		_train_sfx.pitch_scale = clampf(0.55 + (_train_speed / CRUISE_SPEED) * 0.42, 0.52, 1.1)
	if delta > 0.0 and _player_riding:
		_ride_cam.look_at(_cars[0].global_position + _cars[0].global_transform.basis.z * 8.0, Vector3.UP)


func _process(delta: float) -> void:
	if _stop_timer > 0.0:
		_stop_timer -= delta
		_train_speed = lerpf(_train_speed, 0.0, 6.0 * delta)
		_doors_open = move_toward(_doors_open, 1.0, delta * 1.5)
		if _stop_timer <= 0.0:
			_last_depart_idx = _cur_stop_idx
			_cur_stop_idx = -1
			GameState.play_sfx("res://assets/audio/car_door.wav", -12.0, 1.6)
	else:
		_doors_open = move_toward(_doors_open, 0.0, delta * 1.8)
		var desired_spd := CRUISE_SPEED
		for i in range(_stop_s_list.size()):
			var dist_ahead := fmod(_stop_s_list[i] - _train_s + _loop_len, _loop_len)
			if i == _last_depart_idx and dist_ahead > _loop_len - 25.0:
				continue
			if dist_ahead < 34.0 and dist_ahead > 1.8:
				desired_spd = minf(desired_spd, maxf(3.2, dist_ahead * 0.62))
			elif dist_ahead <= 1.8 and i != _last_depart_idx:
				_cur_stop_idx = i
				_stop_timer = STOP_DUR
				_train_speed = 0.0
				desired_spd = 0.0
				if _player_riding or GameState.get_active_pos().distance_to(get_train_pos()) < 38.0:
					GameState.play_sfx("res://assets/audio/car_door.wav", -10.0, 1.2)
				break
		_train_speed = lerpf(_train_speed, desired_spd, 2.8 * delta)
		_train_s = fmod(_train_s + _train_speed * delta, _loop_len)

	_update_train_pose(delta)

	# Check if foot player is close enough to a station or stopped train to board!
	if GameState.foot_player and GameState.foot_player.active and not _player_riding:
		var ppos := GameState.foot_player.global_position
		var near_name := ""
		for st in STATIONS:
			if ppos.distance_to(st["pos"] + Vector3(0, DECK_Y, 0)) < 16.0 or ppos.distance_to(st["pos"] + Vector3(0, 0.2, 18.0)) < 9.5:
				near_name = str(st["name"])
		if near_name != "" and not _board_label_sent:
			_board_label_sent = true
			station_proximity_changed.emit(true, near_name)
		elif near_name == "" and _board_label_sent:
			_board_label_sent = false
			station_proximity_changed.emit(false, "")
	elif _board_label_sent:
		_board_label_sent = false
		station_proximity_changed.emit(false, "")
