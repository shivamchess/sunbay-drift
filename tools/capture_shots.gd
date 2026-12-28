extends SceneTree

var _out_dir := "/home/antigravity/shivamchess/sunbay-drift/tools/shots_v2"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	call_deferred("_run_all")


func _wait(n: int) -> void:
	for _i in range(n):
		await process_frame


func _save(nm: String) -> void:
	await _wait(4)
	var img := root.get_texture().get_image()
	var path := _out_dir.path_join(nm)
	img.save_png(path)
	print("SHOT SAVED: " + path)


func _run_all() -> void:
	change_scene_to_file("res://scenes/main_world.tscn")
	await _wait(12)
	var gs = root.get_node("GameState")
	var w := current_scene

	# 1) Golden sunset main menu showcasing HD CarConcept, GT3 Race, Sport Bike & downtown skyline
	gs.time_mode = 2
	gs.time_of_day = 17.55
	await _wait(3)
	await _save("01_menu_sunset.png")

	# Start gameplay
	w.hud._menu_root.visible = false
	w.hud._hud_root.visible = true
	gs.game_started = true
	w._menu_cam.current = false
	w.foot_player.set_active(true)

	# 2) On-foot 3P animated Soldier.glb walking toward Apex Concept + Red Sport Bike!
	w.foot_player.global_position = Vector3(-11.5, 0.25, 40.5)
	w.foot_player.set_yaw(PI)  # Face South (+Z) toward vehicles
	w.foot_player.set_camera_mode(false)
	w.foot_player.move_vec = Vector2(0, -0.6)
	await _wait(8)
	await _save("02_onfoot_3p_walk.png")
	w.foot_player.move_vec = Vector2.ZERO

	# 3) On-foot 1P downtown skyline view past walking NPCs & crosswalks
	w.foot_player.global_position = Vector3(-10.0, 0.25, 38.0)
	w.foot_player.set_yaw(0.18)
	w.foot_player.set_camera_mode(true)
	await _save("03_onfoot_1p_downtown.png")

	# 4) Enter APEX CONCEPT (CarConcept.glb) in 3P chase view drifting down Palm Drive!
	var concept = gs.vehicles[0]
	concept.global_position = Vector3(-10.0, 0.25, 36.0)
	concept.rotation_degrees = Vector3(0, 90, 0)
	w.foot_player.set_active(false)
	concept.enter_vehicle()
	concept.set_camera_mode(false)
	concept.touch_gas = 1.0
	concept.touch_drift = true
	concept._tire_smoke_l.emitting = true
	concept._tire_smoke_r.emitting = true
	await _wait(12)
	await _save("04_concept_3p_drift.png")

	# 5) APEX CONCEPT real 1P interior cockpit!
	concept.touch_gas = 0.0
	concept.touch_drift = false
	concept.linear_velocity = Vector3.ZERO
	concept.touch_steer = 0.8
	concept.set_camera_mode(true)
	concept.global_position = Vector3(8.0, 0.25, 36.0)
	concept.rotation_degrees = Vector3(0, 90, 0)
	await _wait(6)
	await _save("05_concept_1p_cockpit.png")

	# 6) Night mode with HDRI night sky, streetlamps, headlights & glowing police strobes!
	gs.time_mode = 3
	gs.time_of_day = 22.8
	gs.add_wanted(2)
	concept.touch_steer = 0.0
	concept.set_camera_mode(false)
	await _wait(6)
	await _save("06_night_police_lights.png")

	# 7) Daylight waterfront beach, wood-plank pier, yachts, lifeguard tower & Coast R6 bike!
	gs.time_mode = 1
	gs.time_of_day = 13.0
	gs.clear_wanted()
	concept.exit_vehicle()
	w.foot_player.global_position = Vector3(23.5, 0.35, -80.5)
	w.foot_player.set_yaw(0.12)
	w.foot_player.set_camera_mode(false)
	await _save("07_day_beach_pier_bike.png")

	# 8) Wide aerial overview of downtown coastal skyscrapers, crosswalks, villas & ocean!
	var aerial := Camera3D.new()
	aerial.fov = 58.0
	aerial.far = 420.0
	w.add_child(aerial)
	aerial.look_at_from_position(Vector3(-56.0, 48.0, -118.0), Vector3(4.0, 12.0, -12.0), Vector3.UP)
	aerial.current = true
	w.hud._hud_root.visible = false
	await _save("08_aerial_city_overview.png")

	print("ALL V2.0 SHOTS CAPTURED!")
	quit(0)
