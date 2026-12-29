class_name DrivableVehicle
extends VehicleBody3D

@export var vehicle_id: String = "sports"  # "concept", "sports", "race", "suv", "truck", "bike", "police", "bus"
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
var first_person: bool = false
var hull_hp: float = 100.0
var speed_kmh: float = 0.0
var current_gear: int = 1

var fp_cam: Camera3D
var tp_cam: Camera3D
var _cockpit_root: Node3D
var _steering_wheel: Node3D
var _visual_root: Node3D
var _model_root: Node3D
var _driver_mesh: Node3D
var _wheels: Array[VehicleWheel3D] = []
var _cc_wheels: Array[Node3D] = []
var _cc_wheel_spin: float = 0.0
var _door_l_pivot: Node3D
var _door_r_pivot: Node3D
var _hood_pivot: Node3D
var _door_l_open: float = 0.0
var _door_r_open: float = 0.0
var _hood_pop: float = 0.0
var _door_l_target: float = 0.0
var _door_r_target: float = 0.0

var _prev_vel: Vector3 = Vector3.ZERO
var _spawn_grace: float = 2.6
var _shake_amt: float = 0.0
var _engine_player: AudioStreamPlayer
var _spatial_siren: AudioStreamPlayer3D
var _smoke_fx: CPUParticles3D
var _tire_smoke_l: CPUParticles3D
var _tire_smoke_r: CPUParticles3D
var _exhaust_fx: CPUParticles3D
var _headlights: Array[SpotLight3D] = []
var _hl_cones: Array[MeshInstance3D] = []
var _head_bulbs: Array[MeshInstance3D] = []
var _brake_bars: Array[MeshInstance3D] = []
var _under_neon: MeshInstance3D
var _under_light: OmniLight3D
var _cc_wheel_rest_y: Array[float] = []
var _susp_pitch: float = 0.0
var _susp_pitch_v: float = 0.0
var _susp_roll: float = 0.0
var _susp_roll_v: float = 0.0
var _susp_heave: float = 0.0
var _susp_heave_v: float = 0.0
var _prev_fwd_spd: float = 0.0
var _prev_lat_spd: float = 0.0
var _blinker_l: MeshInstance3D
var _blinker_r: MeshInstance3D
var _police_bar_r: MeshInstance3D
var _police_bar_b: MeshInstance3D
var _police_light_r: OmniLight3D
var _police_light_b: OmniLight3D
var _siren_t: float = 0.0
var _stuck_timer: float = 0.0
var _skid_cd: float = 0.0
var _bounds_sz: Vector3 = Vector3(2.05, 1.45, 4.55)
var _wheel_rad: float = 0.34
var _is_concept: bool = false
var _deformable_meshes: Array[MeshInstance3D] = []
var _officers_disembarked: bool = false
var _disembark_wait: float = 0.0
var _target_node_x: float = 0.0
var _target_node_z: float = 0.0
var _turning_sig: int = 0  # -1 left, 0 none, 1 right

# Mobile / keyboard input overrides
var touch_steer: float = 0.0
var touch_gas: float = 0.0
var touch_brake: float = 0.0
var touch_drift: bool = false


func _ready() -> void:
	add_to_group("vehicle")
	collision_layer = 2
	collision_mask = 1 | 2 | 4 | 8
	contact_monitor = true
	max_contacts_reported = 6
	body_entered.connect(_on_body_entered)

	_is_concept = (vehicle_id == "concept" or "car_concept" in model_path)
	_bounds_sz = GameState.get_asset_size(model_slug, Vector3(2.08, 1.48, 4.6))

	match vehicle_id:
		"bus":
			mass = 420.0
			max_engine_force = 980.0
			max_speed_kmh = 88.0
			_wheel_rad = 0.50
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
			max_engine_force = 540.0
			max_speed_kmh = 188.0
			_wheel_rad = 0.35
		"bike":
			mass = 82.0
			max_engine_force = 340.0
			max_speed_kmh = 168.0
			_wheel_rad = 0.33
		"police":
			mass = 152.0
			max_engine_force = 500.0
			max_speed_kmh = 158.0
			_wheel_rad = 0.35
		_:
			mass = 128.0
			max_engine_force = 430.0
			max_speed_kmh = 148.0
			_wheel_rad = 0.34

	if "ambulance" in model_slug or "van" in model_slug or "paramedic" in model_slug:
		mass = 195.0
		max_engine_force = 520.0
		_wheel_rad = 0.39

	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.28, 0)
	linear_damp = 0.14
	angular_damp = 1.9

	_build_chassis_and_wheels()
	_build_contact_ao()
	_build_seated_driver()
	_build_cameras_and_cockpit()
	_build_lights()
	_build_fx_and_audio()
	if is_police:
		_build_police_lightbar()
	if is_traffic:
		var near := TrafficGraph.nearest_intersection(global_position)
		_target_node_x = near.x
		_target_node_z = near.y


func _build_chassis_and_wheels() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var cw := clampf(_bounds_sz.x * 0.88, 0.92, 2.75)
	if vehicle_id == "bike":
		cw = 0.86
	elif _is_concept:
		cw = 2.08
	var ch := clampf(_bounds_sz.y * 0.78, 0.82, 3.2)
	var cl := clampf(_bounds_sz.z * 0.90, 2.0, 10.2)
	box.size = Vector3(cw, ch, cl)
	col.shape = box
	col.position = Vector3(0, _wheel_rad * 0.65 + ch * 0.5, 0)
	add_child(col)

	_visual_root = Node3D.new()
	add_child(_visual_root)

	var ps := load(model_path) as PackedScene
	if ps:
		_model_root = ps.instantiate() as Node3D
		_model_root.position = Vector3.ZERO
		_enhance_hd_materials(_model_root)
		_visual_root.add_child(_model_root)
		_collect_deformable_meshes(_model_root)

		if _is_concept:
			_cc_wheel_rest_y.clear()
			for wn in ["WheelFrontL", "WheelFrontR", "WheelRearL", "WheelRearR"]:
				var wnode := _find_node(_model_root, wn)
				if wnode:
					_cc_wheels.append(wnode)
					_cc_wheel_rest_y.append(wnode.position.y)
			var stw := _find_node(_model_root, "InteriorSteeringWheel01")
			if stw:
				_steering_wheel = stw
			_setup_concept_hinges()

	var w_x := clampf(cw * 0.44, 0.42, 1.25)
	var w_z_f := _bounds_sz.z * 0.30
	var w_z_b := -_bounds_sz.z * 0.30
	if vehicle_id == "bike":
		w_x = 0.52
		w_z_f = 0.74
		w_z_b = -0.74

	var rest_len := 0.24 if vehicle_id != "bike" else 0.20
	var w_y := _wheel_rad + rest_len * 0.48
	var stiff := 38.0 if vehicle_id in ["race", "concept"] else (32.0 if vehicle_id in ["sports", "police"] else (26.0 if vehicle_id == "suv" else 44.0))
	var max_f := 11500.0 if not vehicle_id in ["truck", "bus"] else 28000.0
	var roll_inf := 0.22 if vehicle_id in ["race", "concept"] else (0.34 if vehicle_id in ["sports", "police"] else 0.44)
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
		vw.suspension_stiffness = stiff
		vw.suspension_max_force = max_f
		vw.damping_compression = 0.85
		vw.damping_relaxation = 1.25
		vw.wheel_friction_slip = 3.7 if vehicle_id in ["race", "concept"] else 3.2
		vw.wheel_roll_influence = roll_inf
		add_child(vw)
		_wheels.append(vw)


func _setup_concept_hinges() -> void:
	# Exact Blender-measured Godot-space hinge pivots for CarConcept's REAL separate doors & hood!
	var l_root := _find_node(_model_root, "BodyDoorLColor1")
	if l_root:
		_door_l_pivot = Node3D.new()
		_door_l_pivot.name = "DoorLPivot"
		_door_l_pivot.position = Vector3(1.06, 0.72, 0.78)
		_visual_root.add_child(_door_l_pivot)
		var gxf := l_root.global_transform
		l_root.get_parent().remove_child(l_root)
		_door_l_pivot.add_child(l_root)
		l_root.global_transform = gxf

	var r_root := _find_node(_model_root, "BodyDoorRColor1")
	if r_root:
		_door_r_pivot = Node3D.new()
		_door_r_pivot.name = "DoorRPivot"
		_door_r_pivot.position = Vector3(-1.06, 0.72, 0.78)
		_visual_root.add_child(_door_r_pivot)
		var gxf := r_root.global_transform
		r_root.get_parent().remove_child(r_root)
		_door_r_pivot.add_child(r_root)
		r_root.global_transform = gxf

	var h_root := _find_node(_model_root, "BodyHood")
	if h_root:
		_hood_pivot = Node3D.new()
		_hood_pivot.name = "HoodPivot"
		_hood_pivot.position = Vector3(0.0, 0.92, 0.97)
		_visual_root.add_child(_hood_pivot)
		var gxf := h_root.global_transform
		h_root.get_parent().remove_child(h_root)
		_hood_pivot.add_child(h_root)
		h_root.global_transform = gxf


func _gather_nodes(n: Node, l_out: Array[Node3D], r_out: Array[Node3D], h_out: Array[Node3D]) -> void:
	var nm := n.name
	if n is Node3D:
		if nm.begins_with("BodyDoorL") or nm.begins_with("InteriorDoorL"):
			l_out.append(n)
			return
		elif nm.begins_with("BodyDoorR") or nm.begins_with("InteriorDoorR"):
			r_out.append(n)
			return
		elif nm.begins_with("BodyHood"):
			h_out.append(n)
			return
	for c in n.get_children():
		_gather_nodes(c, l_out, r_out, h_out)


func _collect_deformable_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		var nm := n.name.to_lower()
		if not ("wheel" in nm or "disc" in nm or "rim" in nm or "steering" in nm or "seat" in nm):
			_deformable_meshes.append(n)
	for c in n.get_children():
		_collect_deformable_meshes(c)


func _build_contact_ao() -> void:
	# Soft dark ground-hugging contact AO decal eliminates "pasted/floating" car look!
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0.62), Color(0, 0, 0, 0.34), Color(0, 0, 0, 0.0)])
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
	m.albedo_texture = tex
	var pm := PlaneMesh.new()
	pm.size = Vector2(_bounds_sz.x * 1.28, _bounds_sz.z * 1.18)
	pm.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = Vector3(0.0, 0.045, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_seated_driver() -> void:
	var ps := load("res://assets/models/chars/soldier.glb") as PackedScene
	if not ps:
		return
	_driver_mesh = ps.instantiate() as Node3D
	var sc := 0.72 if _is_concept else (0.76 if vehicle_id in ["race", "sports", "police"] else (0.90 if vehicle_id == "bike" else 0.80))
	_driver_mesh.scale = Vector3.ONE * sc
	if vehicle_id == "bike":
		_driver_mesh.position = Vector3(0.0, 0.34, -0.22)
		_driver_mesh.rotation_degrees = Vector3(24.0, 0.0, 0.0)
	elif _is_concept:
		# CarConcept left-hand drive (+X local matches DoorLPivot at +1.06!)
		_driver_mesh.position = Vector3(0.34, 0.14, 0.05)
	elif vehicle_id == "bus":
		_driver_mesh.position = Vector3(0.62, 0.82, _bounds_sz.z * 0.34)
	else:
		_driver_mesh.position = Vector3(0.34, 0.18, 0.08)
	_driver_mesh.visible = (is_traffic or is_police or is_driven)

	var role_name := "police" if is_police else ("commuter" if is_traffic else "player")
	var tpath := "res://assets/models/chars/variants/uniform_%s.jpg" % role_name
	var tex: Texture2D = load(tpath) if ResourceLoader.exists(tpath) else null
	_tint_driver(_driver_mesh, tex)
	var ap := _find_anim(_driver_mesh)
	if ap:
		if vehicle_id == "bike" and ap.has_animation("Idle"):
			ap.play("Idle")
		else:
			ap.stop()
	add_child(_driver_mesh)

	if vehicle_id != "bike":
		_pose_seated_driver(_driver_mesh)
	else:
		_driver_mesh.set_meta("is_seated", false)


func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D: return n
	for c in n.get_children():
		var r := _find_skel(c)
		if r: return r
	return null


func _pose_seated_driver(root: Node3D) -> void:
	# Bend Mixamo skeleton into a true seated posture & clamp head safely under the cabin roof!
	var skel := _find_skel(root)
	if not skel:
		return
	var poses := {
		"Hips": Vector3(0.0, 0.0, 0.0),
		"Spine": Vector3(-0.14, 0.0, 0.0),
		"LeftUpLeg": Vector3(-1.38, 0.0, 0.08),
		"RightUpLeg": Vector3(-1.38, 0.0, -0.08),
		"LeftLeg": Vector3(1.32, 0.0, 0.0),
		"RightLeg": Vector3(1.32, 0.0, 0.0),
		"LeftArm": Vector3(-0.85, 0.0, 0.25),
		"RightArm": Vector3(-0.85, 0.0, -0.25),
		"LeftForeArm": Vector3(-0.42, 0.0, 0.0),
		"RightForeArm": Vector3(-0.42, 0.0, 0.0),
	}
	var head_idx := -1
	var hips_idx := -1
	for i in range(skel.get_bone_count()):
		var bname := skel.get_bone_name(i)
		if "HeadTop_End" in bname:
			head_idx = i
		elif head_idx == -1 and bname.ends_with("Head"):
			head_idx = i
		if bname.ends_with("Hips"):
			hips_idx = i
		for key in poses.keys():
			if bname.ends_with(key):
				var euler: Vector3 = poses[key]
				if key == "Hips":
					var rest_p := skel.get_bone_rest(i).origin
					skel.set_bone_pose_position(i, rest_p - Vector3(0.0, 0.36, 0.0))
				var q := skel.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion.from_euler(euler)
				skel.set_bone_pose_rotation(i, q)
				break

	# Safety clamp: guarantee driver's head top sits well INSIDE the roof line of ANY car!
	if head_idx >= 0 and hips_idx >= 0:
		var head_local := skel.get_bone_global_pose(head_idx).origin
		var head_car_y := root.position.y + (skel.to_global(head_local).y - global_position.y)
		var max_head_y := 0.96 if _is_concept else (_bounds_sz.y * (0.72 if vehicle_id in ["race", "sports", "police"] else 0.78))
		if head_car_y > max_head_y:
			root.position.y -= (head_car_y - max_head_y)
	else:
		root.position.y = 0.04 if _is_concept else 0.10


func _tint_driver(node: Node, tex: Texture2D) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for i in range(mi.mesh.get_surface_count()):
				var m := mi.mesh.surface_get_material(i)
				if m is StandardMaterial3D:
					var dup := m.duplicate() as StandardMaterial3D
					if tex and "vanguard" in m.resource_name.to_lower():
						dup.albedo_texture = tex
					dup.roughness = 0.80
					mi.set_surface_override_material(i, dup)
	for c in node.get_children():
		_tint_driver(c, tex)


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer: return n
	for c in n.get_children():
		var r := _find_anim(c)
		if r: return r
	return null


func _enhance_hd_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for si in range(mi.mesh.get_surface_count()):
				var m := mi.mesh.surface_get_material(si)
				if m is StandardMaterial3D:
					var mname := m.resource_name.to_lower()
					if _is_concept and "paint" in mname:
						var sm := ShaderMaterial.new()
						sm.shader = load("res://assets/shaders/car_paint.gdshader")
						sm.set_shader_parameter("paint_color", paint_tint)
						mi.set_surface_override_material(si, sm)
						continue
					var dup := m.duplicate() as StandardMaterial3D
					dup.cull_mode = BaseMaterial3D.CULL_BACK
					if _is_concept:
						if "tire" in mname or "floormat" in mname or "carpet" in mname:
							dup.roughness = 0.92
							dup.metallic = 0.0
						elif "glass" in mname:
							dup.roughness = 0.04
							dup.metallic = 0.28
							dup.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
							dup.albedo_color.a = 0.34
						elif "chrome" in mname or "disc" in mname or "mirror" in mname:
							dup.roughness = 0.12
							dup.metallic = 0.96
					else:
						# Sharper automotive clearcoat & less plastic glare on all Mint 3D cars
						if not vehicle_id in ["truck", "bus"] and not ("ambulance" in model_slug):
							dup.clearcoat_enabled = true
							dup.clearcoat = 0.92
							dup.clearcoat_roughness = 0.045
							dup.metallic = maxf(dup.metallic, 0.28)
							dup.roughness = clampf(dup.roughness, 0.18, 0.56)
						else:
							dup.roughness = clampf(dup.roughness, 0.36, 0.78)
					mi.set_surface_override_material(si, dup)
	for c in node.get_children():
		_enhance_hd_materials(c)


func _find_node(root: Node, target_name: String) -> Node3D:
	if root.name.to_lower() == target_name.to_lower() and root is Node3D:
		return root
	for c in root.get_children():
		var r := _find_node(c, target_name)
		if r: return r
	return null


func _build_cameras_and_cockpit() -> void:
	fp_cam = Camera3D.new()
	fp_cam.fov = 72.0
	fp_cam.near = 0.06
	fp_cam.far = 460.0
	var roof_y := _bounds_sz.y
	if _is_concept:
		fp_cam.position = Vector3(0.34, 0.94, 0.22)
	elif vehicle_id == "bike":
		fp_cam.position = Vector3(0.0, roof_y + 0.18, -0.05)
	elif vehicle_id in ["truck", "bus"]:
		fp_cam.position = Vector3(0.50, roof_y * 0.78, _bounds_sz.z * 0.36)
	elif vehicle_id == "suv":
		fp_cam.position = Vector3(0.38, roof_y * 0.80, _bounds_sz.z * 0.08)
	else:
		fp_cam.position = Vector3(0.0, roof_y + 0.08, _bounds_sz.z * 0.12)
	fp_cam.rotation_degrees = Vector3(-4.0, 180.0, 0.0)
	add_child(fp_cam)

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
	tp_cam.fov = 60.0
	tp_cam.far = 460.0
	var back_d := _bounds_sz.z * 1.48 if vehicle_id != "bike" else 4.2
	var cam_h := clampf(_bounds_sz.y * 1.52, 2.05, 5.2)
	tp_cam.position = Vector3(0, cam_h, -back_d)
	add_child(tp_cam)
	tp_cam.look_at_from_position(tp_cam.position, Vector3(0, _bounds_sz.y * 0.55, 1.5), Vector3.UP)


func _build_lights() -> void:
	var z_f := _bounds_sz.z * 0.46
	var x_off := _bounds_sz.x * 0.33 if vehicle_id != "bike" else 0.0
	var ly := clampf(_bounds_sz.y * 0.42, 0.50, 1.1)

	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_mat.albedo_color = Color(1.0, 0.96, 0.84)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.94, 0.78)
	bulb_mat.emission_energy_multiplier = 4.2

	var cone_mat := StandardMaterial3D.new()
	cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cone_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cone_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	cone_mat.albedo_color = Color(1.0, 0.92, 0.72, 0.055)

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

		var cm := CylinderMesh.new()
		cm.top_radius = 0.12; cm.bottom_radius = 1.45; cm.height = 9.0
		cm.cap_top = false; cm.cap_bottom = false; cm.radial_segments = 12; cm.material = cone_mat
		var cone := MeshInstance3D.new()
		cone.mesh = cm
		cone.position = Vector3(hx, ly - 0.32, z_f + 4.4)
		cone.rotation_degrees = Vector3(-94.0, 0.0, 0.0)
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.visible = false
		add_child(cone)
		_hl_cones.append(cone)

	var spot := SpotLight3D.new()
	spot.position = Vector3(0, ly + 0.15, z_f + 0.08)
	spot.rotation_degrees = Vector3(-7.0, 180.0, 0.0)
	spot.light_color = Color(1.0, 0.93, 0.78)
	spot.light_energy = 8.5
	spot.spot_range = 42.0
	spot.spot_angle = 38.0
	spot.shadow_enabled = false
	spot.visible = false
	add_child(spot)
	_headlights.append(spot)

	# Hero car HDR underbody neon glow kit (reflects off wet puddles at dusk/night!)
	if vehicle_id in ["concept", "race"]:
		var ncol := Color(0.14, 0.90, 1.0) if vehicle_id == "concept" else Color(1.0, 0.36, 0.12)
		var nm := StandardMaterial3D.new()
		nm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		nm.albedo_color = ncol
		nm.emission_enabled = true
		nm.emission = ncol
		nm.emission_energy_multiplier = 4.5
		var nb := BoxMesh.new()
		nb.size = Vector3(_bounds_sz.x * 0.56, 0.035, _bounds_sz.z * 0.62)
		nb.material = nm
		_under_neon = MeshInstance3D.new()
		_under_neon.mesh = nb
		_under_neon.position = Vector3(0, 0.18, 0.0)
		_under_neon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_under_neon.visible = false
		add_child(_under_neon)

		_under_light = OmniLight3D.new()
		_under_light.light_color = ncol
		_under_light.light_energy = 4.8
		_under_light.omni_range = 7.5
		_under_light.position = Vector3(0, 0.28, 0.0)
		_under_light.visible = false
		add_child(_under_light)

	var z_b := -_bounds_sz.z * 0.49
	var br_mat := StandardMaterial3D.new()
	br_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	br_mat.albedo_color = Color(1.0, 0.10, 0.08)
	br_mat.emission_enabled = true
	br_mat.emission = Color(1.0, 0.08, 0.06)
	br_mat.emission_energy_multiplier = 3.6
	var by := clampf(_bounds_sz.y * 0.48, 0.62, 1.25)
	for bx: float in xs:
		var bl := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.24, 0.09, 0.04)
		bm.material = br_mat
		bl.mesh = bm
		bl.position = Vector3(bx, by, z_b)
		bl.visible = false
		add_child(bl)
		_brake_bars.append(bl)

	var am_mat := StandardMaterial3D.new()
	am_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am_mat.albedo_color = Color(1.0, 0.68, 0.12)
	am_mat.emission_enabled = true
	am_mat.emission = Color(1.0, 0.62, 0.10)
	am_mat.emission_energy_multiplier = 2.6
	var am := BoxMesh.new()
	am.size = Vector3(0.14, 0.09, 0.05)
	am.material = am_mat
	_blinker_l = MeshInstance3D.new(); _blinker_l.mesh = am; _blinker_l.position = Vector3(x_off, by + 0.12, z_b); _blinker_l.visible = false; add_child(_blinker_l)
	_blinker_r = MeshInstance3D.new(); _blinker_r.mesh = am; _blinker_r.position = Vector3(-x_off, by + 0.12, z_b); _blinker_r.visible = false; add_child(_blinker_r)


func _build_fx_and_audio() -> void:
	_engine_player = AudioStreamPlayer.new()
	var apath := "res://assets/audio/engine_car.wav"
	if vehicle_id == "bike": apath = "res://assets/audio/engine_bike.wav"
	elif vehicle_id in ["truck", "bus"]: apath = "res://assets/audio/engine_truck.wav"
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
			_spatial_siren.unit_size = 20.0
			_spatial_siren.max_distance = 110.0
			_spatial_siren.volume_db = -5.0
		add_child(_spatial_siren)

	_smoke_fx = _make_smoke_emitter(Vector3(0, _bounds_sz.y * 0.65, _bounds_sz.z * 0.34), 18, Color(0.24, 0.25, 0.28, 0.60), 0.85)
	add_child(_smoke_fx)

	var ts_x := _bounds_sz.x * 0.40 if vehicle_id != "bike" else 0.0
	var ts_z := -_bounds_sz.z * 0.30
	_tire_smoke_l = _make_smoke_emitter(Vector3(ts_x, 0.16, ts_z), 18, Color(0.90, 0.90, 0.92, 0.52), 0.72)
	_tire_smoke_r = _make_smoke_emitter(Vector3(-ts_x, 0.16, ts_z), 18, Color(0.90, 0.90, 0.92, 0.52), 0.72)
	add_child(_tire_smoke_l)
	add_child(_tire_smoke_r)

	_exhaust_fx = _make_smoke_emitter(Vector3(ts_x * 0.65, 0.24, -_bounds_sz.z * 0.49), 10, Color(0.72, 0.74, 0.78, 0.30), 0.42)
	_exhaust_fx.lifetime = 0.55
	_exhaust_fx.direction = Vector3(0, 0.15, -1.0)
	_exhaust_fx.initial_velocity_min = 1.6
	_exhaust_fx.initial_velocity_max = 3.2
	add_child(_exhaust_fx)


func _make_smoke_emitter(pos: Vector3, amt: int, col: Color, sz: float) -> CPUParticles3D:
	var fx := CPUParticles3D.new()
	fx.emitting = false
	fx.amount = amt
	fx.lifetime = 0.80
	fx.position = pos
	fx.direction = Vector3(0, 1, -0.35)
	fx.spread = 38.0
	fx.initial_velocity_min = 1.0
	fx.initial_velocity_max = 2.4
	fx.gravity = Vector3(0, 0.95, 0)
	fx.scale_amount_min = 0.7
	fx.scale_amount_max = 1.7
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
		ol.light_energy = 4.2
		ol.omni_range = 14.0
		ol.position = Vector3(info[0], roof_y + 0.25, 0.12)
		ol.visible = false
		add_child(ol)

		if info[0] > 0:
			_police_bar_r = m
			_police_light_r = ol
		else:
			_police_bar_b = m
			_police_light_b = ol


func get_door_entry_world_pos() -> Vector3:
	var side_d := _bounds_sz.x * 0.5 + 0.95
	return global_position - global_transform.basis.x * side_d + global_transform.basis.z * 0.25


func open_door(side: int, is_open: bool) -> void:
	if side == 0:
		_door_l_target = 1.0 if is_open else 0.0
	else:
		_door_r_target = 1.0 if is_open else 0.0


func _deform_at_world_point(wpos: Vector3, impact_dir: Vector3, strength: float) -> void:
	# Real vertex-level body crush deformation! Clamps displacement so cars stay believable.
	var radius := 0.85
	var max_dent := 0.20
	var local_dir := global_transform.basis.inverse() * impact_dir.normalized()
	for mi in _deformable_meshes:
		if not is_instance_valid(mi) or not mi.mesh:
			continue
		var lp := mi.to_local(wpos)
		if mi.mesh is ArrayMesh:
			var am := mi.mesh as ArrayMesh
			var new_am := ArrayMesh.new()
			var changed := false
			for si in range(am.get_surface_count()):
				var arrs := am.surface_get_arrays(si)
				if arrs.is_empty():
					continue
				var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
				var modified := false
				for vi in range(verts.size()):
					var d := verts[vi].distance_to(lp)
					if d < radius:
						var falloff := (1.0 - d / radius)
						falloff = falloff * falloff
						var push := clampf(strength * 0.011 * falloff, 0.0, max_dent)
						verts[vi] -= local_dir * push
						modified = true
						changed = true
				if modified:
					arrs[Mesh.ARRAY_VERTEX] = verts
				new_am.add_surface_from_arrays(am.surface_get_primitive_type(si), arrs)
				var sm := am.surface_get_material(si)
				if sm:
					new_am.surface_set_material(si, sm)
			if changed:
				mi.mesh = new_am

	# Zero-allocation pooled flying painted debris shards!
	if GameState.pool_manager and GameState.pool_manager.has_method("spawn_debris_burst"):
		GameState.pool_manager.spawn_debris_burst(wpos, paint_tint, 4)


func _on_body_entered(body: Node) -> void:
	if body is PedNPC:
		# REAL physical contact impact — NOT a broken 3m aura!
		var npc := body as PedNPC
		if linear_velocity.length() > 1.8:
			npc.apply_vehicle_hit(linear_velocity, mass, npc.global_position + Vector3(0, 0.9, 0))
	elif body and body.is_in_group("breakable") and linear_velocity.length() > 5.0:
		if body.has_method("break_apart"):
			body.break_apart(linear_velocity)


func repair_full() -> void:
	hull_hp = 100.0
	_hood_pop = 0.0
	_smoke_fx.emitting = false
	GameState.play_sfx("res://assets/audio/car_door.wav", -4.0, 1.5)
	GameState.toast.emit("VEHICLE REPAIRED — 100%")
	GameState.stats_changed.emit()


func enter_vehicle() -> void:
	is_driven = true
	is_traffic = false
	GameState.active_vehicle = self
	if _driver_mesh:
		_driver_mesh.visible = not first_person
		_tint_driver(_driver_mesh, load("res://assets/models/chars/variants/uniform_player.jpg") if ResourceLoader.exists("res://assets/models/chars/variants/uniform_player.jpg") else null)
	GameState.play_sfx("res://assets/audio/car_door.wav", -2.0)
	if _engine_player.stream:
		_engine_player.play()
	set_camera_mode(first_person)
	GameState.stats_changed.emit()


func exit_vehicle(instant: bool = false) -> void:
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
	if _driver_mesh:
		_driver_mesh.visible = false

	if not instant:
		open_door(0, true)
		get_tree().create_timer(1.1).timeout.connect(func() -> void:
			if is_instance_valid(self): open_door(0, false)
		)

	var p := GameState.foot_player as FootPlayer
	if p:
		var space := get_world_3d().direct_space_state
		var side_d := _bounds_sz.x * 0.5 + 1.15
		var offsets: Array[Vector3] = [
			-global_transform.basis.x * side_d,
			global_transform.basis.x * side_d,
			-global_transform.basis.z * (_bounds_sz.z * 0.5 + 1.4),
			Vector3(0, _bounds_sz.y + 0.8, 0),
		]
		var chosen: Vector3 = global_position + offsets[3]
		for off: Vector3 in offsets:
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.0, 0), global_position + off + Vector3(0, 1.0, 0), 1, [get_rid()])).is_empty():
				var cand := global_position + off
				var ghit := space.intersect_ray(PhysicsRayQueryParameters3D.create(cand + Vector3(0, 1.8, 0), cand + Vector3(0, -3.0, 0), 1, [get_rid()]))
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
	set_camera_mode(not first_person)


func set_camera_mode(fp: bool) -> void:
	first_person = fp
	if not is_driven: return
	fp_cam.current = fp
	tp_cam.current = not fp
	if _cockpit_root:
		_cockpit_root.visible = fp
	if _driver_mesh:
		_driver_mesh.visible = not fp


func take_bullet_hit(hit_pos: Vector3, hnrm := Vector3.UP, _dir := Vector3.FORWARD) -> void:
	hull_hp = maxf(10.0, hull_hp - 5.5)
	GameState.spawn_fx_burst(hit_pos, Color(1.0, 0.80, 0.28))
	if GameState.ballistics:
		GameState.ballistics.spawn_bullet_decal(hit_pos, hnrm)
	if is_police:
		GameState.add_wanted(1)
	if hull_hp < 52.0:
		_smoke_fx.emitting = true


func _disembark_officers() -> void:
	if _officers_disembarked or not GameState.world_root:
		return
	_officers_disembarked = true
	open_door(0, true)
	open_door(1, true)
	GameState.play_sfx("res://assets/audio/car_door.wav", -3.0, 0.95)
	var is_swat := ("suv" in model_slug)
	var side_d := _bounds_sz.x * 0.5 + 1.05
	for side: float in [-1.0, 1.0]:
		var cop := PedNPC.new()
		cop.is_police = true
		cop.role = "swat" if is_swat else "police"
		cop.model_path = "res://assets/models/chars/soldier.glb"
		cop.faces_neg_z = true
		GameState.world_root.add_child(cop)
		var sp := global_position + global_transform.basis.x * (side_d * side)
		sp.y = maxf(0.18, sp.y)
		cop.global_position = sp
		GameState.npcs.append(cop)
	get_tree().create_timer(1.8).timeout.connect(func() -> void:
		if is_instance_valid(self):
			open_door(0, false)
			open_door(1, false)
	)


func _physics_process(delta: float) -> void:
	var vel := linear_velocity
	speed_kmh = vel.length() * 3.6
	if _spawn_grace > 0.0:
		_spawn_grace -= delta
		_prev_vel = vel

	# Smooth hinged door & popped-hood animations!
	_door_l_open = move_toward(_door_l_open, _door_l_target, delta * 3.2)
	_door_r_open = move_toward(_door_r_open, _door_r_target, delta * 3.2)
	if _door_l_pivot:
		_door_l_pivot.rotation_degrees.y = -_door_l_open * 64.0
	if _door_r_pivot:
		_door_r_pivot.rotation_degrees.y = _door_r_open * 64.0
	if _hood_pivot:
		_hood_pivot.rotation_degrees.x = lerpf(_hood_pivot.rotation_degrees.x, -_hood_pop * 26.0, 5.0 * delta)

	# Automatic headlights, volumetric beam cones & hero underbody neon at dusk/night
	var night := GameState.is_night
	var hl_on := night and (is_driven or is_traffic or is_police)
	for hl in _headlights:
		hl.visible = hl_on
	for hc in _hl_cones:
		hc.visible = hl_on and not (is_driven and first_person)
	for hb in _head_bulbs:
		hb.visible = night and not (is_driven and first_person)
	if _under_neon:
		_under_neon.visible = night
	if _under_light:
		_under_light.visible = night
	if _exhaust_fx:
		_exhaust_fx.emitting = (is_driven and speed_kmh < 130.0) or (is_traffic and speed_kmh > 6.0)

	# Keep out of deep ocean bay / expanded outer ring
	if global_position.z < -104.5 and global_position.y < 1.2:
		linear_velocity.z = maxf(linear_velocity.z, 6.0)
	if absf(global_position.x) > 195.0 or global_position.z > 186.0:
		linear_velocity *= -0.35

	# Real Crash Detection + Mesh Crush Deformation!
	if _spawn_grace <= 0.0:
		var dv_vec := vel - _prev_vel
		var dv := dv_vec.length()
		if dv > 7.8 and (is_driven or _prev_vel.length() > 7.5):
			var dmg := clampf((dv - 6.0) * 2.2, 4.0, 28.0)
			hull_hp = maxf(8.0, hull_hp - dmg)
			_shake_amt = minf(0.28, dv * 0.017)
			var impact_world := global_position + (-dv_vec.normalized()) * (_bounds_sz.z * 0.42) + Vector3(0, 0.72, 0)
			_deform_at_world_point(impact_world, -dv_vec, dv)
			GameState.spawn_fx_burst(impact_world, Color(1.0, 0.78, 0.28))
			if hull_hp < 65.0:
				_hood_pop = clampf((65.0 - hull_hp) / 45.0, 0.2, 1.0)
			if hull_hp < 54.0:
				_smoke_fx.emitting = true
			if is_driven:
				GameState.crashes += 1
				GameState.play_sfx("res://assets/audio/crash_impact.wav", -1.5, randf_range(0.86, 1.12))
				GameState.stats_changed.emit()
	_prev_vel = vel

	# Dynamic Spring-Damper Chassis Suspension Physics (squat on gas, dive on brake, roll in turns, heave on bumps!)
	var fwd_spd := vel.dot(global_transform.basis.z)
	var lat_spd := vel.dot(global_transform.basis.x)
	var d_safe := maxf(delta, 0.008)
	var long_acc := clampf((fwd_spd - _prev_fwd_spd) / d_safe, -22.0, 22.0)
	var lat_acc := clampf((lat_spd - _prev_lat_spd) / d_safe, -22.0, 22.0)
	_prev_fwd_spd = fwd_spd
	_prev_lat_spd = lat_spd

	var k_p := 52.0
	var c_p := 9.2
	var target_pitch := clampf(-long_acc * 0.0038, -0.075, 0.075)
	_susp_pitch_v += (target_pitch - _susp_pitch) * k_p * delta - _susp_pitch_v * c_p * delta
	_susp_pitch = clampf(_susp_pitch + _susp_pitch_v * delta, -0.09, 0.09)

	var target_roll := clampf(lat_acc * 0.0044, -0.095, 0.095)
	_susp_roll_v += (target_roll - _susp_roll) * k_p * delta - _susp_roll_v * c_p * delta
	_susp_roll = clampf(_susp_roll + _susp_roll_v * delta, -0.12, 0.12)

	var contact_sum := 0.0
	for vw in _wheels:
		if vw.is_in_contact():
			contact_sum += 1.0
	var road_bump := sin(global_position.x * 1.4 + global_position.z * 1.1) * clampf(speed_kmh / 120.0, 0.0, 1.0) * 0.014
	var target_heave := road_bump - (1.0 - contact_sum * 0.25) * 0.035
	_susp_heave_v += (target_heave - _susp_heave) * 68.0 * delta - _susp_heave_v * 11.5 * delta
	_susp_heave = clampf(_susp_heave + _susp_heave_v * delta, -0.08, 0.08)

	if _visual_root and vehicle_id != "bike":
		_visual_root.position.y = _susp_heave
		_visual_root.rotation.x = _susp_pitch
		_visual_root.rotation.z = _susp_roll

	# Animate CarConcept wheels (spin + steer + live suspension travel!)
	if not _cc_wheels.is_empty():
		_cc_wheel_spin += (fwd_spd / maxf(_wheel_rad, 0.2)) * delta
		for i in range(_cc_wheels.size()):
			var wn := _cc_wheels[i]
			if is_instance_valid(wn):
				wn.rotation = Vector3(_cc_wheel_spin, steering if i < 2 else 0.0, 0.0)
				if i < _cc_wheel_rest_y.size():
					var w_sign := 1.0 if i < 2 else -1.0
					var s_sign := 1.0 if (i % 2 == 0) else -1.0
					wn.position.y = _cc_wheel_rest_y[i] - _susp_heave + w_sign * _susp_pitch * 0.65 - s_sign * _susp_roll * 0.55

	# Police flashing strobes + spatial siren
	if is_police:
		var chase := GameState.wanted_level > 0 and GameState.game_started
		_siren_t += delta * (12.0 if chase else 2.0)
		var flash := sin(_siren_t) > 0.0
		if _police_bar_r: _police_bar_r.visible = chase and flash
		if _police_bar_b: _police_bar_b.visible = chase and not flash
		if _police_light_r: _police_light_r.visible = chase and flash
		if _police_light_b: _police_light_b.visible = chase and not flash
		if _spatial_siren:
			if chase and not _spatial_siren.playing: _spatial_siren.play()
			elif not chase and _spatial_siren.playing: _spatial_siren.stop()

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
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): steer += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): steer -= 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): gas = 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): brk = 1.0
	if Input.is_key_pressed(KEY_SPACE): drift = true

	steer = clampf(steer, -1.0, 1.0)
	var fwd_speed := linear_velocity.dot(global_transform.basis.z)
	var lat_speed := absf(linear_velocity.dot(global_transform.basis.x))
	var max_ang := lerpf(0.48, 0.22, clampf(speed_kmh / 150.0, 0.0, 1.0))
	if vehicle_id in ["truck", "bus"]:
		max_ang *= 0.80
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
			_wheels[i].wheel_friction_slip = 1.25 if drift else (3.7 if vehicle_id in ["race", "concept"] else 3.2)
	if drift:
		brake = 12.0

	var smoking := (drift and speed_kmh > 14.0) or (lat_speed > 2.8 and speed_kmh > 20.0)
	_tire_smoke_l.emitting = smoking
	_tire_smoke_r.emitting = smoking
	_skid_cd = maxf(0.0, _skid_cd - delta)
	if smoking and _skid_cd <= 0.0 and GameState.ballistics:
		_skid_cd = 0.08
		var rx := global_transform.basis.x * (_bounds_sz.x * 0.40)
		var rz := -global_transform.basis.z * (_bounds_sz.z * 0.30)
		GameState.ballistics.spawn_skid_mark(global_position + rx + rz, rotation.y)
		if vehicle_id != "bike":
			GameState.ballistics.spawn_skid_mark(global_position - rx + rz, rotation.y)

	if vehicle_id == "bike" and _visual_root:
		var target_lean := -steering * clampf(speed_kmh / 55.0, 0.0, 1.0) * 0.50
		_visual_root.rotation.z = lerp(_visual_root.rotation.z, target_lean, 8.0 * delta)
		if _driver_mesh:
			_driver_mesh.rotation.z = _visual_root.rotation.z

	if _steering_wheel:
		if _is_concept:
			_steering_wheel.rotation.y = lerp(_steering_wheel.rotation.y, steering * 2.1, 10.0 * delta)
		else:
			_steering_wheel.rotation.z = lerp(_steering_wheel.rotation.z, steering * 2.4, 10.0 * delta)

	current_gear = clampi(1 + int(speed_kmh / 34.0), 1, 5)
	if _engine_player.playing:
		var gear_mod := fmod(speed_kmh, 34.0) / 34.0
		var pitch := 0.70 + (speed_kmh / 185.0) * 0.65 + gear_mod * 0.55
		_engine_player.pitch_scale = clampf(pitch, 0.66, 2.2)

	# Speed-based FOV punch for visceral driving feel!
	var want_fov := lerpf(60.0, 74.0, clampf(speed_kmh / 170.0, 0.0, 1.0))
	tp_cam.fov = lerpf(tp_cam.fov, want_fov, 4.0 * delta)

	if _shake_amt > 0.002:
		_shake_amt = maxf(0.0, _shake_amt - delta * 0.85)
		fp_cam.h_offset = randf_range(-_shake_amt, _shake_amt)
		fp_cam.v_offset = randf_range(-_shake_amt, _shake_amt)
		tp_cam.h_offset = fp_cam.h_offset * 0.85
		tp_cam.v_offset = fp_cam.v_offset * 0.85
	else:
		fp_cam.h_offset = 0.0
		fp_cam.v_offset = 0.0
		tp_cam.h_offset = 0.0
		tp_cam.v_offset = 0.0

	if not first_person:
		var anchor := global_position + Vector3(0, _bounds_sz.y * 0.85, 0)
		var back_d := _bounds_sz.z * 1.48 if vehicle_id != "bike" else 4.2
		var cam_h := clampf(_bounds_sz.y * 1.52, 2.05, 5.2)
		var desired := global_position - global_transform.basis.z * back_d + Vector3(0, cam_h, 0)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(anchor, desired, 1, [get_rid()]))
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

	# Graph-based intersection turning (no teleport-wrapping at edges!)
	var target_lp := TrafficGraph.lane_point(_target_node_x, _target_node_z, traffic_axis, traffic_dir)
	var dist_node := Vector2(pos.x - _target_node_x, pos.z - _target_node_z).length()
	if dist_node < 8.5:
		var nxt := TrafficGraph.next_grid_node(_target_node_x, _target_node_z, traffic_axis, traffic_dir)
		var old_axis := traffic_axis
		traffic_axis = str(nxt["axis"])
		traffic_dir = float(nxt["dir"])
		_target_node_x = float(nxt["tx"])
		_target_node_z = float(nxt["tz"])
		_turning_sig = 0 if old_axis == traffic_axis else (1 if randf() > 0.5 else -1)
	elif dist_node < 22.0 and dist_node > 10.5:
		if traffic_axis == "x" and sig != 2:
			stop_now = true
		elif traffic_axis == "z" and sig != 0:
			stop_now = true

	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.9, 0) + fwd * (_bounds_sz.z * 0.5 + 0.4), pos + Vector3(0, 0.9, 0) + fwd * 12.0, 1 | 2 | 4, [get_rid()])
	if not space.intersect_ray(q).is_empty():
		stop_now = true

	var blink_on := (_turning_sig != 0) and (fmod(Time.get_ticks_msec() * 0.003, 1.0) > 0.5)
	if _blinker_l: _blinker_l.visible = blink_on and _turning_sig < 0
	if _blinker_r: _blinker_r.visible = blink_on and _turning_sig > 0

	target_lp = TrafficGraph.lane_point(_target_node_x, _target_node_z, traffic_axis, traffic_dir)
	var to_t := target_lp - pos
	to_t.y = 0
	var local_dir := global_transform.basis.inverse() * to_t.normalized()
	var steer_val := clampf(atan2(local_dir.x, local_dir.z) * 1.4, -0.40, 0.40)
	steering = lerp(steering, steer_val, 6.0 * delta)

	for bb in _brake_bars:
		bb.visible = stop_now or GameState.is_night
	if stop_now:
		engine_force = 0.0
		brake = 30.0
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

	# REAL POLICE TACTICS: Brake near player -> swing doors open -> officers disembark!
	if dist < 13.5:
		engine_force = 0.0
		brake = 34.0
		steering = lerp(steering, 0.0, 5.0 * delta)
		if speed_kmh < 10.0 and not _officers_disembarked:
			_disembark_wait += delta
			if _disembark_wait > 0.45:
				_disembark_officers()
		return

	var local_dir := global_transform.basis.inverse() * to_t.normalized()
	var steer_val := clampf(atan2(local_dir.x, local_dir.z) * 1.4, -0.46, 0.46)
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 1.0, 0)
	var fwd := global_transform.basis.z
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(origin + fwd * 2.4, origin + fwd * 11.0, 1, [get_rid()])).is_empty():
		var ql := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + fwd.rotated(Vector3.UP, 0.65) * 9.5, 1, [get_rid()]))
		var qr := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + fwd.rotated(Vector3.UP, -0.65) * 9.5, 1, [get_rid()]))
		if ql.is_empty(): steer_val = 0.46
		elif qr.is_empty(): steer_val = -0.46

	steering = lerp(steering, steer_val, 5.2 * delta)
	engine_force = max_engine_force * 0.85 if speed_kmh < 102.0 else 0.0
	brake = 0.0
	if speed_kmh < 2.0:
		_stuck_timer += delta
		if _stuck_timer > 2.2:
			_stuck_timer = 0.0
			linear_velocity = -global_transform.basis.z * 6.5
	else:
		_stuck_timer = 0.0
