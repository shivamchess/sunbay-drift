extends SceneTree

var _out_dir := "/home/antigravity/shivamchess/sunbay-drift/screenshots"
var _step := 0
var _f := 0
var _busy := false
var _world: Node3D
var _cam: Camera3D
var _gs: Node
var _jump_start_y := 0.0
var _jump_peak_y := 0.0


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)


func _snap(fname: String, next_step: int) -> void:
	_busy = true
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img:
		img.save_png(_out_dir + "/" + fname)
		print("SAVED: ", fname, " (", img.get_width(), "x", img.get_height(), ")")
	_f = 0
	_step = next_step
	_busy = false


func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D: return n
	for c in n.get_children():
		var r := _find_skel(c)
		if r: return r
	return null


func _ray_test(label: String, origin: Vector3, target: Vector3, expect_hit: bool) -> void:
	var sp := _world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, target, 1 | 2 | 8)
	var hit := sp.intersect_ray(q)
	var ok := (not hit.is_empty()) == expect_hit
	print("COLLIDE [", "PASS" if ok else "FAIL", "] ", label, " hit=", not hit.is_empty())


func _process(_delta: float) -> bool:
	if _busy:
		return false
	_f += 1

	if _step == 0:
		_gs = root.get_node_or_null("GameState")
		if not _gs:
			_gs = load("res://scripts/game_state.gd").new()
			_gs.name = "GameState"
			root.add_child(_gs)
		_world = load("res://scenes/main_world.tscn").instantiate() as Node3D
		root.add_child(_world)
		_cam = Camera3D.new()
		_cam.fov = 56.0
		_cam.far = 720.0
		_world.add_child(_cam)
		_step = 1
		_f = 0
	elif _step == 1 and _f >= 6:
		# Driver head roof-clearance audit across vehicle classes!
		for v in _gs.get("vehicles"):
			if not is_instance_valid(v): continue
			var vid := str(v.get("vehicle_id"))
			if vid not in ["concept", "race", "sports", "police", "suv"]: continue
			var dm: Node3D = v.get("_driver_mesh")
			var bsz: Vector3 = v.get("_bounds_sz")
			if dm:
				var sk := _find_skel(dm)
				if sk:
					var hbi := -1
					for bi in range(sk.get_bone_count()):
						var bn := sk.get_bone_name(bi)
						if "HeadTop_End" in bn:
							hbi = bi
							break
						elif hbi == -1 and bn.ends_with("Head"):
							hbi = bi
					if hbi >= 0:
						var head_y: float = sk.to_global(sk.get_bone_global_pose(hbi).origin).y - v.global_position.y
						var ok := head_y <= bsz.y * 0.92
						print("DRIVER [", "PASS" if ok else "FAIL", "] ", v.get("display_name"), " head_y=", snappedf(head_y, 0.01), "m roof_y=", snappedf(bsz.y, 0.01), "m")

		# Regression collider audit
		_ray_test("Glass Skyscraper", Vector3(-12, 2.0, -34), Vector3(-12, 2.0, -60), true)
		_ray_test("Street Lamp Pole", Vector3(-23.05, 1.0, 24.0), Vector3(-23.05, 1.0, 31.0), true)
		_ray_test("Palm Trunk", Vector3(-14.0, 1.0, -92.0), Vector3(-14.0, 1.0, -98.5), true)
		_ray_test("Gas Station Open Driveway", Vector3(124.0, 1.8, -42.0), Vector3(124.0, 1.8, -66.0), false)
		print("DRAW CALLS:", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))

		_gs.set("time_mode", 2)
		_gs.set("time_of_day", 17.15)
		_snap("01_v32_menu_sunset_aces.png", 2)
	elif _step == 2 and _f >= 2:
		var hud: Node = _world.get("hud")
		if hud:
			hud.get("_menu_root").visible = false
			hud.get("_hud_root").visible = true
		_gs.set("game_started", true)
		var mc := _world.get("_menu_cam") as Camera3D
		if mc: mc.current = false
		var fp: Node3D = _gs.get("foot_player")
		if fp:
			fp.global_position = Vector3(-9.8, 0.24, 44.2)
			fp.call("set_active", true)
			_jump_start_y = fp.global_position.y
			_jump_peak_y = _jump_start_y
			fp.call("jump")
		_step = 3
		_f = 0
	elif _step == 3:
		var fp: Node3D = _gs.get("foot_player")
		if fp and fp.global_position.y > _jump_peak_y:
			_jump_peak_y = fp.global_position.y
		if _f >= 12:
			var dh := _jump_peak_y - _jump_start_y
			print("JUMP [", "PASS" if dh >= 0.85 else "FAIL", "] height=", snappedf(dh, 0.01), "m")
			if fp: fp.call("set_active", false)
			for v in _gs.get("vehicles"):
				if is_instance_valid(v) and v.get("vehicle_id") == "concept":
					v.global_position = Vector3(-12.5, 0.25, 49.5)
					v.rotation_degrees = Vector3(0, 180, 0)
					v.set("_spawn_grace", 2.0)
					v.call("enter_vehicle")
					v.call("set_camera_mode", false)
					_cam.current = true
					# Close-up 3/4 view inspecting CarConcept canopy roof & seated driver!
					_cam.look_at_from_position(Vector3(-9.2, 1.85, 52.8), Vector3(-12.5, 0.90, 49.5), Vector3.UP)
					break
			_step = 4
			_f = 0
	elif _step == 4 and _f >= 5:
		_snap("02_v32_driver_inside_carconcept.png", 5)
	elif _step == 5 and _f >= 2:
		var av: Node3D = _gs.get("active_vehicle")
		if av:
			av.global_position = Vector3(-3.4, 0.25, 36.0)
			av.rotation_degrees = Vector3(0, 180, 0)
			av.set("_spawn_grace", 2.0)
			av.set("linear_velocity", Vector3(0, 0, -40.0))  # 144 km/h for motion blur + squat!
			av.set("_prev_vel", Vector3(0, 0, -40.0))
			av.set("_susp_pitch", -0.055)
			av.get("tp_cam").current = true
		_step = 6
		_f = 0
	elif _step == 6 and _f >= 5:
		_snap("03_v32_highspeed_motion_blur_susp.png", 7)
	elif _step == 7 and _f >= 2:
		var av: Node3D = _gs.get("active_vehicle")
		if av:
			av.set("linear_velocity", Vector3.ZERO)
			av.set("_prev_vel", Vector3.ZERO)
			av.global_position = Vector3(-12.5, 0.25, 38.0)
			av.rotation_degrees = Vector3(0, 165, 0)
			av.call("exit_vehicle", true)
		var hud: Node = _world.get("hud")
		if hud and hud.get("_enter_btn"): hud.get("_enter_btn").visible = false
		_gs.set("time_mode", 3)
		_gs.set("time_of_day", 22.4)
		_cam.current = true
		# Nighttime downtown avenue shot showing neon bloom, volumetric lamp cones, wet puddle reflections & steam!
		_cam.look_at_from_position(Vector3(-8.5, 3.6, 56.0), Vector3(-6.0, 6.2, -16.0), Vector3.UP)
		_step = 8
		_f = 0
	elif _step == 8 and _f >= 8:
		_snap("04_v32_night_neon_volumetrics.png", 9)
	elif _step == 9 and _f >= 2:
		_gs.set("time_mode", 2)
		_gs.set("time_of_day", 17.15)
		_cam.look_at_from_position(Vector3(-42.0, 5.2, -162.0), Vector3(-6.0, 4.0, -56.0), Vector3.UP)
		_step = 10
		_f = 0
	elif _step == 10 and _f >= 6:
		_snap("05_v32_bay_glass_reflections.png", 11)
	elif _step == 11 and _f >= 2:
		_gs.set("time_mode", 1)
		_gs.set("time_of_day", 13.0)
		_cam.look_at_from_position(Vector3(-125.0, 96.0, -210.0), Vector3(10.0, 8.0, 32.0), Vector3.UP)
		_step = 12
		_f = 0
	elif _step == 12 and _f >= 5:
		_snap("06_v32_aerial_overview_v32.png", 13)
	elif _step == 13:
		print("VERIFY V32 ALL DONE")
		quit(0)
		return true
	return false
