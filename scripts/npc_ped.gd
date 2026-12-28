class_name PedNPC
extends CharacterBody3D

@export var is_police: bool = false
@export var model_path: String = "res://assets/models/chars/casual.glb"
@export var patrol_points: Array[Vector3] = []
@export var model_scale: float = 1.0
@export var faces_neg_z: bool = false  # true for Mixamo Soldier.glb

var hp: float = 60.0
var dead: bool = false
var _anim: AnimationPlayer
var _cur_anim: String = ""
var _pt_idx: int = 0
var _walk_speed: float = 1.65
var _run_speed: float = 4.65
var _flee_timer: float = 0.0
var _hit_timer: float = 0.0
var _shoot_timer: float = 1.2
var _respawn_timer: float = 0.0
var _spawn_pos: Vector3
var _model_root: Node3D
var _muzzle_flash: MeshInstance3D

const LOOP_KEYWORDS := ["walk", "run", "idle"]


func _ready() -> void:
	add_to_group("npc")
	collision_layer = 4
	collision_mask = 1 | 2
	_spawn_pos = global_position
	hp = 95.0 if is_police else 55.0

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.78
	col.shape = cap
	col.position = Vector3(0, 0.89, 0)
	add_child(col)

	var ps := load(model_path) as PackedScene
	if ps:
		_model_root = ps.instantiate() as Node3D
		_model_root.scale = Vector3.ONE * model_scale
		# Grounded flush at y=0.0 (skeleton feet rest directly at ground!)
		_model_root.position = Vector3.ZERO
		if faces_neg_z:
			_model_root.rotation.y = PI
		add_child(_model_root)
		_polish_materials(_model_root)
		_anim = _find_anim(_model_root)
		_force_animation_loops()
		_play_anim("Walk", 1.0)
		if is_police:
			_attach_police_weapon()


func _polish_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for i in range(mi.mesh.get_surface_count()):
				var m := mi.mesh.surface_get_material(i)
				if m is StandardMaterial3D:
					var dup := m.duplicate() as StandardMaterial3D
					if dup.roughness < 0.35 and not ("visor" in m.resource_name.to_lower()):
						dup.roughness = 0.72
					mi.set_surface_override_material(i, dup)
	for c in node.get_children():
		_polish_materials(c)


func _force_animation_loops() -> void:
	if not _anim:
		return
	for nm in _anim.get_animation_list():
		var low := nm.to_lower()
		var should_loop := false
		for kw in LOOP_KEYWORDS:
			if low.contains(kw):
				should_loop = true
				break
		if low.contains("death") or low.contains("hit") or low.contains("shoot") and not low.contains("run_shoot") and not low.contains("idle_gun"):
			if low.contains("death") or low.contains("hit"):
				should_loop = false
		var anim := _anim.get_animation(nm)
		if anim:
			anim.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE


func _attach_police_weapon() -> void:
	var sk := _find_skeleton(_model_root)
	if not sk:
		return
	var hand_idx := -1
	for i in range(sk.get_bone_count()):
		var bn := sk.get_bone_name(i).to_lower()
		if bn.contains("righthand") and not bn.contains("thumb") and not bn.contains("index") and not bn.contains("middle") and not bn.contains("ring") and not bn.contains("pinky"):
			hand_idx = i
			break
		elif bn == "hand.r" or bn == "wrist.r":
			hand_idx = i
			break
	if hand_idx < 0:
		return
	var ba := BoneAttachment3D.new()
	ba.bone_idx = hand_idx
	sk.add_child(ba)
	var gps := load("res://assets/models/guns/pistol.glb") as PackedScene
	if gps:
		var g := gps.instantiate() as Node3D
		g.scale = Vector3.ONE * 0.22
		g.position = Vector3(0.0, 0.06, 0.06)
		ba.add_child(g)

	_muzzle_flash = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.32, 0.32)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.88, 0.42)
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = fm
	_muzzle_flash.mesh = q
	_muzzle_flash.position = Vector3(0, 1.38, 0.72)
	_muzzle_flash.visible = false
	add_child(_muzzle_flash)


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


func _play_anim(short_name: String, spd: float = 1.0) -> void:
	if not _anim:
		return
	_anim.speed_scale = clampf(spd, 0.5, 2.2)
	if _cur_anim == short_name and _anim.is_playing():
		return
	var target := ""
	var low_want := short_name.to_lower()
	for nm in _anim.get_animation_list():
		var low := nm.to_lower()
		if low == low_want or low.ends_with("|" + low_want) or low.ends_with("/" + low_want):
			target = nm
			break
	if target == "":
		for nm in _anim.get_animation_list():
			if nm.to_lower().contains(low_want):
				target = nm
				break
	if target == "" and short_name == "Idle_Gun":
		return _play_anim("Idle", spd)
	if target == "" and short_name == "Death":
		return
	if target != "":
		_cur_anim = short_name
		_anim.play(target, 0.22)


func alert_flee(from_pos: Vector3) -> void:
	if dead or is_police:
		return
	_flee_timer = 7.5
	var away := global_position - from_pos
	away.y = 0
	if away.length_squared() > 0.01:
		rotation.y = atan2(away.x, away.z)


func take_damage(dmg: float, hit_dir: Vector3) -> void:
	if dead:
		return
	hp -= dmg
	GameState.add_wanted(1)
	GameState.spawn_fx_burst(global_position + Vector3(0, 1.15, 0), Color(0.95, 0.35, 0.25))
	velocity.x += hit_dir.x * 4.5
	velocity.z += hit_dir.z * 4.5
	if hp <= 0.0:
		dead = true
		_respawn_timer = 24.0
		collision_layer = 0
		if _anim and _has_anim("Death"):
			_play_anim("Death", 1.0)
		elif _model_root:
			# Fallback for rigs without a Death clip (e.g. Soldier.glb)
			var tw := create_tween()
			tw.tween_property(_model_root, "rotation_degrees:x", 86.0, 0.38)
			tw.parallel().tween_property(_model_root, "position:y", 0.14, 0.38)
		GameState.knockdowns += 1
		GameState.cash += 50 if is_police else 20
		GameState.stats_changed.emit()
		for other in GameState.npcs:
			if other != self and is_instance_valid(other) and other.global_position.distance_to(global_position) < 28.0:
				if other.has_method("alert_flee"):
					other.alert_flee(global_position)
	else:
		if _has_anim("HitRecieve"):
			_hit_timer = 0.48
			_play_anim("HitRecieve", 1.25)
		if not is_police:
			_flee_timer = 10.0


func _has_anim(short_name: String) -> bool:
	if not _anim:
		return false
	for nm in _anim.get_animation_list():
		if nm.to_lower().contains(short_name.to_lower()):
			return true
	return false


func _avoid_obstacles(desired_dir: Vector3) -> Vector3:
	if desired_dir.length_squared() < 0.01:
		return desired_dir
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 0.9, 0)
	var fwd := desired_dir.normalized()
	var q_f := PhysicsRayQueryParameters3D.create(origin, origin + fwd * 2.1, 1 | 2, [get_rid()])
	if space.intersect_ray(q_f).is_empty():
		return fwd
	var left := fwd.rotated(Vector3.UP, 0.95)
	var right := fwd.rotated(Vector3.UP, -0.95)
	var ql := PhysicsRayQueryParameters3D.create(origin, origin + left * 2.6, 1 | 2, [get_rid()])
	if space.intersect_ray(ql).is_empty():
		return left
	var qr := PhysicsRayQueryParameters3D.create(origin, origin + right * 2.6, 1 | 2, [get_rid()])
	if space.intersect_ray(qr).is_empty():
		return right
	return -fwd


func _can_see_player(ppos: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.45, 0), ppos + Vector3(0, 1.2, 0), 1, [get_rid()])
	return space.intersect_ray(q).is_empty()


func _spawn_enemy_tracer(a: Vector3, b: Vector3) -> void:
	if not GameState.world_root or not is_inside_tree():
		return
	var dist := a.distance_to(b)
	if dist < 0.4:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.024, 0.024, minf(dist, 20.0))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.45)
	bm.material = mat
	mi.mesh = bm
	GameState.world_root.add_child(mi)
	mi.look_at_from_position((a + b) * 0.5, b, Vector3.UP)
	get_tree().create_timer(0.055).timeout.connect(func() -> void:
		if is_instance_valid(mi):
			mi.queue_free()
	)


func _physics_process(delta: float) -> void:
	if dead:
		if not is_on_floor():
			velocity.y -= 18.0 * delta
			move_and_slide()
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			dead = false
			hp = 95.0 if is_police else 55.0
			global_position = _spawn_pos
			if _model_root:
				_model_root.rotation_degrees = Vector3(0, 180.0 if faces_neg_z else 0.0, 0)
				_model_root.position = Vector3.ZERO
			collision_layer = 4
			_play_anim("Walk", 1.0)
		return

	var ppos := GameState.get_active_pos()
	var dist_to_player := global_position.distance_to(ppos)
	if dist_to_player > 110.0 and not is_police:
		visible = false
		return
	visible = true

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = 0.0

	if _hit_timer > 0.0:
		_hit_timer -= delta
		velocity.x = lerp(velocity.x, 0.0, 8.0 * delta)
		velocity.z = lerp(velocity.z, 0.0, 8.0 * delta)
		move_and_slide()
		return

	if is_police and GameState.wanted_level > 0 and GameState.game_started:
		var raw_dir := ppos - global_position
		raw_dir.y = 0
		var has_los := dist_to_player < 34.0 and _can_see_player(ppos)
		if raw_dir.length() > 13.0 or not has_los:
			var steer_dir := _avoid_obstacles(raw_dir)
			rotation.y = lerp_angle(rotation.y, atan2(steer_dir.x, steer_dir.z), 5.5 * delta)
			velocity.x = steer_dir.x * _run_speed
			velocity.z = steer_dir.z * _run_speed
			_play_anim("Run", Vector2(velocity.x, velocity.z).length() / 4.2)
		else:
			velocity.x = lerp(velocity.x, 0.0, 9.0 * delta)
			velocity.z = lerp(velocity.z, 0.0, 9.0 * delta)
			if raw_dir.length_squared() > 0.01:
				rotation.y = lerp_angle(rotation.y, atan2(raw_dir.x, raw_dir.z), 6.5 * delta)
			_play_anim("Idle_Gun", 1.0)
			_shoot_timer -= delta
			if _shoot_timer <= 0.0:
				_shoot_timer = max(0.75, 1.85 - GameState.wanted_level * 0.32)
				GameState.play_sfx("res://assets/audio/gun_pistol.wav", -10.0, randf_range(0.92, 1.08))
				if _muzzle_flash:
					_muzzle_flash.visible = true
					get_tree().create_timer(0.06).timeout.connect(func() -> void:
						if is_instance_valid(_muzzle_flash):
							_muzzle_flash.visible = false
					)
				_spawn_enemy_tracer(global_position + Vector3(0, 1.38, 0) + global_transform.basis.z * 0.6, ppos + Vector3(randf_range(-0.3, 0.3), 1.1, randf_range(-0.3, 0.3)))
				GameState.damage_player(4.0 if GameState.active_vehicle == null else 1.2)
	elif _flee_timer > 0.0:
		_flee_timer -= delta
		var away := global_position - ppos
		away.y = 0
		if away.length_squared() > 0.01:
			var steer_dir := _avoid_obstacles(away)
			rotation.y = lerp_angle(rotation.y, atan2(steer_dir.x, steer_dir.z), 5.0 * delta)
			velocity.x = steer_dir.x * _run_speed
			velocity.z = steer_dir.z * _run_speed
			_play_anim("Run", Vector2(velocity.x, velocity.z).length() / 4.2)
	else:
		if patrol_points.size() > 0:
			var target := patrol_points[_pt_idx]
			var to_t := target - global_position
			to_t.y = 0
			if to_t.length() < 1.35:
				_pt_idx = (_pt_idx + 1) % patrol_points.size()
			else:
				var steer_dir := _avoid_obstacles(to_t)
				rotation.y = lerp_angle(rotation.y, atan2(steer_dir.x, steer_dir.z), 4.5 * delta)
				velocity.x = steer_dir.x * _walk_speed
				velocity.z = steer_dir.z * _walk_speed
				_play_anim("Walk", Vector2(velocity.x, velocity.z).length() / 1.55)
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			_play_anim("Idle", 1.0)

	# Vehicle hit knockback!
	if GameState.active_vehicle and is_instance_valid(GameState.active_vehicle) and dist_to_player < 3.0:
		var v := GameState.active_vehicle as RigidBody3D
		if v and v.linear_velocity.length() > 4.2:
			take_damage(100.0, v.linear_velocity.normalized())
			GameState.play_sfx("res://assets/audio/crash_impact.wav", -6.0, 1.2)

	move_and_slide()
	if global_position.z < -97.5:
		global_position.z = -97.5
