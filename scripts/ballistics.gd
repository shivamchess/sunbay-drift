class_name BallisticsSystem
extends Node3D

## Pooled ballistic projectile, brass shell casing, and persistent decal system.
## Replaces instant camera-ray hitscan with real travel velocity, gravity drop, drag,
## surface-specific sparks/ricochets/decals, and physical ragdoll impulse transfer.

const MAX_BULLETS := 48
const MAX_CASINGS := 28
const MAX_DECALS := 48
const MAX_SKIDS := 80

class Bullet:
	var active: bool = false
	var pos: Vector3
	var vel: Vector3
	var life: float = 0.0
	var dmg: float = 20.0
	var is_player: bool = true
	var shooter_rid: RID
	var mesh: MeshInstance3D

class Casing:
	var active: bool = false
	var pos: Vector3
	var vel: Vector3
	var ang_vel: Vector3
	var life: float = 0.0
	var mesh: MeshInstance3D

var _bullets: Array[Bullet] = []
var _casings: Array[Casing] = []
var _decals: Array[MeshInstance3D] = []
var _decal_idx: int = 0
var _skids: Array[MeshInstance3D] = []
var _skid_idx: int = 0

var _decal_mat: StandardMaterial3D
var _skid_mat: StandardMaterial3D
var _tracer_mat_p: StandardMaterial3D
var _tracer_mat_e: StandardMaterial3D


func _ready() -> void:
	_tracer_mat_p = StandardMaterial3D.new()
	_tracer_mat_p.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat_p.albedo_color = Color(1.0, 0.90, 0.52)

	_tracer_mat_e = StandardMaterial3D.new()
	_tracer_mat_e.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat_e.albedo_color = Color(1.0, 0.62, 0.28)

	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, 0.85)
	for _i in range(MAX_BULLETS):
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.visible = false
		add_child(mi)
		var b := Bullet.new()
		b.mesh = mi
		_bullets.append(b)

	var cm := CylinderMesh.new()
	cm.top_radius = 0.008
	cm.bottom_radius = 0.008
	cm.height = 0.026
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.86, 0.68, 0.26)
	cmat.metallic = 0.92
	cmat.roughness = 0.25
	cm.material = cmat
	for _i in range(MAX_CASINGS):
		var cmi := MeshInstance3D.new()
		cmi.mesh = cm
		cmi.visible = false
		add_child(cmi)
		var c := Casing.new()
		c.mesh = cmi
		_casings.append(c)

	# Radial dark scorch/bullet-hole quad texture
	var dgrad := Gradient.new()
	dgrad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	dgrad.colors = PackedColorArray([Color(0.05, 0.05, 0.05, 0.92), Color(0.14, 0.13, 0.12, 0.58), Color(0.14, 0.13, 0.12, 0.0)])
	var dtex := GradientTexture2D.new()
	dtex.gradient = dgrad
	dtex.fill = GradientTexture2D.FILL_RADIAL
	dtex.fill_from = Vector2(0.5, 0.5)
	dtex.fill_to = Vector2(0.5, 0.0)
	dtex.width = 32
	dtex.height = 32
	_decal_mat = StandardMaterial3D.new()
	_decal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_decal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_decal_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_decal_mat.albedo_texture = dtex
	var dm := QuadMesh.new()
	dm.size = Vector2(0.11, 0.11)
	dm.material = _decal_mat
	for _i in range(MAX_DECALS):
		var di := MeshInstance3D.new()
		di.mesh = dm
		di.visible = false
		add_child(di)
		_decals.append(di)

	_skid_mat = StandardMaterial3D.new()
	_skid_mat.albedo_color = Color(0.05, 0.05, 0.055, 0.54)
	_skid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_skid_mat.roughness = 0.88
	_skid_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var sm := PlaneMesh.new()
	sm.size = Vector2(0.32, 0.95)
	sm.material = _skid_mat
	for _i in range(MAX_SKIDS):
		var si := MeshInstance3D.new()
		si.mesh = sm
		si.visible = false
		add_child(si)
		_skids.append(si)


func fire_bullet(origin: Vector3, dir: Vector3, speed: float, dmg: float, is_player: bool, shooter_rid: RID) -> void:
	for b in _bullets:
		if not b.active:
			b.active = true
			b.pos = origin
			b.vel = dir.normalized() * speed
			b.life = 1.6
			b.dmg = dmg
			b.is_player = is_player
			b.shooter_rid = shooter_rid
			b.mesh.material_override = _tracer_mat_p if is_player else _tracer_mat_e
			b.mesh.visible = true
			b.mesh.look_at_from_position(origin, origin + b.vel, Vector3.UP)
			return


func eject_casing(origin: Vector3, right_dir: Vector3, up_dir: Vector3) -> void:
	for c in _casings:
		if not c.active:
			c.active = true
			c.pos = origin
			c.vel = right_dir * randf_range(2.1, 3.3) + up_dir * randf_range(1.6, 2.7) + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
			c.ang_vel = Vector3(randf_range(12, 24), randf_range(8, 18), randf_range(10, 22))
			c.life = 2.8
			c.mesh.visible = true
			c.mesh.global_position = origin
			return


func spawn_bullet_decal(pos: Vector3, normal: Vector3) -> void:
	var di := _decals[_decal_idx % _decals.size()]
	_decal_idx += 1
	di.visible = true
	var p := pos + normal * 0.015
	var up_ref := Vector3.UP if absf(normal.y) < 0.92 else Vector3.RIGHT
	di.look_at_from_position(p, p + normal, up_ref)


func spawn_skid_mark(pos: Vector3, yaw_rad: float) -> void:
	var si := _skids[_skid_idx % _skids.size()]
	_skid_idx += 1
	si.visible = true
	si.global_position = Vector3(pos.x, maxf(0.052, pos.y + 0.025), pos.z)
	si.rotation = Vector3(0.0, yaw_rad, 0.0)


func _physics_process(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var hit_any_player := false

	for b in _bullets:
		if not b.active:
			continue
		b.life -= delta
		if b.life <= 0.0:
			b.active = false
			b.mesh.visible = false
			continue

		# Real gravity drop + light air drag
		b.vel.y -= 9.81 * delta
		b.vel *= maxf(0.0, 1.0 - 0.14 * delta)
		var next_pos := b.pos + b.vel * delta

		var mask := (1 | 2 | 4 | 8 | 16)
		var excl: Array[RID] = []
		if b.shooter_rid.is_valid():
			excl.append(b.shooter_rid)
		var q := PhysicsRayQueryParameters3D.create(b.pos, next_pos, mask, excl)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var hpos: Vector3 = hit["position"]
			var hnrm: Vector3 = hit["normal"]
			var col = hit["collider"]
			var dir := b.vel.normalized()

			if col is PhysicalBone3D:
				# Direct ragdoll limb hit!
				(col as PhysicalBone3D).apply_impulse(dir * 26.0, hpos - col.global_position)
				GameState.spawn_fx_burst(hpos, Color(0.75, 0.16, 0.14))
			elif col and col.has_method("take_damage"):
				var zone := "torso"
				var local_y: float = hpos.y - col.global_position.y
				if local_y >= 1.48:
					zone = "head"
				elif local_y <= 0.78:
					zone = "leg"
				var final_dmg := b.dmg * (2.3 if zone == "head" else (0.72 if zone == "leg" else 1.0))
				col.take_damage(final_dmg, dir, hpos, zone)
				if b.is_player:
					hit_any_player = true
			elif col == GameState.foot_player and not b.is_player:
				GameState.damage_player(b.dmg)
			elif col and col.has_method("take_bullet_hit"):
				col.take_bullet_hit(hpos, hnrm, dir)
				if b.is_player:
					hit_any_player = true
				# Chance of dramatic metal ricochet spark!
				if randf() < 0.25 and b.life > 0.35:
					b.pos = hpos + hnrm * 0.04
					b.vel = dir.bounce(hnrm) * b.vel.length() * 0.42
					b.dmg *= 0.35
					b.life = minf(b.life, 0.35)
					b.mesh.look_at_from_position(b.pos, b.pos + b.vel, Vector3.UP)
					continue
			elif col is RigidBody3D:
				(col as RigidBody3D).apply_impulse(dir * 22.0, hpos - col.global_position)
				GameState.spawn_fx_burst(hpos, Color(1.0, 0.80, 0.38))
			else:
				# World wall / concrete / wood
				if col and col.is_in_group("hydrant"):
					GameState.spawn_fx_burst(hpos, Color(0.55, 0.82, 1.0))
				else:
					GameState.spawn_fx_burst(hpos, Color(0.86, 0.82, 0.72))
					spawn_bullet_decal(hpos, hnrm)

			b.active = false
			b.mesh.visible = false
		else:
			b.pos = next_pos
			b.mesh.look_at_from_position(b.pos, b.pos + b.vel, Vector3.UP)

	if hit_any_player:
		GameState.hit_marker.emit()

	for c in _casings:
		if not c.active:
			continue
		c.life -= delta
		if c.life <= 0.0:
			c.active = false
			c.mesh.visible = false
			continue
		c.vel.y -= 14.0 * delta
		c.pos += c.vel * delta
		if c.pos.y < 0.14:
			c.pos.y = 0.14
			c.vel.y = absf(c.vel.y) * 0.38
			c.vel.x *= 0.65
			c.vel.z *= 0.65
			c.ang_vel *= 0.55
		c.mesh.global_position = c.pos
		c.mesh.rotation += c.ang_vel * delta
