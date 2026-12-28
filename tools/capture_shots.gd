extends SceneTree

var _out_dir := "/home/antigravity/shivamchess/sunbay-drift/screenshots"
var _step := 0
var _f := 0
var _busy := false
var _world: Node3D
var _cam: Camera3D
var _gs: Node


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


func _hide_enter_prompt() -> void:
	var hud: Node = _world.get("hud")
	if hud and hud.get("_enter_btn"):
		hud.get("_enter_btn").visible = false


func _process(_delta: float) -> bool:
	if _busy:
		return false
	_f += 1
	if _step == 0:
		_gs = root.get_node_or_null("GameState")
		if not _gs:
			var gs_s := load("res://scripts/game_state.gd") as Script
			_gs = gs_s.new()
			_gs.name = "GameState"
			root.add_child(_gs)
		_world = load("res://scenes/main_world.tscn").instantiate() as Node3D
		root.add_child(_world)
		_cam = Camera3D.new()
		_cam.fov = 58.0
		_cam.far = 650.0
		_world.add_child(_cam)
		_step = 1
		_f = 0
	elif _step == 1 and _f >= 6:
		_gs.set("crashes", 0)
		_gs.set("time_mode", 2)
		_gs.set("time_of_day", 17.15)
		_snap("01_menu_sunset.png", 2)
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
			fp.set("move_vec", Vector2(0.0, -0.55))
		_step = 3
		_f = 0
	elif _step == 3 and _f >= 6:
		_snap("02_onfoot_3p_grass_plaza.png", 4)
	elif _step == 4 and _f >= 2:
		var fp: Node3D = _gs.get("foot_player")
		if fp: fp.set("move_vec", Vector2.ZERO)
		for v in _gs.get("vehicles"):
			if is_instance_valid(v) and v.get("vehicle_id") == "concept":
				# Look cleanly at the REAL driver-side left door swung open!
				v.global_position = Vector3(-12.5, 0.22, 49.5)
				v.rotation_degrees = Vector3(0, 180, 0)
				v.call("open_door", 0, true)
				v.set("_door_l_open", 1.0)
				_cam.current = true
				_hide_enter_prompt()
				# Car rotated 180 deg -> local +X (Left door) points to world -X!
				_cam.look_at_from_position(v.global_position + Vector3(-3.6, 1.48, -1.8), v.global_position + Vector3(-0.3, 0.85, 0.1), Vector3.UP)
				break
		_step = 5
		_f = 0
	elif _step == 5 and _f >= 4:
		_snap("03_car_door_open.png", 6)
	elif _step == 6 and _f >= 2:
		var fp: Node3D = _gs.get("foot_player")
		if fp: fp.call("set_active", false)
		for v in _gs.get("vehicles"):
			if is_instance_valid(v) and v.get("vehicle_id") == "concept":
				v.call("open_door", 0, false)
				v.set("_door_l_open", 0.0)
				v.global_position = Vector3(-3.4, 0.25, 36.0)
				v.rotation_degrees = Vector3(0, 180, 0)
				v.set("_spawn_grace", 1.2)
				v.set("linear_velocity", Vector3(0, 0, -21.0))
				v.set("_prev_vel", Vector3(0, 0, -21.0))
				v.set("touch_drift", true)
				v.call("enter_vehicle")
				v.call("set_camera_mode", false)
				break
		_step = 7
		_f = 0
	elif _step == 7 and _f >= 6:
		_snap("04_driving_radial_hud.png", 8)
	elif _step == 8 and _f >= 2:
		var av: Node3D = _gs.get("active_vehicle")
		if av:
			av.set("touch_drift", false)
			av.call("exit_vehicle", true)
		_hide_enter_prompt()
		var ms: Node3D = _gs.get("metro_system")
		if ms:
			ms.set("_train_s", float(ms.get("_stop_s_list")[0]) - 6.0)
			ms.set("_train_speed", 3.0)
			ms.call("_update_train_pose", 0.0)
		_gs.set("time_mode", 1)
		_gs.set("time_of_day", 13.0)
		_cam.current = true
		# Unobstructed open-avenue view straight down Z=-24 into Downtown Metro Station & arriving train!
		_cam.look_at_from_position(Vector3(-34.0, 12.8, -24.0), Vector3(0.0, 10.2, -24.0), Vector3.UP)
		_step = 9
		_f = 0
	elif _step == 9 and _f >= 4:
		_snap("05_metro_station_train.png", 10)
	elif _step == 10 and _f >= 2:
		_hide_enter_prompt()
		_cam.look_at_from_position(Vector3(-118.0, 2.3, 18.0), Vector3(-128.0, 1.1, 6.0), Vector3.UP)
		_step = 11
		_f = 0
	elif _step == 11 and _f >= 4:
		_snap("06_central_park_3d_grass.png", 12)
	elif _step == 12 and _f >= 2:
		_hide_enter_prompt()
		# Wide unobstructed shot of Construction Site + yellow excavator + scaffolding + barriers + workers
		_cam.look_at_from_position(Vector3(-104.0, 7.6, 36.0), Vector3(-130.0, 4.5, 64.0), Vector3.UP)
		_step = 13
		_f = 0
	elif _step == 13 and _f >= 4:
		_snap("07_construction_site.png", 14)
	elif _step == 14 and _f >= 2:
		_hide_enter_prompt()
		_gs.set("time_mode", 3)
		_gs.set("time_of_day", 22.4)
		_gs.set("wanted_level", 2)
		for v in _gs.get("police_vehicles"):
			if is_instance_valid(v) and v.get("vehicle_id") == "police":
				v.global_position = Vector3(12.0, 0.25, 34.0)
				v.rotation_degrees = Vector3(0, -110, 0)
				v.set("linear_velocity", Vector3.ZERO)
				v.call("_disembark_officers")
				_cam.look_at_from_position(Vector3(3.5, 2.4, 28.5), Vector3(12.0, 1.3, 34.0), Vector3.UP)
				break
		_step = 15
		_f = 0
	elif _step == 15 and _f >= 5:
		_snap("08_night_police_dispatch.png", 16)
	elif _step == 16 and _f >= 2:
		_hide_enter_prompt()
		_gs.set("time_mode", 2)
		_gs.set("time_of_day", 17.15)
		var cc: Node3D = null
		for v in _gs.get("vehicles"):
			if is_instance_valid(v) and v.get("vehicle_id") == "concept":
				cc = v
				break
		var npcs: Array = _gs.get("npcs")
		var npc0: Node3D = npcs[0] if not npcs.is_empty() else null
		if cc and npc0:
			cc.global_position = Vector3(-4.0, 0.24, 34.0)
			cc.rotation_degrees = Vector3(0, 180, 0)
			cc.set("linear_velocity", Vector3.ZERO)
			cc.set("hull_hp", 36.0)
			cc.set("_hood_pop", 0.95)
			cc.get("_smoke_fx").emitting = true
			cc.call("_deform_at_world_point", cc.global_position + cc.global_transform.basis.z * 2.0 + Vector3(0, 0.65, 0), -cc.global_transform.basis.z, 20.0)
			npc0.global_position = cc.global_position + Vector3(-1.8, 0.24, -4.0)
			npc0.call("apply_vehicle_hit", Vector3(-2.0, 0.0, -14.0), 140.0, npc0.global_position + Vector3(0, 0.9, 0))
			_cam.look_at_from_position(Vector3(-10.2, 2.5, 29.0), Vector3(-4.0, 0.85, 32.0), Vector3.UP)
		_step = 17
		_f = 0
	elif _step == 17 and _f >= 8:
		_snap("09_crash_crush_ragdoll.png", 18)
	elif _step == 18 and _f >= 2:
		_hide_enter_prompt()
		_gs.set("time_mode", 1)
		_gs.set("time_of_day", 13.0)
		_cam.look_at_from_position(Vector3(-140.0, 132.0, 198.0), Vector3(0.0, 4.0, 10.0), Vector3.UP)
		_step = 19
		_f = 0
	elif _step == 19 and _f >= 4:
		_snap("10_aerial_expanded_city.png", 20)
	elif _step == 20:
		print("ALL DONE")
		quit(0)
		return true
	return false
