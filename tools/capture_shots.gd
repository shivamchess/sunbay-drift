extends SceneTree

var _out_dir := "/home/antigravity/sunbay_city/tools/screenshots"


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
	await _wait(20)
	# 1) Live Main Menu sweeping coastal skyline & reflective bay water
	await _save("01_main_menu.png")

	var gs = root.get_node("GameState")
	var w := current_scene
	w.hud._menu_root.visible = false
	w.hud._hud_root.visible = true
	gs.game_started = true
	w._menu_cam.current = false
	w.foot_player.set_active(true)

	# 2) On-foot right outside open house garage holding Pistol, seeing Race Car + Sport Bike + Shadows!
	w.foot_player.global_position = Vector3(-11.0, 0.25, 39.2)
	w.foot_player.rotation_degrees = Vector3(0, -14, 0)
	w.foot_player.camera.rotation_degrees = Vector3(-6, 0, 0)
	await _save("02_garage_and_bike.png")

	# 3) First-Person Cockpit Driving inside the red Race Car exiting onto Palm Drive!
	var race_car = gs.vehicles[0]
	race_car.global_position = Vector3(-8.0, 0.55, 36.0)
	race_car.rotation_degrees = Vector3(0, 90, 0)
	w.foot_player.set_active(false)
	race_car.enter_vehicle()
	race_car.set_camera_mode(true)
	race_car.touch_steer = 0.25
	await _wait(8)
	await _save("03_fp_cockpit_driving.png")

	# 4) Third-Person Chase Cam driving downtown between skyscrapers!
	race_car.set_camera_mode(false)
	race_car.global_position = Vector3(0.0, 0.6, -24.0)
	race_car.rotation_degrees = Vector3(0, 0, 0)
	await _wait(8)
	await _save("04_tp_driving_downtown.png")

	# 5) Coastal Bay Water Reflections + Pier + Police Cruiser + 2 Wanted Stars!
	race_car.exit_vehicle()
	gs.add_wanted(2)
	w.foot_player.global_position = Vector3(26.0, 0.55, -83.0)
	w.foot_player.rotation_degrees = Vector3(0, 12, 0)
	w.foot_player.camera.rotation_degrees = Vector3(-8, 0, 0)
	w.foot_player.cycle_weapon()  # SMG
	await _save("05_water_and_police.png")

	# 6) Street Truck & Sport Bike showcase on Palm Drive
	w.foot_player.global_position = Vector3(-28.0, 0.5, 43.0)
	w.foot_player.rotation_degrees = Vector3(0, -118, 0)
	w.foot_player.camera.rotation_degrees = Vector3(-6, 0, 0)
	w.foot_player.cycle_weapon()  # Shotgun
	await _save("06_truck_and_shotgun.png")

	print("ALL SUNBAY SCREENSHOTS CAPTURED!")
	quit(0)
