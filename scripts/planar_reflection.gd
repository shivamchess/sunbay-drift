class_name PlanarReflection
extends Node3D

## Real-time mirrored SubViewport planar reflection camera for the ocean bay (y = -0.46).
## Mirrors the active Camera3D vertically across the water plane to reflect real skyscrapers,
## elevated Metro viaduct, yachts, piers, and sunset sky!

@export var water_y: float = -0.46
@export var resolution := Vector2i(512, 288)

var _vp: SubViewport
var _cam: Camera3D
var _target_mat: ShaderMaterial = null
var _enabled: bool = true


func setup(water_mat: ShaderMaterial) -> void:
	_target_mat = water_mat
	_vp = SubViewport.new()
	_vp.size = resolution
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_vp.world_3d = get_viewport().world_3d
	add_child(_vp)

	_cam = Camera3D.new()
	_cam.cull_mask = 0xFFFFF & ~(1 << 19)  # Exclude water mesh layer (layer 20) from reflection!
	_vp.add_child(_cam)

	if _target_mat:
		_target_mat.set_shader_parameter("planar_refl", _vp.get_texture())
		_target_mat.set_shader_parameter("has_planar", 1.0)


func set_enabled(v: bool) -> void:
	_enabled = v
	if _vp:
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if v else SubViewport.UPDATE_DISABLED
	if _target_mat:
		_target_mat.set_shader_parameter("has_planar", 1.0 if v else 0.0)


func _process(_delta: float) -> void:
	if not _enabled or not _cam or not is_inside_tree():
		return
	var main_cam := get_viewport().get_camera_3d()
	if not main_cam or main_cam == _cam:
		return

	_cam.fov = main_cam.fov
	_cam.near = main_cam.near
	_cam.far = main_cam.far

	var mp := main_cam.global_position
	var rp := Vector3(mp.x, 2.0 * water_y - mp.y, mp.z)
	var fwd := -main_cam.global_transform.basis.z
	var up := main_cam.global_transform.basis.y
	var rfwd := Vector3(fwd.x, -fwd.y, fwd.z)
	var rup := Vector3(-up.x, up.y, -up.z)
	if rup.length_squared() < 0.001 or absf(rfwd.normalized().dot(rup.normalized())) > 0.99:
		rup = Vector3.UP
	_cam.global_position = rp
	if rfwd.length_squared() > 0.001:
		_cam.look_at(rp + rfwd * 20.0, rup.normalized())
