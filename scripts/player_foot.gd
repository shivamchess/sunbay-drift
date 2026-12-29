class_name FootPlayer
extends CharacterBody3D

signal nearby_vehicle_changed(veh: DrivableVehicle)
signal ammo_changed(weapon_name: String, ammo: int, max_ammo: int)
signal cam_mode_changed(is_fp: bool)

const WEAPONS := [
	{"name": "PISTOL",  "path": "res://assets/models/guns/pistol.glb",  "scale": 0.14,  "dmg": 30.0, "rate": 0.22, "mag": 15, "sfx": "res://assets/audio/gun_pistol.wav",  "pitch": 1.04, "spread": 0.010, "pellets": 1, "speed": 145.0, "kick": 0.024},
	{"name": "SMG",     "path": "res://assets/models/guns/smg.glb",     "scale": 0.095, "dmg": 20.0, "rate": 0.09, "mag": 32, "sfx": "res://assets/audio/gun_pistol.wav",  "pitch": 1.28, "spread": 0.026, "pellets": 1, "speed": 155.0, "kick": 0.018},
	{"name": "SHOTGUN", "path": "res://assets/models/guns/shotgun.glb", "scale": 0.09,  "dmg": 20.0, "rate": 0.56, "mag": 8,  "sfx": "res://assets/audio/gun_shotgun.wav", "pitch": 0.96, "spread": 0.068, "pellets": 6, "speed": 115.0, "kick": 0.062},
]

var camera: Camera3D
var tp_camera: Camera3D
var first_person: bool = false
var active: bool = false
var nearby_veh: DrivableVehicle = null
var move_vec: Vector2 = Vector2.ZERO
var firing_held: bool = false
var entering_veh: DrivableVehicle = null
var _enter_t: float = 0.0
var _enter_door_pos: Vector3 = Vector3.ZERO

var _yaw: float = 0.0
var _pitch: float = -0.06
var _gun_mount: Node3D
var _gun_models: Array[Node3D] = []
var _tp_gun_models: Array[Node3D] = []
var _muzzle_flash: MeshInstance3D
var _muzzle_light: OmniLight3D
var _fire_cd: float = 0.0
var _recoil_kick: float = 0.0
var _spread_bloom: float = 0.0
var _reload_timer: float = 0.0
var _ammo := [15, 32, 8]
var _mouse_look: bool = false
var _bob_t: float = 0.0

var _char_root: Node3D
var _anim: AnimationPlayer
var _cur_anim: String = ""
var _rhand_attach: BoneAttachment3D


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

	camera = Camera3D.new()
	camera.position = Vector3(0, 1.62, -0.08)
	camera.fov = 68.0
	camera.near = 0.05
	camera.far = 460.0
	add_child(camera)

	tp_camera = Camera3D.new()
	tp_camera.fov = 60.0
	tp_camera.near = 0.08
	tp_camera.far = 460.0
	add_child(tp_camera)

	_build_animated_body()
	_build_fp_viewmodel()


func _build_animated_body() -> void:
	var ps := load("res://assets/models/chars/soldier.glb") as PackedScene
	if not ps:
		return
	_char_root = ps.instantiate() as Node3D
	_char_root.position = Vector3.ZERO
	_char_root.rotation_degrees = Vector3.ZERO
	add_child(_char_root)

	# Apply sleek cohesive urban player uniform texture instead of sci-fi tan!
	var ptex: Texture2D = load("res://assets/models/chars/variants/uniform_player.jpg") if ResourceLoader.exists("res://assets/models/chars/variants/uniform_player.jpg") else null
	_style_player_mesh(_char_root, ptex)

	_anim = _find_anim(_char_root)
	if _anim:
		for nm in _anim.get_animation_list():
			var a := _anim.get_animation(nm)
			if a and nm.to_lower() in ["idle", "walk", "run"]:
				a.loop_mode = Animation.LOOP_LINEAR
		_play_anim("Idle", 1.0)

	var sk := _find_skeleton(_char_root)
	if sk:
		var rhand := -1
		for i in range(sk.get_bone_count()):
			var bn := sk.get_bone_name(i).to_lower()
			if bn == "mixamorig_righthand" or ("righthand" in bn and not ("thumb" in bn or "index" in bn or "middle" in bn or "ring" in bn or "pinky" in bn)):
				rhand = i
				break
		if rhand >= 0:
			_rhand_attach = BoneAttachment3D.new()
			_rhand_attach.bone_idx = rhand
			sk.add_child(_rhand_attach)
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
				_rhand_attach.add_child(n)
				_tp_gun_models.append(n)


func _style_player_mesh(node: Node, tex: Texture2D) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for i in range(mi.mesh.get_surface_count()):
				var m := mi.mesh.surface_get_material(i)
				if m is StandardMaterial3D:
					var dup := m.duplicate() as StandardMaterial3D
					var mn := m.resource_name.to_lower()
					if "visor" in mn:
						dup.albedo_color = Color(0.08, 0.12, 0.18)
						dup.metallic = 0.9
						dup.roughness = 0.12
					else:
						if tex and "vanguard" in mn:
							dup.albedo_texture = tex
						dup.roughness = 0.72
						dup.metallic = 0.08
					mi.set_surface_override_material(i, dup)
	for c in node.get_children():
		_style_player_mesh(c, tex)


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
	_muzzle_light.light_energy = 5.0
	_muzzle_light.omni_range = 9.0
	_muzzle_light.position = Vector3(0, 0.06, -0.45)
	_muzzle_light.visible = false
	_gun_mount.add_child(_muzzle_light)


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer: return n
	for c in n.get_children():
		var r := _find_anim(c)
		if r: return r
	return null


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D: return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r: return r
	return null


func _play_anim(nm: String, spd: float) -> void:
	if not _anim: return
	_anim.speed_scale = clampf(spd, 0.5, 2.2)
	if _cur_anim == nm and _anim.is_playing(): return
	if _anim.has_animation(nm):
		_cur_anim = nm
		_anim.play(nm, 0.24)


func set_active(v: bool) -> void:
	active = v
	visible = v
	entering_veh = null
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
	if not active: return
	camera.current = fp
	tp_camera.current = not fp
	_gun_mount.visible = fp
	if _char_root:
		_char_root.visible = not fp
	cam_mode_changed.emit(fp)


func add_look_delta(dx: float, dy: float) -> void:
	if not active or entering_veh: return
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
	_spread_bloom = 0.0
	GameState.play_sfx("res://assets/audio/car_door.wav", -10.0, 1.8)
	_emit_ammo()


func reload_weapon() -> void:
	if _reload_timer > 0.0: return
	_reload_timer = 0.72
	var idx := GameState.active_weapon
	_ammo[idx] = WEAPONS[idx].mag
	_spread_bloom = 0.0
	GameState.play_sfx("res://assets/audio/car_door.wav", -9.0, 2.2)
	_emit_ammo()


func _emit_ammo() -> void:
	var idx := GameState.active_weapon
	ammo_changed.emit(WEAPONS[idx].name, _ammo[idx], WEAPONS[idx].mag)


var _jump_buffer: float = 0.0
var _coyote_timer: float = 0.0
var _was_in_air: bool = false


func jump() -> void:
	if active and not entering_veh:
		_jump_buffer = 0.16


func _get_surface() -> String:
	var p := global_position
	if p.z < -98.0:
		if absf(p.x - 32.0) < 4.5 or absf(p.x + 32.0) < 4.5:
			return "wood"
		return "sand"
	return "stone"


func fire_once() -> void:
	if not active or entering_veh or _fire_cd > 0.0 or _reload_timer > 0.0:
		return
	var idx := GameState.active_weapon
	var w: Dictionary = WEAPONS[idx]
	if _ammo[idx] <= 0:
		reload_weapon()
		return
	_ammo[idx] -= 1
	_fire_cd = w.rate
	_recoil_kick = 0.14 if idx == 2 else 0.072
	var kick := float(w.kick)
	_pitch = clampf(_pitch + kick * 0.65, deg_to_rad(-55.0), deg_to_rad(52.0))
	_yaw += randf_range(-kick * 0.25, kick * 0.25)
	rotation.y = _yaw
	camera.rotation.x = _pitch
	_emit_ammo()

	GameState.play_sfx(w.sfx, -2.5, randf_range(w.pitch - 0.05, w.pitch + 0.05))
	_muzzle_flash.visible = true
	_muzzle_light.visible = true
	if is_inside_tree():
		get_tree().create_timer(0.055).timeout.connect(func() -> void:
			if is_instance_valid(_muzzle_flash): _muzzle_flash.visible = false
			if is_instance_valid(_muzzle_light): _muzzle_light.visible = false
		)

	for n in GameState.npcs:
		if is_instance_valid(n) and n.global_position.distance_to(global_position) < 38.0:
			if n.has_method("alert_flee"):
				n.alert_flee(global_position)

	var active_cam := camera if first_person else tp_camera
	var aim_origin := active_cam.global_position
	var fwd := -active_cam.global_transform.basis.z
	var right := active_cam.global_transform.basis.x
	var up := active_cam.global_transform.basis.y
	var target_pt := aim_origin + fwd * 85.0
	var space := get_world_3d().direct_space_state
	var aim_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(aim_origin, target_pt, 1 | 2 | 4 | 8, [get_rid()]))
	if not aim_hit.is_empty():
		target_pt = aim_hit["position"]

	var muzzle_pos := (global_position + Vector3(0, 1.42, 0) + fwd * 0.68 + right * 0.22) if not first_person else (aim_origin + fwd * 0.52 + right * 0.14 - up * 0.08)
	var total_spread := float(w.spread) + _spread_bloom
	_spread_bloom = minf(0.065, _spread_bloom + 0.011)

	if GameState.ballistics:
		var base_dir := (target_pt - muzzle_pos).normalized()
		for _p in range(int(w.pellets)):
			var sdir := (base_dir + right * randf_range(-total_spread, total_spread) + up * randf_range(-total_spread, total_spread)).normalized()
			GameState.ballistics.fire_bullet(muzzle_pos, sdir, float(w.speed), float(w.dmg), true, get_rid())
		GameState.ballistics.eject_casing(muzzle_pos - fwd * 0.14 + right * 0.08, right, up)


func try_enter_vehicle() -> void:
	if not active or entering_veh or not nearby_veh or not is_instance_valid(nearby_veh):
		return
	var v := nearby_veh
	entering_veh = v
	_enter_t = 0.0
	_enter_door_pos = v.get_door_entry_world_pos()
	v.open_door(0, true)
	GameState.play_sfx("res://assets/audio/car_door.wav", -3.0, 1.0)
	firing_held = false


func _unhandled_input(event: InputEvent) -> void:
	if not active or entering_veh: return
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
		if event.keycode == KEY_SPACE: jump()
		elif event.keycode == KEY_Q: cycle_weapon()
		elif event.keycode == KEY_R: reload_weapon()
		elif event.keycode == KEY_E: try_enter_vehicle()
		elif event.keycode == KEY_V: toggle_camera()


func _physics_process(delta: float) -> void:
	if not active:
		return

	if entering_veh:
		if not is_instance_valid(entering_veh):
			entering_veh = null
			return
		_enter_t += delta
		var to_d := _enter_door_pos - global_position
		to_d.y = 0
		if to_d.length() > 0.35 and _enter_t < 0.72:
			_yaw = lerp_angle(_yaw, atan2(-to_d.x, -to_d.z), 10.0 * delta)
			rotation.y = _yaw
			global_position = global_position.lerp(_enter_door_pos, clampf(delta * 6.5, 0.0, 1.0))
			_play_anim("Walk", 1.35)
		else:
			_play_anim("Idle", 1.0)
			if _enter_t > 0.48:
				var v := entering_veh
				entering_veh = null
				set_active(false)
				v.enter_vehicle()
				v.open_door(0, false)
		return

	_fire_cd = maxf(0.0, _fire_cd - delta)
	_reload_timer = maxf(0.0, _reload_timer - delta)
	_spread_bloom = maxf(0.0, _spread_bloom - delta * 0.055)
	if firing_held:
		fire_once()
	_recoil_kick = lerp(_recoil_kick, 0.0, 14.0 * delta)

	# Grounding, Coyote Time & Jump Buffer (FIXES jump getting wiped to 0.0!)
	var on_ground := is_on_floor()
	if on_ground:
		if _was_in_air and velocity.y < -3.0:
			GameState.play_footstep(_get_surface(), true)
		_coyote_timer = 0.16
		_was_in_air = false
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		_was_in_air = true
		velocity.y -= 19.5 * delta

	if _jump_buffer > 0.0:
		_jump_buffer = maxf(0.0, _jump_buffer - delta)
		if _coyote_timer > 0.0:
			velocity.y = 8.2
			_coyote_timer = 0.0
			_jump_buffer = 0.0
			_was_in_air = true
			GameState.play_footstep(_get_surface(), true)

	var mv := move_vec
	var kb := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): kb.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): kb.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): kb.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): kb.x += 1.0
	var sprinting := Input.is_key_pressed(KEY_SHIFT) or mv.length() > 0.85
	if kb.length_squared() > 0.01:
		mv = kb.normalized()

	var target_spd := 6.8 if sprinting else 3.3
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var dir := (right * mv.x + fwd * (-mv.y))
	dir.y = 0.0
	var accel := (10.0 if on_ground else 4.2) * delta
	if dir.length_squared() > 0.001:
		velocity.x = lerp(velocity.x, dir.x * target_spd, accel)
		velocity.z = lerp(velocity.z, dir.z * target_spd, accel)
	else:
		velocity.x = lerp(velocity.x, 0.0, (12.0 if on_ground else 2.2) * delta)
		velocity.z = lerp(velocity.z, 0.0, (12.0 if on_ground else 2.2) * delta)

	floor_snap_length = 0.0 if velocity.y > 0.1 else 0.18
	move_and_slide()

	var hspd := Vector2(velocity.x, velocity.z).length()
	if not is_on_floor() and velocity.y > 0.8:
		_play_anim("Run", 0.65)
	elif hspd > 3.9:
		_play_anim("Run", hspd / 5.4)
		_bob_t += delta * 11.5
		if is_on_floor(): GameState.play_footstep(_get_surface(), true)
	elif hspd > 0.35:
		_play_anim("Walk", hspd / 1.9)
		_bob_t += delta * 7.2
		if is_on_floor(): GameState.play_footstep(_get_surface(), false)
	else:
		_play_anim("Idle", 1.0)

	# Prevent walking into deep ocean while allowing wooden piers
	var on_pier := absf(global_position.x - 32.0) < 4.5 or absf(global_position.x + 32.0) < 4.5
	if not on_pier and global_position.z < -103.5:
		global_position.z = -103.5
	if on_pier and global_position.z < -140.0:
		global_position.z = -140.0

	# Viewmodel bob & reload dip
	var reload_dip := -0.22 * sin(clampf(_reload_timer / 0.72, 0.0, 1.0) * PI) if _reload_timer > 0.0 else 0.0
	_gun_mount.position = Vector3(
		0.24 + cos(_bob_t * 0.5) * 0.012 * clampf(hspd / 4.0, 0.0, 1.0),
		-0.22 + absf(sin(_bob_t)) * 0.014 * clampf(hspd / 4.0, 0.0, 1.0) + reload_dip,
		-0.46 + _recoil_kick
	)

	# Wall-checked GTA over-the-shoulder 3P camera
	if not first_person and tp_camera:
		var anchor := global_position + Vector3(0, 1.56, 0) + right * 0.52
		var cam_back := (fwd * -3.55) + Vector3(0, 0.52 - sin(_pitch) * 1.65, 0)
		var desired := anchor + cam_back
		var space := get_world_3d().direct_space_state
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(anchor, desired, 1, [get_rid()]))
		var final_pos: Vector3 = desired if hit.is_empty() else (hit["position"] as Vector3).lerp(anchor, 0.16)
		tp_camera.global_position = tp_camera.global_position.lerp(final_pos, 14.0 * delta)
		tp_camera.look_at(anchor + fwd * 8.0 + Vector3(0, sin(_pitch) * 5.0, 0), Vector3.UP)

	# Detect nearest drivable vehicle
	var best_v: DrivableVehicle = null
	var best_d := 4.8
	for v in GameState.vehicles:
		if not is_instance_valid(v): continue
		var d := global_position.distance_to(v.global_position)
		if d < best_d:
			best_d = d
			best_v = v as DrivableVehicle
	if best_v != nearby_veh:
		nearby_veh = best_v
		nearby_vehicle_changed.emit(best_v)
