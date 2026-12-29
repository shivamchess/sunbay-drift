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


func _ray_test(label: String, origin: Vector3, target: Vector3, expect_hit: bool) -> void:
	var sp := _world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, target, 1 | 2 | 8)
	var hit := sp.intersect_ray(q)
	var ok := (not hit.is_empty()) == expect_hit
	print("COLLIDE [", "PASS" if ok else "FAIL", "] ", label, " hit=", not hit.is_empty(), (" at=" + str(hit["position"])) if not hit.is_empty() else "")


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
		_cam.fov = 58.0
		_cam.far = 720.0
		_world.add_child(_cam)
		_step = 1
		_f = 0
	elif _step == 1 and _f >= 6:
		# Automated collider audit across buildings, poles, trees, bushes, metro, gas station driveway!
		_ray_test("Glass Skyscraper", Vector3(-12, 2.0, -34), Vector3(-12, 2.0, -60), true)
		_ray_test("Street Lamp Pole", Vector3(-23.05, 1.0, 24.0), Vector3(-23.05, 1.0, 31.0), true)
		_ray_test("Palm Trunk", Vector3(-14.0, 1.0, -92.0), Vector3(-14.0, 1.0, -98.5), true)
		_ray_test("Fern Bush", Vector3(-16.0 + 1.4, 0.5, 41.0 + 0.9), Vector3(-16.0 + 1.4, 0.5, 46.5 + 0.9), true)
		_ray_test("Round Bush", Vector3(-16.0, 0.6, 41.0), Vector3(-16.0, 0.6, 46.5), true)
		_ray_test("Park Bench", Vector3(-18.0, 0.5, -89.5), Vector3(-18.0, 0.5, -94.5), true)
		_ray_test("Jersey Barrier", Vector3(-126.0, 0.7, 43.0), Vector3(-126.0, 0.7, 50.0), true)
		_ray_test("Metro Station Pylon", Vector3(-10.0, 2.0, -16.0), Vector3(10.0, 2.0, -16.0), true)
		_ray_test("Gas Station Open Driveway", Vector3(124.0, 1.8, -42.0), Vector3(124.0, 1.8, -66.0), false)
		_ray_test("Plaza Bollard", Vector3(-12.0, 0.5, -88.0), Vector3(-12.0, 0.5, -93.0), true)
		print("DRAW CALLS:", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		_gs.set("crashes", 0)
		_gs.set("time_mode", 2)
		_gs.set("time_of_day", 17.15)
		_snap("01_v31_menu_sunset.png", 2)
	elif _step == 2 and _f >= 2:
		var hud: Node = _world.get("hud")
		if hud:
			hud.get("_menu_root").visible = false
			hud.get("_hud_root").visible = true
		_gs.set("game_started", true)
		_gs.set("crashes", 0)
		var mc := _world.get("_menu_cam") as Camera3D
		if mc: mc.current = false
		var fp: Node3D = _gs.get("foot_player")
		if fp:
			fp.global_position = Vector3(-9.8, 0.24, 44.2)
			fp.call("set_yaw", 0.25)
			fp.call("set_active", true)
		_step = 3
		_f = 0
	elif _step == 3 and _f >= 6:
		_snap("02_v31_mobile_hud_onfoot.png", 4)
	elif _step == 4 and _f >= 1:
		# Automated JUMP physics verification!
		var fp: Node3D = _gs.get("foot_player")
		if fp:
			_jump_start_y = fp.global_position.y
			_jump_peak_y = _jump_start_y
			fp.call("jump")
		_step = 5
		_f = 0
	elif _step == 5:
		var fp: Node3D = _gs.get("foot_player")
		if fp and fp.global_position.y > _jump_peak_y:
			_jump_peak_y = fp.global_position.y
		if _f == 6:
			_snap("03_v31_player_midjump.png", 6)
	elif _step == 6 and _f >= 2:
		var delta_h := _jump_peak_y - _jump_start_y
		print("JUMP [", "PASS" if delta_h >= 0.85 else "FAIL", "] start_y=", snappedf(_jump_start_y, 0.01), " peak_y=", snappedf(_jump_peak_y, 0.01), " height=", snappedf(delta_h, 0.01), "m")
		var fp: Node3D = _gs.get("foot_player")
		if fp: fp.call("set_active", false)
		for v in _gs.get("vehicles"):
			if is_instance_valid(v) and v.get("vehicle_id") == "concept":
				v.global_position = Vector3(-3.4, 0.25, 36.0)
				v.rotation_degrees = Vector3(0, 180, 0)
				v.set("_spawn_grace", 1.2)
				v.set("linear_velocity", Vector3(0, 0, -18.0))
				v.set("_prev_vel", Vector3(0, 0, -18.0))
				v.call("enter_vehicle")
				v.call("set_camera_mode", false)
				break
		_step = 7
		_f = 0
	elif _step == 7 and _f >= 6:
		_snap("04_v31_driving_pedals.png", 8)
	elif _step == 8 and _f >= 2:
		var av: Node3D = _gs.get("active_vehicle")
		if av: av.call("exit_vehicle", true)
		var hud: Node = _world.get("hud")
		if hud and hud.get("_enter_btn"): hud.get("_enter_btn").visible = false
		_gs.set("time_mode", 2)
		_gs.set("time_of_day", 17.15)
		_cam.current = true
		# Waterfront shot facing South-West across open bay toward piers, yachts & skyscrapers to verify Planar Reflections!
		_cam.look_at_from_position(Vector3(-42.0, 5.2, -162.0), Vector3(-6.0, 4.0, -56.0), Vector3.UP)
		_step = 9
		_f = 0
	elif _step == 9 and _f >= 6:
		_snap("05_v31_bay_planar_reflection.png", 10)
	elif _step == 10 and _f >= 2:
		_gs.set("time_mode", 1)
		_gs.set("time_of_day", 13.0)
		_cam.look_at_from_position(Vector3(-125.0, 96.0, -210.0), Vector3(10.0, 8.0, 32.0), Vector3.UP)
		_step = 11
		_f = 0
	elif _step == 11 and _f >= 5:
		_snap("06_v31_aerial_hills_skyline.png", 12)
	elif _step == 12:
		print("VERIFY ALL DONE")
		quit(0)
		return true
	return false
