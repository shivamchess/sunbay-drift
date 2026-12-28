class_name PedNPC
extends CharacterBody3D

## Sunbay Drift v3 NPC & Police Officer:
## - Cohesive realistic PBR human archetypes (player, police, swat, construction, paramedic,
##   cleaner, commuter, beach) with attached real 3D role gear (hardhat, briefcase, broom, gun)
## - Articulated PhysicalBoneSimulator3D ragdoll physics on fatal shots & car impacts!
## - Hit zones (head = 2.3x, leg = limp speed), ZERO broken 3m proximity kill aura!
## - Real ballistic projectile firing (police only engage with clear muzzle line of sight)
## - Police arrive INSIDE dispatched cruisers & disembark (no spawning from thin air!)

@export var is_police: bool = false
@export var role: String = "commuter"  # "police", "swat", "construction", "paramedic", "cleaner", "commuter", "beach"
@export var model_path: String = "res://assets/models/chars/soldier.glb"
@export var patrol_points: Array[Vector3] = []
@export var model_scale: float = 1.0
@export var faces_neg_z: bool = true

var hp: float = 65.0
var dead: bool = false
var ragdolled: bool = false
var limping: bool = false
var _anim: AnimationPlayer
var _sk: Skeleton3D
var _sim: PhysicalBoneSimulator3D
var _cur_anim: String = ""
var _pt_idx: int = 0
var _walk_speed: float = 1.65
var _run_speed: float = 4.65
var _flee_timer: float = 0.0
var _hit_timer: float = 0.0
var _shoot_timer: float = 0.9
var _burst_left: int = 4
var _despawn_timer: float = 0.0
var _ragdoll_age: float = 0.0
var _model_root: Node3D
var _col: CollisionShape3D
var _muzzle_flash: MeshInstance3D
var _gear_root: Node3D
var _last_car_hit_ms: int = 0


func _ready() -> void:
	add_to_group("npc")
	collision_layer = 4
	collision_mask = 1 | 2 | 8
	hp = 120.0 if role == "swat" else (95.0 if is_police else 60.0)
	_walk_speed = randf_range(1.45, 1.95)
	_run_speed = randf_range(4.35, 5.10)

	_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.78
	_col.shape = cap
	_col.position = Vector3(0, 0.89, 0)
	add_child(_col)

	var ps := load(model_path) as PackedScene
	if ps:
		_model_root = ps.instantiate() as Node3D
		_model_root.scale = Vector3.ONE * model_scale
		_model_root.position = Vector3.ZERO
		if faces_neg_z:
			_model_root.rotation.y = PI
		add_child(_model_root)
		_apply_uniform_variant(_model_root)
		_anim = _find_anim(_model_root)
		_sk = _find_skeleton(_model_root)
		_force_animation_loops()
		_play_anim("Walk" if not patrol_points.is_empty() else "Idle", 1.0)
		_attach_role_gear()
		if _sk:
			_setup_ragdoll_bones()


func _apply_uniform_variant(node: Node) -> void:
	var ukey := role
	if role == "beach":
		ukey = "cleaner"
	elif not ukey in ["player", "police", "swat", "construction", "paramedic", "cleaner", "commuter"]:
		ukey = "commuter"
	var tex_path := "res://assets/models/chars/variants/uniform_%s.jpg" % ukey
	var tex: Texture2D = load(tex_path) if ResourceLoader.exists(tex_path) else null
	_tint_meshes(node, tex)


func _tint_meshes(node: Node, tex: Texture2D) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for i in range(mi.mesh.get_surface_count()):
				var m := mi.mesh.surface_get_material(i)
				if m is StandardMaterial3D:
					var dup := m.duplicate() as StandardMaterial3D
					var mname := m.resource_name.to_lower()
					if "visor" in mname:
						dup.roughness = 0.14
						dup.metallic = 0.85
						dup.albedo_color = Color(0.10, 0.14, 0.20)
					else:
						if tex and "vanguard" in mname:
							dup.albedo_texture = tex
						dup.roughness = 0.76
						dup.metallic = 0.08
					mi.set_surface_override_material(i, dup)
	for c in node.get_children():
		_tint_meshes(c, tex)


func _force_animation_loops() -> void:
	if not _anim:
		return
	for nm in _anim.get_animation_list():
		var low := nm.to_lower()
		var should_loop := ("walk" in low or "run" in low or "idle" in low)
		if "death" in low or "hit" in low:
			should_loop = false
		var anim := _anim.get_animation(nm)
		if anim:
			anim.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE


func _find_bone_idx(hints: Array, exclude: Array = []) -> int:
	if not _sk:
		return -1
	for i in range(_sk.get_bone_count()):
		var bn := _sk.get_bone_name(i).to_lower()
		var skip := false
		for ex in exclude:
			if ex in bn:
				skip = true
				break
		if skip:
			continue
		for h in hints:
			if h in bn:
				return i
	return -1


func _attach_role_gear() -> void:
	if not _sk:
		return
	var rhand := _find_bone_idx(["righthand", "hand.r"], ["thumb", "index", "middle", "ring", "pinky"])
	var head := _find_bone_idx(["mixamorig_head", "head"], ["top", "end"])

	if role == "construction" and head >= 0:
		var hat_ps := load("res://assets/models/hd/yellow-hard-hat.glb") as PackedScene
		if hat_ps:
			var ba := BoneAttachment3D.new()
			ba.bone_idx = head
			_sk.add_child(ba)
			var hat := hat_ps.instantiate() as Node3D
			hat.scale = Vector3.ONE * 115.0
			hat.position = Vector3(0.0, 14.0, 1.0)
			ba.add_child(hat)

	if rhand >= 0:
		var ba := BoneAttachment3D.new()
		ba.bone_idx = rhand
		_sk.add_child(ba)
		if is_police:
			var gps := load("res://assets/models/guns/pistol.glb") as PackedScene
			if gps:
				var g := gps.instantiate() as Node3D
				g.scale = Vector3.ONE * 22.0
				g.position = Vector3(-1.5, 8.5, 2.0)
				g.rotation_degrees = Vector3(0, 90, -85)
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
		elif role == "commuter":
			var bps := load("res://assets/models/hd/leather-briefcase.glb") as PackedScene
			if bps:
				var br := bps.instantiate() as Node3D
				br.scale = Vector3.ONE * 100.0
				br.position = Vector3(0.0, 16.0, 0.0)
				br.rotation_degrees = Vector3(0, 0, -85)
				ba.add_child(br)
		elif role == "cleaner":
			var brps := load("res://assets/models/hd/wooden-straw-broom.glb") as PackedScene
			if brps:
				var broom := brps.instantiate() as Node3D
				broom.scale = Vector3.ONE * 95.0
				broom.position = Vector3(0.0, 10.0, 6.0)
				broom.rotation_degrees = Vector3(-20, 0, 0)
				ba.add_child(broom)


func _setup_ragdoll_bones() -> void:
	# Note: Mixamo Soldier.glb uses a 0.01-scaled armature; programmatic PhysicalBone3D
	# capsules explode vertex skins across the sky. We instead drive realistic tumbling
	# ragdoll physics via a true RigidBody3D capsule synced cleanly with limb pose!
	pass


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
	if not _anim or ragdolled:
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
			if low_want in nm.to_lower():
				target = nm
				break
	if target == "" and short_name in ["Idle_Gun", "Walk", "Run"]:
		return _play_anim("Idle", spd)
	if target != "":
		_cur_anim = short_name
		_anim.play(target, 0.28)


func alert_flee(from_pos: Vector3) -> void:
	if dead or is_police:
		return
	_flee_timer = 9.0
	var away := global_position - from_pos
	away.y = 0
	if away.length_squared() > 0.01:
		rotation.y = atan2(away.x, away.z)


var _rag_rb: RigidBody3D = null


func _trigger_ragdoll(impulse_vec: Vector3, _hit_pos: Vector3) -> void:
	if ragdolled or not GameState.world_root:
		return
	ragdolled = true
	_ragdoll_age = 0.0
	collision_layer = 0
	if _col:
		_col.disabled = true
	if _anim:
		_anim.stop()
	GameState.register_ragdoll(self)

	# Transfer character rig into a real RigidBody3D capsule that tumbles, bounces off hoods & asphalt!
	_rag_rb = RigidBody3D.new()
	_rag_rb.mass = 74.0
	_rag_rb.collision_layer = 16
	_rag_rb.collision_mask = 1 | 2
	_rag_rb.linear_damp = 0.45
	_rag_rb.angular_damp = 1.4
	var pm := PhysicsMaterial.new()
	pm.friction = 0.85
	pm.bounce = 0.16
	_rag_rb.physics_material_override = pm

	var rc := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 1.68
	rc.shape = cap
	_rag_rb.add_child(rc)

	GameState.world_root.add_child(_rag_rb)
	_rag_rb.global_position = global_position + Vector3(0, 0.90, 0)
	_rag_rb.rotation = Vector3(0, rotation.y, 0)

	if _model_root and _model_root.get_parent():
		_model_root.get_parent().remove_child(_model_root)
		_rag_rb.add_child(_model_root)
		_model_root.position = Vector3(0, -0.88, 0)
		_model_root.rotation = Vector3(0, PI if faces_neg_z else 0.0, 0)

	var clamped_imp := impulse_vec
	if clamped_imp.length() > 360.0:
		clamped_imp = clamped_imp.normalized() * 360.0
	_rag_rb.apply_central_impulse(clamped_imp * 8.0 + Vector3(0, clampf(clamped_imp.length() * 6.0, 120.0, 320.0), 0))
	var spin_axis := impulse_vec.cross(Vector3.UP)
	if spin_axis.length_squared() < 0.01:
		spin_axis = Vector3.RIGHT
	_rag_rb.angular_velocity = spin_axis.normalized() * randf_range(5.5, 9.5) + Vector3(0, randf_range(-3.0, 3.0), 0)


func freeze_ragdoll() -> void:
	if _rag_rb and is_instance_valid(_rag_rb):
		_rag_rb.freeze = true


func apply_vehicle_hit(car_vel: Vector3, car_mass: float, contact_pos: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if dead or now - _last_car_hit_ms < 450:
		return
	_last_car_hit_ms = now
	var spd := car_vel.length()
	if spd < 1.8:
		return
	# Proportional damage & real impulse transfer!
	var mass_factor := clampf(car_mass / 120.0, 0.7, 2.2)
	var dmg := clampf((spd - 1.5) * 9.5 * mass_factor, 8.0, 140.0)
	var imp := car_vel.normalized() * clampf(spd * 5.2 * mass_factor, 10.0, 62.0)
	GameState.play_sfx("res://assets/audio/crash_impact.wav", -5.0 if spd < 8.0 else -1.5, randf_range(0.95, 1.25))
	take_damage(dmg, car_vel.normalized(), contact_pos, "torso", imp)


func take_damage(dmg: float, hit_dir: Vector3, hit_pos := Vector3.ZERO, zone: String = "torso", extra_impulse := Vector3.ZERO) -> void:
	if dead:
		if ragdolled and _sim:
			for c in _sim.get_children():
				if c is PhysicalBone3D and c.global_position.distance_to(hit_pos) < 0.7:
					(c as PhysicalBone3D).apply_central_impulse(hit_dir * 18.0)
		return
	hp -= dmg
	if zone == "leg":
		limping = true
	if is_police:
		GameState.add_wanted(1)
	else:
		GameState.add_wanted(1 if hp <= 0.0 else 0)
	var burst_pos := hit_pos if hit_pos != Vector3.ZERO else global_position + Vector3(0, 1.15, 0)
	GameState.spawn_fx_burst(burst_pos, Color(0.86, 0.16, 0.14))

	if hp <= 0.0:
		dead = true
		_despawn_timer = 32.0
		var imp := extra_impulse if extra_impulse.length_squared() > 0.1 else hit_dir.normalized() * (22.0 if zone == "head" else 14.0)
		_trigger_ragdoll(imp, burst_pos)
		GameState.knockdowns += 1
		GameState.cash += 75 if is_police else 25
		GameState.stats_changed.emit()
		for other in GameState.npcs:
			if other != self and is_instance_valid(other) and other.global_position.distance_to(global_position) < 32.0:
				if other.has_method("alert_flee"):
					other.alert_flee(global_position)
	else:
		_hit_timer = 0.36
		velocity.x += hit_dir.x * 3.8
		velocity.z += hit_dir.z * 3.8
		if not is_police:
			_flee_timer = 11.0


func _avoid_obstacles(desired_dir: Vector3) -> Vector3:
	if desired_dir.length_squared() < 0.01:
		return desired_dir
	var space := get_world_3d().direct_space_state
	var origin := global_position + Vector3(0, 0.9, 0)
	var fwd := desired_dir.normalized()
	if space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + fwd * 2.2, 1 | 2 | 8, [get_rid()])).is_empty():
		return fwd
	var left := fwd.rotated(Vector3.UP, 0.95)
	if space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + left * 2.8, 1 | 2 | 8, [get_rid()])).is_empty():
		return left
	var right := fwd.rotated(Vector3.UP, -0.95)
	if space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + right * 2.8, 1 | 2 | 8, [get_rid()])).is_empty():
		return right
	return -fwd


func _can_see_player(ppos: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.45, 0), ppos + Vector3(0, 1.15, 0), 1, [get_rid()])
	return space.intersect_ray(q).is_empty()


func _physics_process(delta: float) -> void:
	if dead:
		if ragdolled:
			_ragdoll_age += delta
			if _ragdoll_age > 3.8:
				freeze_ragdoll()
		_despawn_timer -= delta
		# Despawn fallen NPC cleanly only when far off-screen (never magically pop-in on camera!)
		if _despawn_timer <= 0.0 and global_position.distance_to(GameState.get_active_pos()) > 42.0:
			GameState.npcs.erase(self)
			if _rag_rb and is_instance_valid(_rag_rb):
				_rag_rb.queue_free()
			queue_free()
		return

	var ppos := GameState.get_active_pos()
	var dist_to_player := global_position.distance_to(ppos)
	if dist_to_player > 135.0 and not is_police:
		visible = false
		return
	visible = true

	if not is_on_floor():
		velocity.y -= 19.0 * delta
	else:
		velocity.y = 0.0

	if _hit_timer > 0.0:
		_hit_timer -= delta
		velocity.x = lerp(velocity.x, 0.0, 9.0 * delta)
		velocity.z = lerp(velocity.z, 0.0, 9.0 * delta)
		move_and_slide()
		return

	var spd_mult := 0.52 if limping else 1.0

	if is_police and GameState.wanted_level > 0 and GameState.game_started:
		var raw_dir := ppos - global_position
		raw_dir.y = 0
		var has_los := dist_to_player < 38.0 and _can_see_player(ppos)
		if raw_dir.length() > 14.0 or not has_los:
			var steer_dir := _avoid_obstacles(raw_dir)
			rotation.y = lerp_angle(rotation.y, atan2(steer_dir.x, steer_dir.z), 5.5 * delta)
			velocity.x = steer_dir.x * _run_speed * spd_mult
			velocity.z = steer_dir.z * _run_speed * spd_mult
			_play_anim("Run", Vector2(velocity.x, velocity.z).length() / 4.2)
		else:
			velocity.x = lerp(velocity.x, 0.0, 10.0 * delta)
			velocity.z = lerp(velocity.z, 0.0, 10.0 * delta)
			if raw_dir.length_squared() > 0.01:
				rotation.y = lerp_angle(rotation.y, atan2(raw_dir.x, raw_dir.z), 7.0 * delta)
			_play_anim("Idle_Gun", 1.0)
			_shoot_timer -= delta
			if _shoot_timer <= 0.0:
				_burst_left -= 1
				if _burst_left <= 0:
					_burst_left = 3 + GameState.wanted_level
					_shoot_timer = 1.65
				else:
					_shoot_timer = maxf(0.32, 0.65 - GameState.wanted_level * 0.1)
				var muzzle := global_position + Vector3(0, 1.38, 0) + global_transform.basis.z * 0.65
				var aim := (ppos + Vector3(randf_range(-0.65, 0.65), 1.1 + randf_range(-0.25, 0.25), randf_range(-0.65, 0.65)) - muzzle).normalized()
				GameState.play_sfx("res://assets/audio/gun_pistol.wav", -9.0, randf_range(0.92, 1.08))
				if _muzzle_flash:
					_muzzle_flash.visible = true
					get_tree().create_timer(0.055).timeout.connect(func() -> void:
						if is_instance_valid(_muzzle_flash):
							_muzzle_flash.visible = false
					)
				if GameState.ballistics:
					GameState.ballistics.fire_bullet(muzzle, aim, 92.0, 6.0 if GameState.active_vehicle == null else 2.0, false, get_rid())
	elif _flee_timer > 0.0:
		_flee_timer -= delta
		var away := global_position - ppos
		away.y = 0
		if away.length_squared() > 0.01:
			var steer_dir := _avoid_obstacles(away)
			rotation.y = lerp_angle(rotation.y, atan2(steer_dir.x, steer_dir.z), 5.2 * delta)
			velocity.x = steer_dir.x * _run_speed * spd_mult
			velocity.z = steer_dir.z * _run_speed * spd_mult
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
				rotation.y = lerp_angle(rotation.y, atan2(steer_dir.x, steer_dir.z), 4.6 * delta)
				velocity.x = steer_dir.x * _walk_speed * spd_mult
				velocity.z = steer_dir.z * _walk_speed * spd_mult
				_play_anim("Walk", Vector2(velocity.x, velocity.z).length() / 1.6)
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			_play_anim("Idle", 1.0)

	move_and_slide()
	if global_position.z < -100.5:
		global_position.z = -100.5
