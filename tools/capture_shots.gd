extends SceneTree

var _out_dir := "/home/antigravity/sunbay_city/tools/screenshots_v11"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	call_deferred("_run_all")


func _wait(n: int) -> void:
	for _i in range(n):
		await process_frame


func _save(name: String) -> void:
	await _wait(6)
	var img := root.get_texture().get_image()
	var path := _out_dir.path_join(name)
	img.save_png(path)
	print("SHOT SAVED: " + path)


func _run_all() -> void:
	change_scene_to_file("res://scenes/main_world.tscn")
	await _wait(18)
	var gs = root.get_node("GameState")
	var w := current_scene

	# 1) Volumetric Sunset Sky Main Menu over coastal bay & skyline!
	gs.time_mode = 2  # SUNSET!
	gs.time_of_day = 17.65
	await _wait(8)
	await _save("01_sunset_menu.png")

	w.hud._menu_root.visible = false
	w.hud._hud_root.visible = true
	gs.game_started = true
	w._menu_cam.current = false
	w.foot_player.set_active(true)

	# 2) On-foot outside fixed garages, mission beacon visible ahead + ammo badge!
	w.foot_player.global_position = Vector3(-11.0, 0.25, 40.6)
	w.foot_player.rotation_degrees = Vector3(0, -18, 0)
	w.foot_player.camera.rotation_degrees = Vector3(-1, 0, 0)
	await _save("02_onfoot_mission_sunset.png")

	# 3) FP Cockpit LEFT TURN TEST in TURBO COUPE (real street sedan with sleek hood, A-pillars, mirrors & CCW wheel)!
	var coupe = gs.vehicles[1]
	coupe.global_position = Vector3(-8.0, 0.55, 36.0)
	coupe.rotation_degrees = Vector3(0, 90, 0)
	w.foot_player.set_active(false)
	coupe.enter_vehicle()
	coupe.set_camera_mode(true)
	coupe.touch_steer = 1.0  # Pressing LEFT arrow!
	await _wait(22)
	await _save("03_fp_left_turn_hood.png")

	# 4) TP Driving with LIVE throttle + SOFT DRIFT Tire Smoke & Sunset Skyline!
	coupe.set_camera_mode(false)
	coupe.global_position = Vector3(-16.0, 0.55, 36.0)
	coupe.rotation_degrees = Vector3(0, 90, 0)
	coupe.touch_gas = true
	coupe.touch_steer = 0.03
	coupe.touch_drift = true
	coupe._tire_smoke_l.emitting = true
	coupe._tire_smoke_r.emitting = true
	await _wait(18)
	await _save("04_tp_sunset_drift_signal.png")

	# 5) NIGHT MODE with Dynamic Streetlights, Car Headlights, Glowing Traffic Signals & Pinpoint Stars!
	gs.time_mode = 3  # NIGHT
	gs.time_of_day = 22.8
	coupe.touch_gas = false
	coupe.touch_drift = false
	coupe.touch_steer = 0.0
	coupe.linear_velocity = Vector3.ZERO
	coupe.set_camera_mode(true)
	coupe.global_position = Vector3(12.0, 0.55, 36.0)
	coupe.rotation_degrees = Vector3(0, 90, 0)
	await _wait(10)
	await _save("05_night_headlights_signals.png")

	# 6) Daylight Waterfront Bay + Coast Bike + Palm-Free Pier Railings + Clean Minimap!
	gs.time_mode = 1  # DAY
	gs.time_of_day = 13.0
	gs.add_wanted(2)
	coupe.exit_vehicle()
	w.foot_player.global_position = Vector3(23.0, 0.55, -80.0)
	w.foot_player.rotation_degrees = Vector3(0, -18, 0)
	w.foot_player.camera.rotation_degrees = Vector3(-5, 0, 0)
	w.foot_player.cycle_weapon()
	await _wait(8)
	await _save("06_day_water_pier.png")

	print("ALL V1.1 SUNBAY SHOTS CAPTURED!")
	quit(0)
