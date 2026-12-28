class_name PedNPC
extends CharacterBody3D

@export var is_police: bool = false
@export var model_path: String = "res://assets/models/chars/casual.glb"
@export var patrol_points: Array[Vector3] = []

var hp: float = 60.0
var dead: bool = false
var _anim: AnimationPlayer
var _cur_anim: String = ""
var _pt_idx: int = 0
var _speed: float = 1.85
var _flee_timer: float = 0.0
var _shoot_timer: float = 1.4
var _respawn_timer: float = 0.0
var _spawn_pos: Vector3
var _model_root: Node3D


func _ready() -> void:
	add_to_group("npc")
	collision_layer = 4
	collision_mask = 1 | 2
	_spawn_pos = global_position
	hp = 90.0 if is_police else 50.0

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	col.shape = cap
	col.position = Vector3(0, 0.88, 0)
	add_child(col)

	var ps := load(model_path) as PackedScene
	if ps:
		_model_root = ps.instantiate() as Node3D
		_model_root.scale = Vector3(0.65, 0.65, 0.65)
		_model_root.position = Vector3(0, 0.65, 0)  # Quaternius minZ=-1.0 * 0.65
		add_child(_model_root)
		_anim = _find_anim(_model_root)
		_play_anim("Walk")


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_anim(c)
		if r:
			return r
	return null


func _play_anim(short_name: String) -> void:
	if not _anim or _cur_anim == short_name:
		return
	var target := ""
	for nm in _anim.get_animation_list():
		var low := nm.to_lower()
		if low.contains("|" + short_name.to_lower() + "_") or low.ends_with(short_name.to_lower()):
			target = nm
			break
	if target == "":
		for nm in _anim.get_animation_list():
			if nm.to_lower().contains(short_name.to_lower()):
				target = nm
				break
	if target != "":
		_cur_anim = short_name
		_anim.play(target, 0.18)


func alert_flee(from_pos: Vector3) -> void:
	if dead or is_police:
		return
	_flee_timer = 7.0
	var away := global_position - from_pos
	away.y = 0
	if away.length_squared() > 0.01:
		rotation.y = atan2(away.x, away.z)


func take_damage(dmg: float, hit_dir: Vector3) -> void:
	if dead:
		return
	hp -= dmg
	if not is_police:
		GameState.add_wanted(1)
	else:
		GameState.add_wanted(1)
	GameState.spawn_fx_burst(global_position + Vector3(0, 1.0, 0), Color(0.95, 0.35, 0.25))
	velocity.x += hit_dir.x * 5.2
	velocity.z += hit_dir.z * 5.2
	if hp <= 0.0:
		dead = true
		_respawn_timer = 22.0
		collision_layer = 0
		velocity.y = 4.6
		if _model_root:
			_model_root.rotation_degrees = Vector3(randf_range(65, 88), randf_range(-30, 30), randf_range(-25, 25))
		_play_anim("Death")
		GameState.knockdowns += 1
		GameState.cash += 50 if is_police else 20
		GameState.stats_changed.emit()
		for other in GameState.npcs:
			if other != self and is_instance_valid(other) and other.global_position.distance_to(global_position) < 26.0:
				if other.has_method("alert_flee"):
					other.alert_flee(global_position)
	else:
		_play_anim("HitRecieve")
		if not is_police:
			_flee_timer = 10.0


func _physics_process(delta: float) -> void:
	if dead:
		if not is_on_floor():
			velocity.y -= 18.0 * delta
			move_and_slide()
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			dead = false
			hp = 90.0 if is_police else 50.0
			global_position = _spawn_pos
			if _model_root:
				_model_root.rotation_degrees = Vector3.ZERO
			collision_layer = 4
			_play_anim("Walk")
		return

	var ppos := GameState.get_active_pos()
	var dist_to_player := global_position.distance_to(ppos)
	# Distance LOD: pause AI/movement updates for distant NPCs beyond 95m
	if dist_to_player > 95.0 and not is_police:
		visible = false
		return
	visible = true

	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = 0.0

	if is_police and GameState.wanted_level > 0 and GameState.game_started:
		var dir := ppos - global_position
		dir.y = 0
		if dir.length() > 12.0:
			dir = dir.normalized()
			rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 5.0 * delta)
			velocity.x = dir.x * 4.4
			velocity.z = dir.z * 4.4
			_play_anim("Run")
		else:
			velocity.x = lerp(velocity.x, 0.0, 8.0 * delta)
			velocity.z = lerp(velocity.z, 0.0, 8.0 * delta)
			if dir.length_squared() > 0.01:
				rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 6.0 * delta)
			_play_anim("Idle_Gun")
			_shoot_timer -= delta
			if _shoot_timer <= 0.0 and dist_to_player < 28.0:
				_shoot_timer = max(0.85, 2.0 - GameState.wanted_level * 0.35)
				GameState.play_sfx("res://assets/audio/gun_pistol.wav", -10.0, randf_range(0.92, 1.08))
				GameState.damage_player(4.5 if GameState.active_vehicle == null else 1.5)
	elif _flee_timer > 0.0:
		_flee_timer -= delta
		var away := global_position - ppos
		away.y = 0
		if away.length_squared() > 0.01:
			away = away.normalized()
			rotation.y = lerp_angle(rotation.y, atan2(away.x, away.z), 4.0 * delta)
			velocity.x = away.x * 4.6
			velocity.z = away.z * 4.6
			_play_anim("Run")
	else:
		# Calm sidewalk patrol loop
		if patrol_points.size() > 0:
			var target := patrol_points[_pt_idx]
			var to_t := target - global_position
			to_t.y = 0
			if to_t.length() < 1.2:
				_pt_idx = (_pt_idx + 1) % patrol_points.size()
			else:
				to_t = to_t.normalized()
				rotation.y = lerp_angle(rotation.y, atan2(to_t.x, to_t.z), 4.0 * delta)
				velocity.x = to_t.x * _speed
				velocity.z = to_t.z * _speed
				_play_anim("Walk")
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			_play_anim("Idle")

	# Vehicle hit knockback!
	if GameState.active_vehicle and dist_to_player < 2.8:
		var v := GameState.active_vehicle as RigidBody3D
		if v and v.linear_velocity.length() > 4.5:
			take_damage(100.0, v.linear_velocity.normalized())
			GameState.play_sfx("res://assets/audio/crash_impact.wav", -8.0, 1.25)

	move_and_slide()
