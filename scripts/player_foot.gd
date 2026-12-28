class_name FootPlayer
extends CharacterBody3D

signal nearby_vehicle_changed(veh: DrivableVehicle)
signal ammo_changed(weapon_name: String, ammo: int, max_ammo: int)

const WEAPONS := [
	{"name": "PISTOL", "path": "res://assets/models/guns/pistol.glb", "scale": 0.14, "dmg": 28.0, "rate": 0.24, "mag": 15, "sfx": "res://assets/audio/gun_pistol.wav", "pitch": 1.05, "spread": 0.012, "pellets": 1},
	{"name": "SMG", "path": "res://assets/models/guns/smg.glb", "scale": 0.10, "dmg": 18.0, "rate": 0.10, "mag": 32, "sfx": "res://assets/audio/gun_pistol.wav", "pitch": 1.28, "spread": 0.032, "pellets": 1},
	{"name": "SHOTGUN", "path": "res://assets/models/guns/shotgun.glb", "scale": 0.095, "dmg": 19.0, "rate": 0.58, "mag": 8, "sfx": "res://assets/audio/gun_shotgun.wav", "pitch": 0.96, "spread": 0.068, "pellets": 5},
]

var camera: Camera3D
var active: bool = false
var nearby_veh: DrivableVehicle = null
var move_vec: Vector2 = Vector2.ZERO
var firing_held: bool = false

var _yaw: float = 0.0
var _pitch: float = 0.0
var _gun_mount: Node3D
var _gun_models: Array[Node3D] = []
var _muzzle_flash: MeshInstance3D
var _fire_cd: float = 0.0
var _recoil_kick: float = 0.0
var _ammo := [15, 32, 8]
var _mouse_look: bool = false


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 8

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.74
	col.shape = cap
	col.position = Vector3(0, 0.88, 0)
	add_child(col)

	camera = Camera3D.new()
	camera.position = Vector3(0, 1.62, 0)
	camera.fov = 68.0
	camera.near = 0.05
	camera.far = 260.0
	add_child(camera)

	# First-person real Quaternius CC0 3D gun viewmodel mount!
	_gun_mount = Node3D.new()
	_gun_mount.position = Vector3(0.27, -0.24, -0.46)
	camera.add_child(_gun_mount)

	for i in range(WEAPONS.size()):
		var w: Dictionary = WEAPONS[i]
		var ps := load(w.path) as PackedScene
		var node := Node3D.new()
		if ps:
			var inst := ps.instantiate() as Node3D
			inst.scale = Vector3.ONE * w.scale
			inst.rotation_degrees = Vector3(0, 90, 0)
			node.add_child(inst)
		node.visible = (i == GameState.active_weapon)
		_gun_mount.add_child(node)
		_gun_models.append(node)

	# Bright muzzle flash orb
	_muzzle_flash = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.28, 0.28)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.88, 0.42)
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = fm
	_muzzle_flash.mesh = q
	_muzzle_flash.position = Vector3(0.0, 0.06, -0.34)
	_muzzle_flash.visible = false
	_gun_mount.add_child(_muzzle_flash)


func set_active(v: bool) -> void:
	active = v
	visible = v
	collision_layer = 4 if v else 0
	if v:
		camera.current = true
		_emit_ammo()
	else:
		firing_held = false
		nearby_veh = null
		nearby_vehicle_changed.emit(null)


func add_look_delta(dx: float, dy: float) -> void:
	if not active:
		return
	var s := 0.0046 * GameState.look_sensitivity
	_yaw -= dx * s
	_pitch = clampf(_pitch - dy * s, deg_to_rad(-65.0), deg_to_rad(62.0))
	rotation.y = _yaw
	camera.rotation.x = _pitch


func cycle_weapon() -> void:
	GameState.active_weapon = (GameState.active_weapon + 1) % WEAPONS.size()
	for i in range(_gun_models.size()):
		_gun_models[i].visible = (i == GameState.active_weapon)
	GameState.play_sfx("res://assets/audio/car_door.wav", -10.0, 1.8)
	_emit_ammo()


func reload_weapon() -> void:
	var idx := GameState.active_weapon
	_ammo[idx] = WEAPONS[idx].mag
	GameState.play_sfx("res://assets/audio/car_door.wav", -9.0, 2.2)
	_emit_ammo()


func _emit_ammo() -> void:
	var idx := GameState.active_weapon
	ammo_changed.emit(WEAPONS[idx].name, _ammo[idx], WEAPONS[idx].mag)


func jump() -> void:
	if active and is_on_floor():
		velocity.y = 6.8


func fire_once() -> void:
	if not active or _fire_cd > 0.0:
		return
	var idx := GameState.active_weapon
	var w: Dictionary = WEAPONS[idx]
	if _ammo[idx] <= 0:
		reload_weapon()
		_fire_cd = 0.65
		return
	_ammo[idx] -= 1
	_fire_cd = w.rate
	_recoil_kick = 0.14 if idx == 2 else 0.075
	_emit_ammo()

	GameState.play_sfx(w.sfx, -2.5, randf_range(w.pitch - 0.06, w.pitch + 0.06))
	_muzzle_flash.visible = true
	get_tree().create_timer(0.055).timeout.connect(func() -> void:
		if is_instance_valid(_muzzle_flash):
			_muzzle_flash.visible = false
	)

	# Alert nearby civilians to run!
	for n in GameState.npcs:
		if is_instance_valid(n) and n.global_position.distance_to(global_position) < 32.0:
			if n.has_method("alert_flee"):
				n.alert_flee(global_position)

	var space := get_world_3d().direct_space_state
	var origin := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var right := camera.global_transform.basis.x
	var up := camera.global_transform.basis.y
	var hit_any := false

	for _p in range(w.pellets):
		var spread_dir := (fwd + right * randf_range(-w.spread, w.spread) + up * randf_range(-w.spread, w.spread)).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + spread_dir * 95.0, 1 | 2 | 4 | 8, [get_rid()])
		var res := space.intersect_ray(q)
		var end_pt := origin + spread_dir * 70.0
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
		_spawn_tracer(origin + fwd * 0.65 + right * 0.14 - up * 0.08, end_pt)

	if hit_any:
		GameState.hit_marker.emit()


func _spawn_tracer(a: Vector3, b: Vector3) -> void:
	if not GameState.world_root:
		return
	var dist := a.distance_to(b)
	if dist < 0.3:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, min(dist, 24.0))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.90, 0.56)
	bm.material = mat
	mi.mesh = bm
	GameState.world_root.add_child(mi)
	mi.look_at_from_position((a + b) * 0.5, b, Vector3.UP)
	get_tree().create_timer(0.06).timeout.connect(func() -> void:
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
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_look = event.pressed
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


func _physics_process(delta: float) -> void:
	if not active:
		return

	_fire_cd = max(0.0, _fire_cd - delta)
	if firing_held:
		fire_once()
	_recoil_kick = lerp(_recoil_kick, 0.0, 14.0 * delta)
	_gun_mount.position.z = -0.46 + _recoil_kick
	_gun_mount.rotation.x = _recoil_kick * 1.1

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
	if kb.length_squared() > 0.01:
		mv = kb.normalized()

	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var dir := (right * mv.x + fwd * (-mv.y))
	dir.y = 0.0
	if dir.length_squared() > 0.001:
		velocity.x = lerp(velocity.x, dir.x * 6.8, 10.0 * delta)
		velocity.z = lerp(velocity.z, dir.z * 6.8, 10.0 * delta)
	else:
		velocity.x = lerp(velocity.x, 0.0, 12.0 * delta)
		velocity.z = lerp(velocity.z, 0.0, 12.0 * delta)

	move_and_slide()

	# Keep out of deep ocean water
	if global_position.z < -101.0:
		global_position.z = -101.0

	# Nearest drivable vehicle prompt
	var best: DrivableVehicle = null
	var best_d := 5.0
	for v in GameState.vehicles:
		if is_instance_valid(v):
			var d := global_position.distance_to(v.global_position)
			if d < best_d:
				best_d = d
				best = v
	if best != nearby_veh:
		nearby_veh = best
		nearby_vehicle_changed.emit(best)
