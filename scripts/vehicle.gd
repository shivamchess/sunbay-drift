class_name DrivableVehicle
extends VehicleBody3D

@export var vehicle_id: String = "sports"  # "sports", "race", "suv", "truck", "bike", "police"
@export var display_name: String = "SPORTS COUPE"
@export var model_path: String = "res://assets/models/cars/sedan-sports.glb"
@export var model_scale: float = 1.42
@export var max_engine_force: float = 340.0
@export var max_brake_force: float = 42.0
@export var max_speed_kmh: float = 135.0
@export var is_police: bool = false
@export var police_patrol_pts: Array[Vector3] = []

var is_driven: bool = false
var first_person: bool = true  # Default FP cockpit per request!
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
var _smoke_fx: CPUParticles3D
var _spark_fx: CPUParticles3D
var _police_bar_r: MeshInstance3D
var _police_bar_b: MeshInstance3D
var _siren_t: float = 0.0
var _patrol_idx: int = 0
var _steer_input: float = 0.0
var _throttle_input: float = 0.0
var _brake_input: float = 0.0
var _handbrake_input: bool = false
var _stuck_timer: float = 0.0
var _spawn_xf: Transform3D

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
	_spawn_xf = global_transform

	# Tuned real mass & lowered center of mass so vehicles handle crisply with ZERO crazy flips!
	match vehicle_id:
		"truck":
			mass = 240.0
			max_engine_force = 520.0
			max_speed_kmh = 98.0
		"suv":
			mass = 155.0
			max_engine_force = 390.0
			max_speed_kmh = 118.0
		"race":
			mass = 115.0
			max_engine_force = 430.0
			max_speed_kmh = 162.0
		"bike":
			mass = 78.0
			max_engine_force = 290.0
			max_speed_kmh = 150.0
		"police":
			mass = 140.0
			max_engine_force = 420.0
			max_speed_kmh = 140.0
		_:
			mass = 122.0
			max_engine_force = 360.0
			max_speed_kmh = 138.0

	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.22, 0)
	linear_damp = 0.14
	angular_damp = 1.65

	_build_chassis_and_wheels()
	_build_cameras_and_cockpit()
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
		col.position = Vector3(0, 0.72, 0)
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
		_fix_culling(model)
		_visual_root.add_child(model)

	# Wheel specs (vehicle forward in Godot is +Z for Kenney Car Kit!)
	var w_x := 0.92 if vehicle_id != "truck" else 1.14
	var w_z_f := 1.16 if vehicle_id != "truck" else 1.48
	var w_z_b := -1.16 if vehicle_id != "truck" else -1.52
	var w_rad := 0.42 if vehicle_id != "truck" else 0.50
	if vehicle_id == "bike":
		w_x = 0.62  # invisible wide track keeps bike silky-smooth upright while model leans!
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

		# Reparent Kenney wheel mesh onto VehicleWheel3D so it actually spins & steers!
		if model and vehicle_id != "bike":
			var wm := _find_node(model, s[0])
			if wm:
				var keep_scale := wm.scale
				wm.get_parent().remove_child(wm)
				wm.position = Vector3.ZERO
				wm.rotation = Vector3.ZERO
				wm.scale = keep_scale * model_scale
				vw.add_child(wm)


func _fix_culling(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for si in range(mi.mesh.get_surface_count()):
				var m := mi.mesh.surface_get_material(si)
				if m is StandardMaterial3D:
					var dup := m.duplicate() as StandardMaterial3D
					dup.cull_mode = BaseMaterial3D.CULL_DISABLED
					dup.roughness = 0.36  # Glossy sunlit car paint!
					mi.set_surface_override_material(si, dup)
	for c in node.get_children():
		_fix_culling(c)


func _find_node(root: Node, target_name: String) -> Node3D:
	if root.name.to_lower() == target_name.to_lower() and root is Node3D:
		return root
	for c in root.get_children():
		var r := _find_node(c, target_name)
		if r:
			return r
	return null


func _build_cameras_and_cockpit() -> void:
	# First-Person Camera (looking forward +Z in Godot VehicleBody3D!)
	fp_cam = Camera3D.new()
	fp_cam.fov = 72.0
	fp_cam.near = 0.05
	fp_cam.far = 260.0
	if vehicle_id == "truck":
		fp_cam.position = Vector3(0.45, 2.02, 0.72)
	elif vehicle_id == "bike":
		fp_cam.position = Vector3(0.0, 1.38, -0.05)
	elif vehicle_id == "race":
		fp_cam.position = Vector3(0.32, 1.06, 0.08)
	else:
		fp_cam.position = Vector3(0.32, 1.28, 0.14)
	fp_cam.rotation_degrees = Vector3(-4, 180, 0)  # Camera3D looks -Z, flip 180 to look +Z forward!
	add_child(fp_cam)

	# Mount real Blender 3D cockpit dash & turning steering wheel to FP camera for cars/trucks!
	if vehicle_id != "bike":
		_cockpit_root = Node3D.new()
		_cockpit_root.visible = false
		fp_cam.add_child(_cockpit_root)
		var dash_ps := load("res://assets/models/custom/car_cockpit.glb") as PackedScene
		if dash_ps:
			var dash := dash_ps.instantiate() as Node3D
			dash.position = Vector3(0, -0.10, -0.06)
			_cockpit_root.add_child(dash)
		var sw_ps := load("res://assets/models/custom/steering_wheel.glb") as PackedScene
		if sw_ps:
			_steering_wheel = sw_ps.instantiate() as Node3D
			_steering_wheel.position = Vector3(-0.34, -0.25, -0.56)
			_steering_wheel.scale = Vector3.ONE * 0.84
			_steering_wheel.rotation_degrees = Vector3(-16, 0, 0)
			_cockpit_root.add_child(_steering_wheel)

	# Third-person chase camera
	tp_cam = Camera3D.new()
	tp_cam.fov = 65.0
	tp_cam.far = 280.0
	tp_cam.position = Vector3(0, 3.4 if vehicle_id == "truck" else 2.6, -6.8 if vehicle_id != "bike" else -4.2)
	add_child(tp_cam)
	tp_cam.look_at_from_position(tp_cam.position, Vector3(0, 1.1, 2.0), Vector3.UP)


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

	# Impact sparks
	_spark_fx = CPUParticles3D.new()
	_spark_fx.emitting = false
	_spark_fx.one_shot = true
	_spark_fx.explosiveness = 0.92
	_spark_fx.amount = 18
	_spark_fx.lifetime = 0.45
	_spark_fx.position = Vector3(0, 0.7, 1.6)
	_spark_fx.spread = 80.0
	_spark_fx.initial_velocity_min = 4.0
	_spark_fx.initial_velocity_max = 10.0
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1.0, 0.78, 0.25)
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var sq := QuadMesh.new()
	sq.size = Vector2(0.11, 0.11)
	sq.material = sm
	_spark_fx.mesh = sq
	add_child(_spark_fx)

	# Hood smoke when damaged (< 55% HP)
	_smoke_fx = CPUParticles3D.new()
	_smoke_fx.emitting = false
	_smoke_fx.amount = 14
	_smoke_fx.lifetime = 1.2
	_smoke_fx.position = Vector3(0, 1.1, 1.35)
	_smoke_fx.direction = Vector3(0, 1, -0.3)
	_smoke_fx.spread = 28.0
	_smoke_fx.initial_velocity_min = 1.2
	_smoke_fx.initial_velocity_max = 2.4
	_smoke_fx.gravity = Vector3(0, 0.6, 0)
	var smk := StandardMaterial3D.new()
	smk.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smk.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smk.albedo_color = Color(0.28, 0.29, 0.31, 0.48)
	smk.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var smq := QuadMesh.new()
	smq.size = Vector2(0.65, 0.65)
	smq.material = smk
	_smoke_fx.mesh = smq
	add_child(_smoke_fx)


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


func enter_vehicle() -> void:
	is_driven = true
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
	var p := GameState.foot_player
	if p:
		p.global_position = global_position + global_transform.basis.x * 2.1 + Vector3(0, 0.45, 0)
		p.set_active(true)
	GameState.active_vehicle = null
	GameState.play_sfx("res://assets/audio/car_door.wav", -4.0, 0.9)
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
		if _visual_root and vehicle_id != "bike":
			_visual_root.visible = false  # Avoid chassis blocking windshield view!
	else:
		fp_cam.current = false
		tp_cam.current = true
		if _cockpit_root:
			_cockpit_root.visible = false
		if _visual_root:
			_visual_root.visible = true


func take_bullet_hit(hit_pos: Vector3) -> void:
	hull_hp = max(10.0, hull_hp - 6.0)
	_spark_fx.global_position = hit_pos
	_spark_fx.restart()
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
			_fix_culling(m)
			rb.add_child(m)
		GameState.world_root.add_child(rb)
		rb.global_position = global_position + global_transform.basis.z * 1.6 + Vector3(randf_range(-0.6, 0.6), 1.0, randf_range(-0.6, 0.6))
		rb.linear_velocity = Vector3(randf_range(-6, 6), randf_range(3.5, 7.5), randf_range(-6, 6))
		rb.angular_velocity = Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5))
		get_tree().create_timer(12.0).timeout.connect(func() -> void:
			if is_instance_valid(rb):
				rb.queue_free()
		)


func _physics_process(delta: float) -> void:
	var vel := linear_velocity
	speed_kmh = vel.length() * 3.6

	# Keep vehicles inside Sunbay coastal world + out of deep bay water
	if global_position.z < -100.0 and global_position.y < 1.2:
		# Soft rescue bounce back toward beach edge
		linear_velocity.z = max(linear_velocity.z, 8.0)
	if abs(global_position.x) > 152.0 or global_position.z > 136.0:
		linear_velocity *= -0.45

	# Detect real crash impulse!
	var dv := (vel - _prev_vel).length()
	if dv > 7.8 and (is_driven or _prev_vel.length() > 7.0):
		var dmg := clampf((dv - 6.0) * 2.2, 4.0, 26.0)
		hull_hp = max(8.0, hull_hp - dmg)
		_shake_amt = min(0.28, dv * 0.018)
		_spark_fx.restart()
		_spawn_crash_debris(dv)
		if hull_hp < 52.0:
			_smoke_fx.emitting = true
		if is_driven:
			GameState.crashes += 1
			GameState.play_sfx("res://assets/audio/crash_impact.wav", -2.0, randf_range(0.85, 1.15))
			GameState.stats_changed.emit()
	_prev_vel = vel

	# Police lightbar flash
	if is_police:
		_siren_t += delta * (10.0 if GameState.wanted_level > 0 else 2.2)
		var flash := sin(_siren_t) > 0.0
		if _police_bar_r:
			_police_bar_r.visible = flash or GameState.wanted_level == 0
		if _police_bar_b:
			_police_bar_b.visible = (not flash) or GameState.wanted_level == 0

	if is_driven:
		_drive_player(delta)
	elif is_police and GameState.wanted_level > 0 and GameState.game_started:
		_drive_police_ai(delta)
	else:
		engine_force = 0.0
		brake = 10.0
		steering = lerp(steering, 0.0, 6.0 * delta)


func _drive_player(delta: float) -> void:
	# Combine mobile touch pedals + keyboard WASD / arrows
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

	# Drift handbrake lowers rear grip slightly!
	for i in range(_wheels.size()):
		if i >= 2:
			_wheels[i].wheel_friction_slip = 1.35 if drift else (3.2 if vehicle_id != "race" else 3.6)
	if drift:
		brake = 14.0

	# Bike lean tilt animation!
	if vehicle_id == "bike" and _visual_root:
		var target_lean := -steering * clampf(speed_kmh / 55.0, 0.0, 1.0) * 0.52
		_visual_root.rotation.z = lerp(_visual_root.rotation.z, target_lean, 8.0 * delta)

	# Steering wheel physical turn in cockpit!
	if _steering_wheel:
		_steering_wheel.rotation.z = lerp(_steering_wheel.rotation.z, -steering * 2.4, 9.0 * delta)

	# Engine pitch modulation
	if _engine_player.playing:
		_engine_player.pitch_scale = clampf(0.75 + speed_kmh / 92.0, 0.75, 2.35)

	# Camera shake decay + dynamic chase camera tracking
	if _shake_amt > 0.002:
		_shake_amt = max(0.0, _shake_amt - delta * 0.85)
		fp_cam.h_offset = randf_range(-_shake_amt, _shake_amt)
		fp_cam.v_offset = randf_range(-_shake_amt, _shake_amt)
	else:
		fp_cam.h_offset = 0.0
		fp_cam.v_offset = 0.0

	if not first_person:
		var target_pos := global_position - global_transform.basis.z * (7.2 if vehicle_id != "bike" else 4.6) + Vector3(0, 3.2 if vehicle_id == "truck" else 2.5, 0)
		tp_cam.global_position = tp_cam.global_position.lerp(target_pos, 9.0 * delta)
		tp_cam.look_at(global_position + Vector3(0, 1.2, 0), Vector3.UP)

	# Auto-upright if somehow flipped upside down
	if global_transform.basis.y.dot(Vector3.UP) < 0.25 and speed_kmh < 6.0:
		rotation.z = lerp_angle(rotation.z, 0.0, 4.0 * delta)
		rotation.x = lerp_angle(rotation.x, 0.0, 4.0 * delta)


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
	engine_force = max_engine_force * 0.78 if speed_kmh < 92.0 else 0.0
	brake = 0.0
	if speed_kmh < 2.0:
		_stuck_timer += delta
		if _stuck_timer > 2.2:
			_stuck_timer = 0.0
			linear_velocity = -global_transform.basis.z * 5.0
	else:
		_stuck_timer = 0.0
