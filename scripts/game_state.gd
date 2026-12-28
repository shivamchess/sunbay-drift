extends Node

signal stats_changed
signal settings_changed
signal hit_marker
signal mission_changed(title: String, subtitle: String, active: bool)
signal toast(msg: String)

const SETTINGS_PATH := "user://sunbay_settings.cfg"
const SAVE_PATH := "user://sunbay_save.cfg"

# Settings
var quality: int = 1  # 0=Performance, 1=Balanced, 2=High
var master_volume: float = 0.85
var muted: bool = false
var look_sensitivity: float = 1.0
var show_fps: bool = false
var time_mode: int = 0  # 0=Auto Cycle, 1=Day (13h), 2=Sunset (17.7h), 3=Night (22.5h)

# Live Day-Night Cycle (hours 0..24)
var time_of_day: float = 16.9
var is_night: bool = false

# Live Gameplay State
var game_started: bool = false
var player_health: float = 100.0
var wanted_level: int = 0
var wanted_cooldown: float = 0.0
var active_weapon: int = 0  # 0=Pistol, 1=SMG, 2=Shotgun
var knockdowns: int = 0
var crashes: int = 0
var cash: int = 250
var unlocked_areas: Array[String] = ["SUBURBS", "DOWNTOWN"]

# Missions
var mission_active: bool = false
var mission_idx: int = 0
var mission_cp_idx: int = 0
var mission_pos: Vector3 = Vector3.ZERO
var mission_reward: int = 0
var mission_title: String = ""
var missions_completed: int = 0

# Traffic Signal state (0=NS Green, 1=NS Yellow, 2=EW Green, 3=EW Yellow)
var signal_phase: int = 0
var _signal_timer: float = 0.0

# Scene refs for minimap, pooling & AI
var foot_player: Node3D = null
var active_vehicle: Node3D = null
var vehicles: Array[Node3D] = []
var police_vehicles: Array[Node3D] = []
var traffic_vehicles: Array[Node3D] = []
var npcs: Array[Node3D] = []
var world_root: Node3D = null
var sun_light: DirectionalLight3D = null
var street_lights: Array[Light3D] = []
var street_bulbs: Array[MeshInstance3D] = []

# Pooled Spark/Dust particles
var _fx_pool: Array[CPUParticles3D] = []
var _fx_idx: int = 0

# Shared Fonts
var font_display: Font
var font_display_semi: Font
var font_body: Font
var font_mono: Font

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_idx: int = 0
var _siren_player: AudioStreamPlayer


func _ready() -> void:
	_load_fonts()
	_load_settings()
	_load_save()
	_apply_audio()
	_apply_graphics()

	for _i in range(6):
		var ap := AudioStreamPlayer.new()
		add_child(ap)
		_sfx_pool.append(ap)

	_siren_player = AudioStreamPlayer.new()
	var s_stream := load("res://assets/audio/police_siren.wav") as AudioStreamWAV
	if s_stream:
		s_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s_stream.loop_end = int(s_stream.get_length() * s_stream.mix_rate)
		_siren_player.stream = s_stream
		_siren_player.volume_db = -18.0
	add_child(_siren_player)


func _load_fonts() -> void:
	if ResourceLoader.exists("res://assets/fonts/BarlowCondensed-Bold.ttf"):
		font_display = load("res://assets/fonts/BarlowCondensed-Bold.ttf")
	if ResourceLoader.exists("res://assets/fonts/BarlowCondensed-SemiBold.ttf"):
		font_display_semi = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	if ResourceLoader.exists("res://assets/fonts/Inter.ttf"):
		var f := load("res://assets/fonts/Inter.ttf") as FontFile
		var fv := FontVariation.new()
		fv.base_font = f
		fv.variation_opentype = {2003265652: 500}
		font_body = fv
	if ResourceLoader.exists("res://assets/fonts/JetBrainsMono.ttf"):
		var mf := load("res://assets/fonts/JetBrainsMono.ttf") as FontFile
		var mfv := FontVariation.new()
		mfv.base_font = mf
		mfv.variation_opentype = {2003265652: 500}
		font_mono = mfv


func init_fx_pool(parent: Node3D) -> void:
	_fx_pool.clear()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.80, 0.36, 0.92)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var q := QuadMesh.new()
	q.size = Vector2(0.14, 0.14)
	q.material = mat
	for _i in range(8):
		var fx := CPUParticles3D.new()
		fx.one_shot = true
		fx.emitting = false
		fx.explosiveness = 0.90
		fx.amount = 10
		fx.lifetime = 0.40
		fx.spread = 85.0
		fx.initial_velocity_min = 3.0
		fx.initial_velocity_max = 8.5
		fx.mesh = q
		parent.add_child(fx)
		_fx_pool.append(fx)


func spawn_fx_burst(pos: Vector3, col := Color(1.0, 0.80, 0.36)) -> void:
	if _fx_pool.is_empty():
		return
	var fx := _fx_pool[_fx_idx % _fx_pool.size()]
	_fx_idx += 1
	if not is_instance_valid(fx):
		return
	fx.global_position = pos
	fx.color = col
	fx.restart()


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	quality = clampi(int(cfg.get_value("gfx", "quality", 1)), 0, 2)
	master_volume = clampf(float(cfg.get_value("audio", "vol", 0.85)), 0.0, 1.0)
	muted = bool(cfg.get_value("audio", "muted", false))
	look_sensitivity = clampf(float(cfg.get_value("ctrl", "sens", 1.0)), 0.5, 2.0)
	show_fps = bool(cfg.get_value("ui", "fps", false))
	time_mode = clampi(int(cfg.get_value("world", "time_mode", 0)), 0, 3)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("gfx", "quality", quality)
	cfg.set_value("audio", "vol", master_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("ctrl", "sens", look_sensitivity)
	cfg.set_value("ui", "fps", show_fps)
	cfg.set_value("world", "time_mode", time_mode)
	cfg.save(SETTINGS_PATH)
	_apply_audio()
	_apply_graphics()
	settings_changed.emit()


func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("save", "cash", cash)
	cfg.set_value("save", "crashes", crashes)
	cfg.set_value("save", "knockdowns", knockdowns)
	cfg.set_value("save", "missions_completed", missions_completed)
	cfg.set_value("save", "time_of_day", time_of_day)
	cfg.set_value("save", "unlocked", unlocked_areas)
	var p := get_active_pos()
	cfg.set_value("save", "px", p.x)
	cfg.set_value("save", "py", maxf(0.4, p.y))
	cfg.set_value("save", "pz", p.z)
	cfg.save(SAVE_PATH)


func _load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	cash = int(cfg.get_value("save", "cash", 250))
	crashes = int(cfg.get_value("save", "crashes", 0))
	knockdowns = int(cfg.get_value("save", "knockdowns", 0))
	missions_completed = int(cfg.get_value("save", "missions_completed", 0))
	time_of_day = clampf(float(cfg.get_value("save", "time_of_day", 16.9)), 0.0, 24.0)
	var arr = cfg.get_value("save", "unlocked", ["SUBURBS", "DOWNTOWN"])
	if arr is Array:
		unlocked_areas.clear()
		for a in arr:
			unlocked_areas.append(str(a))


func has_saved_pos() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func get_saved_pos() -> Vector3:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return Vector3(-12.5, 0.25, 41.5)
	return Vector3(
		float(cfg.get_value("save", "px", -12.5)),
		float(cfg.get_value("save", "py", 0.3)),
		float(cfg.get_value("save", "pz", 41.5))
	)


func _apply_audio() -> void:
	AudioServer.set_bus_mute(0, muted or master_volume <= 0.01)
	AudioServer.set_bus_volume_db(0, linear_to_db(max(master_volume, 0.001)))


func _apply_graphics() -> void:
	var vp := get_viewport()
	if vp:
		match quality:
			0:
				vp.scaling_3d_scale = 0.78
				vp.msaa_3d = Viewport.MSAA_DISABLED
			1:
				vp.scaling_3d_scale = 0.92
				vp.msaa_3d = Viewport.MSAA_DISABLED
			2:
				vp.scaling_3d_scale = 1.0
				vp.msaa_3d = Viewport.MSAA_2X
	if sun_light:
		sun_light.shadow_enabled = true
		sun_light.directional_shadow_max_distance = 80.0 if quality == 0 else (120.0 if quality == 1 else 165.0)


func play_sfx(path: String, volume_db: float = -4.0, pitch: float = 1.0) -> void:
	if muted or master_volume <= 0.01:
		return
	var st := load(path) as AudioStream
	if not st:
		return
	var ap := _sfx_pool[_sfx_idx % _sfx_pool.size()]
	_sfx_idx += 1
	ap.stream = st
	ap.volume_db = volume_db
	ap.pitch_scale = pitch
	ap.play()


func add_wanted(amount: int = 1) -> void:
	wanted_level = clampi(wanted_level + amount, 0, 3)
	wanted_cooldown = 28.0 + wanted_level * 8.0
	if wanted_level > 0 and _siren_player.stream and not _siren_player.playing:
		_siren_player.play()
	stats_changed.emit()


func clear_wanted() -> void:
	wanted_level = 0
	wanted_cooldown = 0.0
	if _siren_player.playing:
		_siren_player.stop()
	stats_changed.emit()


func damage_player(dmg: float) -> void:
	if not game_started:
		return
	player_health = max(0.0, player_health - dmg)
	stats_changed.emit()
	if player_health <= 0.0:
		player_health = 100.0
		clear_wanted()
		if active_vehicle and active_vehicle.has_method("exit_vehicle"):
			active_vehicle.exit_vehicle()
		if foot_player:
			foot_player.global_position = Vector3(-16, 1.2, 43)
		toast.emit("Respawned at home block")
		stats_changed.emit()


func unlock_area(area_name: String) -> void:
	if not unlocked_areas.has(area_name):
		unlocked_areas.append(area_name)
		toast.emit("AREA UNLOCKED: " + area_name)
		save_game()


func get_active_pos() -> Vector3:
	if active_vehicle and is_instance_valid(active_vehicle):
		return active_vehicle.global_position
	if foot_player and is_instance_valid(foot_player):
		return foot_player.global_position
	return Vector3.ZERO


func get_active_yaw() -> float:
	if active_vehicle and is_instance_valid(active_vehicle):
		return active_vehicle.rotation.y
	if foot_player and is_instance_valid(foot_player):
		return foot_player.rotation.y
	return 0.0


func _process(delta: float) -> void:
	# Traffic signal cycle: 7s Green, 1.6s Yellow, 7s EW Green, 1.6s Yellow
	_signal_timer += delta
	match signal_phase:
		0, 2:
			if _signal_timer >= 7.0:
				_signal_timer = 0.0
				signal_phase = (signal_phase + 1) % 4
		1, 3:
			if _signal_timer >= 1.6:
				_signal_timer = 0.0
				signal_phase = (signal_phase + 1) % 4

	# Day-night cycle clock
	match time_mode:
		0: time_of_day = fmod(time_of_day + delta * 0.14, 24.0)  # ~2.8 min full cycle!
		1: time_of_day = 13.0
		2: time_of_day = 17.65
		3: time_of_day = 22.8
	is_night = (time_of_day < 6.0 or time_of_day >= 18.2)

	if wanted_level > 0 and game_started:
		wanted_cooldown -= delta
		if wanted_cooldown <= 0.0:
			wanted_level = maxi(0, wanted_level - 1)
			wanted_cooldown = 20.0 if wanted_level > 0 else 0.0
			if wanted_level == 0 and _siren_player.playing:
				_siren_player.stop()
			stats_changed.emit()
	elif _siren_player.playing:
		_siren_player.stop()


func reset_refs() -> void:
	vehicles.clear()
	police_vehicles.clear()
	traffic_vehicles.clear()
	npcs.clear()
	street_lights.clear()
	street_bulbs.clear()
	_fx_pool.clear()
	active_vehicle = null
	foot_player = null
	player_health = 100.0
	clear_wanted()
