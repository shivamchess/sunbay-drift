class_name FootPlayer
extends CharacterBody3D

signal nearby_vehicle_changed(veh: DrivableVehicle)
signal ammo_changed(weapon_name: String, ammo: int, max_ammo: int)
signal cam_mode_changed(is_fp: bool)

const WEAPONS := [
	{"name": "PISTOL", "path": "res://assets/models/guns/pistol.glb", "scale": 0.14, "dmg": 28.0, "rate": 0.24, "mag": 15, "sfx": "res://assets/audio/gun_pistol.wav", "pitch": 1.04, "spread": 0.010, "pellets": 1},
	{"name": "SMG", "path": "res://assets/models/guns/smg.glb", "scale": 0.095, "dmg": 18.0, "rate": 0.095, "mag": 32, "sfx": "res://assets/audio/gun_pistol.wav", "pitch": 1.26, "spread": 0.028, "pellets": 1},
	{"name": "SHOTGUN", "path": "res://assets/models/guns/shotgun.glb", "scale": 0.09, "dmg": 19.0, "rate": 0.56, "mag": 8, "sfx": "res://assets/audio/gun_shotgun.wav", "pitch": 0.96, "spread": 0.062, "pellets": 5},
]

var camera: Camera3D
var tp_camera: Camera3D
var first_person: bool = false  # Default GTA-style 3P over-the-shoulder so real walking animations shine!
var active: bool = false
var nearby_veh: DrivableVehicle = null
var move_vec: Vector2 = Vector2.ZERO
var firing_held: bool = false

var _yaw: float = 0.0
var _pitch: float = -0.06
var _gun_mount: Node3D
var _gun_models: Array[Node3D] = []
var _tp_gun_models: Array[Node3D] = []
var _muzzle_flash: MeshInstance3D
var _muzzle_light: OmniLight3D
var _fire_cd: float = 0.0
var _recoil_kick: float = 0.0
var _reload_timer: float = 0.0
var _ammo := [15, 32, 8]
var _mouse_look: bool = false
var _bob_t: float = 0.0

# Real animated 3D character rig (Soldier.glb — Mixamo realistic humanoid!)
var _char_root: Node3D
var _anim: AnimationPlayer
var _cur_anim: String = ""


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 8

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.78
	col.shape = cap
	col.position = Vector3(0, 0.89, 0)
	add_child(col)

	# 1P eye camera
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.62, -0.08)
	camera.fov = 68.0
	camera.near = 0.05
	camera.far = 360.0
	add_child(camera)

	# 3P over-the-shoulder GTA-style camera
	tp_camera = Camera3D.new()
	tp_camera.fov = 62.0
	tp_camera.near = 0.08
	tp_camera.far = 360.0
	add_child(tp_camera)

	_build_animated_body()
	_build_fp_viewmodel()


func _build_animated_body() -> void:
	var ps := load("res://assets/models/chars/soldier.glb") as PackedScene
	if not ps:
		return
	_char_root = ps.instantiate() as Node3D
	# Mixamo Soldier.glb faces -Z naturally in Godot when idle/walking forward!
	_char_root.position = Vector3.ZERO
	_char_root.rotation_degrees = Vector3.ZERO
	add_child(_char_root)

	# Force LOOP_LINEAR on Idle/Walk/Run so player never freezes into a sliding statue!
	_anim = _find_anim(_char_root)
	if _anim:
		for nm in _anim.get_animation_list():
			var a := _anim.get_animation(nm)
			if a and nm.to_lower() in ["idle", "walk", "run"]:
				a.loop_mode = Animation.LOOP_LINEAR
		_play_anim("Idle", 1.0)

	# Attach real 3D weapon directly to the animated right hand bone for 3P shooting/walking!
	var sk := _find_skeleton(_char_root)
	if sk:
		var rhand := -1
		for i in range(sk.get_bone_count()):
			var bn := sk.get_bone_name(i).to_lower()
			if bn == "mixamorig_righthand" or (bn.contains("righthand") and not bn.contains("thumb") and not bn.contains("index") and not bn.contains("middle") and not bn.contains("ring") and not bn.contains("pinky")):
				rhand = i
				break
		if rhand >= 0:
			var ba := BoneAttachment3D.new()
			ba.bone_idx = rhand
			sk.add_child(ba)
			for i in range(WEAPONS.size()):
				var w: Dictionary = WEAPONS[i]
				var wps := load(w.path) as PackedScene
				var n := Node3D.new()
				if wps:
					var gi := wps.instantiate() as Node3D
					gi.scale = Vector3.ONE * (float(w.scale) * 145.0)
					gi.position = Vector3(-2.0, 9.0, 2.0)
					gi.rotation_degrees = Vector3(0, 90, -85)
					n.add_child(gi)
				n.visible = (i == GameState.active_weapon)
				ba.add_child(n)
				_tp_gun_models.append(n)


func _build_fp_viewmodel() -> void:
	_gun_mount = Node3D.new()
	_gun_mount.position = Vector3(0.24, -0.22, -0.46)
	camera.add_child(_gun_mount)

	for i in range(WEAPONS.size()):
		var w: Dictionary = WEAPONS[i]
		var ps := load(w.path) as PackedScene
		var node := Node3D.new()
		if ps:
			var inst := ps.instantiate() as Node3D
			inst.scale = Vector3.ONE * w.scale
			# Point barrel straight forward downrange (-Z)
			inst.rotation_degrees = Vector3(0, -90, 0) if i == 0 else Vector3(0, 90, 0)
			node.add_child(inst)
		node.visible = (i == GameState.active_weapon)
		_gun_mount.add_child(node)
		_gun_models.append(node)

	_muzzle_flash = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.28, 0.28)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.albedo_color = Color(1.0, 0.88, 0.42, 0.92)
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = fm
	_muzzle_flash.mesh = q
	_muzzle_flash.position = Vector3(0.0, 0.05, -0.36)
	_muzzle_flash.visible = false
	_gun_mount.add_child(_muzzle_flash)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.82, 0.45)
	_muzzle_light.light_energy = 4.5
	_muzzle_light.omni_range = 8.0
	_muzzle_light.position = Vector3(0, 0.06, -0.45)
	_muzzle_light.visible = false
	_gun_mount.add_child(_muzzle_light)


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_anim(c)
		if r:
			return r
	return null


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r:
			return r
	return null


func _play_anim(nm: String, spd: float) -> void:
	if not _anim:
		return
	_anim.speed_scale = clampf(spd, 0.5, 2.2)
	if _cur_anim == nm and _anim.is_playing():
		return
	if _anim.has_animation(nm):
		_cur_anim = nm
		_anim.play(nm, 0.18)


func set_active(v: bool) -> void:
	active = v
	visible = v
	collision_layer = 4 if v else 0
	if v:
		_yaw = rotation.y
		set_camera_mode(first_person)
		_emit_ammo()
	else:
		firing_held = false
		nearby_veh = null
		nearby_vehicle_changed.emit(null)


func set_yaw(yaw_rad: float) -> void:
	_yaw = yaw_rad
	rotation.y = yaw_rad


func toggle_camera() -> void:
	set_camera_mode(not first_person)


func set_camera_mode(fp: bool) -> void:
	first_person = fp
	if not active:
		return
	camera.current = fp
	tp_camera.current = not fp
	_gun_mount.visible = fp
	if _char_root:
		_char_root.visible = not fp
	cam_mode_changed.emit(fp)


func add_look_delta(dx: float, dy: float) -> void:
	if not active:
		return
	var s := 0.0044 * GameState.look_sensitivity
	_yaw -= dx * s
	_pitch = clampf(_pitch - dy * s, deg_to_rad(-55.0), deg_to_rad(52.0))
	rotation.y = _yaw
	camera.rotation.x = _pitch


func cycle_weapon() -> void:
	GameState.active_weapon = (GameState.active_weapon + 1) % WEAPONS.size()
	for i in range(_gun_models.size()):
		_gun_models[i].visible = (i == GameState.active_weapon)
	for i in range(_tp_gun_models.size()):
		_tp_gun_models[i].visible = (i == GameState.active_weapon)
	GameState.play_sfx("res://assets/audio/car_door.wav", -10.0, 1.8)
	_emit_ammo()


func reload_weapon() -> void:
	if _reload_timer > 0.0:
		return
	_reload_timer = 0.72
	var idx := GameState.active_weapon
	_ammo[idx] = WEAPONS[idx].mag
	GameState.play_sfx("res://assets/audio/car_door.wav", -9.0, 2.2)
	_emit_ammo()


func _emit_ammo() -> void:
	var idx := GameState.active_weapon
	ammo_changed.emit(WEAPONS[idx].name, _ammo[idx], WEAPONS[idx].mag)


func jump() -> void:
	if active and is_on_floor():
		velocity.y = 7.0
		GameState.play_footstep(_get_surface(), true)


func _get_surface() -> String:
	var p := global_position
	if p.z < -95.0:
		if absf(p.x - 32.0) < 4.5 or absf(p.x + 32.0) < 4.5:
			return "wood"
		return "sand"
	return "stone"


func fire_once() -> void:
	if not active or _fire_cd > 0.0 or _reload_timer > 0.0:
		return
	var idx := GameState.active_weapon
	var w: Dictionary = WEAPONS[idx]
	if _ammo[idx] <= 0:
		reload_weapon()
		return
	_ammo[idx] -= 1
	_fire_cd = w.rate
	_recoil_kick = 0.14 if idx == 2 else 0.072
	_emit_ammo()

	GameState.play_sfx(w.sfx, -2.5, randf_range(w.pitch - 0.05, w.pitch + 0.05))
	_muzzle_flash.visible = true
	_muzzle_light.visible = true
	if is_inside_tree():
		get_tree().create_timer(0.055).timeout.connect(func() -> void:
			if is_instance_valid(_muzzle_flash):
				_muzzle_flash.visible = false
			if is_instance_valid(_muzzle_light):
				_muzzle_light.visible = false
		)

	for n in GameState.npcs:
		if is_instance_valid(n) and n.global_position.distance_to(global_position) < 34.0:
			if n.has_method("alert_flee"):
				n.alert_flee(global_position)

	var active_cam := camera if first_person else tp_camera
	var space := get_world_3d().direct_space_state
	var origin := active_cam.global_position
	var fwd := -active_cam.global_transform.basis.z
	var right := active_cam.global_transform.basis.x
	var up := active_cam.global_transform.basis.y
	var hit_any := false

	for _p in range(w.pellets):
		var spread_dir := (fwd + right * randf_range(-w.spread, w.spread) + up * randf_range(-w.spread, w.spread)).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + spread_dir * 100.0, 1 | 2 | 4 | 8, [get_rid()])
		var res := space.intersect_ray(q)
		var end_pt := origin + spread_dir * 75.0
		if res.size() > 0:
			end_pt = res.position
			var col_obj = res.collider
			if col_obj and col_obj.has_method("take_damage"):
				col_obj.take_damage(w.dmg, spread_dir)
				hit_any = true
			elif col_obj and col_obj.has_method("take_bullet_hit"):
				col_obj.take_bullet_hit(end_pt)
				hit_any = true
			elif col_obj is RigidBody3D:
				(col_obj as RigidBody3D).apply_impulse(spread_dir * 26.0, end_pt - col_obj.global_position)
			else:
				GameState.spawn_fx_burst(end_pt, Color(0.88, 0.84, 0.72))
		var muzzle_world := global_position + Vector3(0, 1.38, 0) + fwd * 0.72 + right * 0.22
		_spawn_tracer(muzzle_world, end_pt)

	if hit_any:
		GameState.hit_marker.emit()


func _spawn_tracer(a: Vector3, b: Vector3) -> void:
	if not GameState.world_root or not is_inside_tree():
		return
	var dist := a.distance_to(b)
	if dist < 0.3:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.022, 0.022, minf(dist, 24.0))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.90, 0.56)
	bm.material = mat
	mi.mesh = bm
	GameState.world_root.add_child(mi)
	mi.look_at_from_position((a + b) * 0.5, b, Vector3.UP)
	get_tree().create_timer(0.055).timeout.connect(func() -> void:
		if is_instance_valid(mi):
			mi.queue_free()
	)


func try_enter_vehicle() -> void:
	if not active or not nearby_veh or not is_instance_valid(nearby_veh):
		return
	var v := nearby_veh
	set_active(false)
	v.enter_vehicle()


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_look = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_mouse_look = true
				fire_once()
			else:
				_mouse_look = false
	elif event is InputEventMouseMotion and _mouse_look:
		add_look_delta(event.relative.x, event.relative.y)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			jump()
		elif event.keycode == KEY_Q:
			cycle_weapon()
		elif event.keycode == KEY_R:
			reload_weapon()
		elif event.keycode == KEY_E:
			try_enter_vehicle()
		elif event.keycode == KEY_V:
			toggle_camera()


func _physics_process(delta: float) -> void:
	if not active:
		return

	_fire_cd = maxf(0.0, _fire_cd - delta)
	_reload_timer = maxf(0.0, _reload_timer - delta)
	if firing_held:
		fire_once()
	_recoil_kick = lerp(_recoil_kick, 0.0, 14.0 * delta)

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = 0.0

	var mv := move_vec
	var kb := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): kb.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): kb.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): kb.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): kb.x += 1.0
	var sprinting := Input.is_key_pressed(KEY_SHIFT) or mv.length() > 0.85
	if kb.length_squared() > 0.01:
		mv = kb.normalized()

	var target_spd := 6.6 if sprinting else 3.2
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var dir := (right * mv.x + fwd * (-mv.y))
	dir.y = 0.0
	if dir.length_squared() > 0.001:
		velocity.x = lerp(velocity.x, dir.x * target_spd, 10.0 * delta)
		velocity.z = lerp(velocity.z, dir.z * target_spd, 10.0 * delta)
	else:
		velocity.x = lerp(velocity.x, 0.0, 12.0 * delta)
		velocity.z = lerp(velocity.z, 0.0, 12.0 * delta)

	move_and_slide()

	# Ground speed drives real looping skeletal walking / running animation + footsteps!
	var hspd := Vector2(velocity.x, velocity.z).length()
	if hspd > 3.8:
		_play_anim("Run", hspd / 5.4)
		_bob_t += delta * 11.5
		if is_on_floor():
			GameState.play_footstep(_get_surface(), true)
	elif hspd > 0.35:
		_play_anim("Walk", hspd / 1.9)
		_bob_t += delta * 7.2
		if is_on_floor():
			GameState.play_footstep(_get_surface(), false)
	else:
		_play_anim("Idle", 1.0)

	# Crisp 1P head-bob, weapon sway, reload dip & recoil
	var bob_y := sin(_bob_t) * 0.032 if hspd > 0.35 else 0.0
	var bob_x := cos(_bob_t * 0.5) * 0.020 if hspd > 0.35 else 0.0
	camera.position.y = 1.62 + bob_y
	var reload_dip := -0.22 if _reload_timer > 0.0 else 0.0
	_gun_mount.position = Vector3(0.24 + bob_x, -0.22 + reload_dip + bob_y * 0.5, -0.46 + _recoil_kick)
	_gun_mount.rotation.x = _recoil_kick * 1.1 - (0.55 if _reload_timer > 0.0 else 0.0)

	# Wall-checked GTA over-the-shoulder 3P camera!
	if not first_person:
		var pivot := global_position + Vector3(0, 1.55, 0) + right * 0.42
		var cam_back := fwd * -3.15 + Vector3(0, 0.45 - sin(_pitch) * 1.9, 0)
		var desired := pivot + cam_back
		desired.y = maxf(0.45, desired.y)
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(pivot, desired, 1, [get_rid()])
		var hit := space.intersect_ray(q)
		var final_pos: Vector3 = desired if hit.is_empty() else (hit["position"] as Vector3).lerp(pivot, 0.14)
		tp_camera.global_position = tp_camera.global_position.lerp(final_pos, 14.0 * delta)
		var look_target := pivot + fwd * 8.0 + Vector3(0, sin(_pitch) * 6.0, 0)
		tp_camera.look_at(look_target, Vector3.UP)

	# Boundary safety (keep out of deep bay water while allowing walking onto piers!)
	var on_pier := absf(global_position.x - 32.0) < 4.2 or absf(global_position.x + 32.0) < 4.2
	if global_position.z < (-137.0 if on_pier else -101.0):
		global_position.z = -137.0 if on_pier else -101.0
	global_position.x = clampf(global_position.x, -142.0, 142.0)
	global_position.z = minf(global_position.z, 128.0)

	var best: DrivableVehicle = null
	var best_d := 5.2
	for v in GameState.vehicles:
		if is_instance_valid(v):
			var d := global_position.distance_to(v.global_position)
			if d < best_d:
				best_d = d
				best = v
	if best != nearby_veh:
		nearby_veh = best
		nearby_vehicle_changed.emit(best)
