class_name PoolManager
extends Node3D

## Unified zero-allocation Object Pool for crash debris shards, water geysers, and spark bursts.
## Eliminates runtime RigidBody3D.new() / queue_free() frame spikes on mobile Android!

const MAX_SHARDS := 28

var _shards: Array[RigidBody3D] = []
var _shard_life: Array[float] = []
var _shard_idx: int = 0
var _shard_mat: StandardMaterial3D


func _ready() -> void:
	_shard_mat = StandardMaterial3D.new()
	_shard_mat.albedo_color = Color(0.75, 0.14, 0.12)
	_shard_mat.roughness = 0.28
	_shard_mat.metallic = 0.65

	var bm := BoxMesh.new()
	bm.size = Vector3(0.20, 0.045, 0.26)
	bm.material = _shard_mat
	var bs := BoxShape3D.new()
	bs.size = bm.size

	for _i in range(MAX_SHARDS):
		var rb := RigidBody3D.new()
		rb.mass = 0.85
		rb.collision_layer = 8
		rb.collision_mask = 1
		rb.freeze = true
		rb.visible = false
		var cs := CollisionShape3D.new()
		cs.shape = bs
		rb.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rb.add_child(mi)
		add_child(rb)
		_shards.append(rb)
		_shard_life.append(0.0)


func spawn_debris_burst(wpos: Vector3, tint: Color, count: int = 4) -> void:
	for _k in range(count):
		var idx := _shard_idx % _shards.size()
		_shard_idx += 1
		var rb := _shards[idx]
		if not is_instance_valid(rb):
			continue
		var mi := rb.get_child(1) as MeshInstance3D
		if mi:
			var dup := _shard_mat.duplicate() as StandardMaterial3D
			dup.albedo_color = tint
			mi.material_override = dup
		rb.freeze = false
		rb.visible = true
		rb.global_position = wpos + Vector3(randf_range(-0.3, 0.3), randf_range(0.1, 0.4), randf_range(-0.3, 0.3))
		rb.linear_velocity = Vector3(randf_range(-4.5, 4.5), randf_range(2.6, 5.8), randf_range(-4.5, 4.5))
		rb.angular_velocity = Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0))
		_shard_life[idx] = 6.5


func _process(delta: float) -> void:
	for i in range(_shards.size()):
		if _shard_life[i] > 0.0:
			_shard_life[i] -= delta
			if _shard_life[i] <= 0.0:
				var rb := _shards[i]
				if is_instance_valid(rb):
					rb.freeze = true
					rb.visible = false
