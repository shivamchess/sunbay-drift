extends Node

signal stats_changed
signal settings_changed
signal hit_marker

const SETTINGS_PATH := "user://sunbay_settings.cfg"

# Settings
var quality: int = 1  # 0=Performance, 1=Balanced (crisp sun shadows!), 2=High
var master_volume: float = 0.85
var muted: bool = false
var look_sensitivity: float = 1.0
var show_fps: bool = false

# Live Gameplay State
var game_started: bool = false
var player_health: float = 100.0
var wanted_level: int = 0  # 0..3 stars
var wanted_cooldown: float = 0.0
var active_weapon: int = 0  # 0=Pistol, 1=SMG, 2=Shotgun
var knockdowns: int = 0
var crashes: int = 0
var cash: int = 250

# Scene refs for minimap & AI
var foot_player: Node3D = null
var active_vehicle: Node3D = null
var vehicles: Array[Node3D] = []
var police_vehicles: Array[Node3D] = []
var npcs: Array[Node3D] = []
var world_root: Node3D = null
var sun_light: DirectionalLight3D = null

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
		_siren_player.volume_db = -14.0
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


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	quality = clampi(int(cfg.get_value("gfx", "quality", 1)), 0, 2)
	master_volume = clampf(float(cfg.get_value("audio", "vol", 0.85)), 0.0, 1.0)
	muted = bool(cfg.get_value("audio", "muted", false))
	look_sensitivity = clampf(float(cfg.get_value("ctrl", "sens", 1.0)), 0.5, 2.0)
	show_fps = bool(cfg.get_value("ui", "fps", false))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("gfx", "quality", quality)
	cfg.set_value("audio", "vol", master_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("ctrl", "sens", look_sensitivity)
	cfg.set_value("ui", "fps", show_fps)
	cfg.save(SETTINGS_PATH)
	_apply_audio()
	_apply_graphics()
	settings_changed.emit()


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
		sun_light.directional_shadow_max_distance = 75.0 if quality == 0 else (120.0 if quality == 1 else 165.0)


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
		# Clean respawn without frustrating stuck state
		player_health = 100.0
		clear_wanted()
		if active_vehicle and active_vehicle.has_method("exit_vehicle"):
			active_vehicle.exit_vehicle()
		if foot_player:
			foot_player.global_position = Vector3(-16, 1.2, 46)
		stats_changed.emit()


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
	npcs.clear()
	active_vehicle = null
	foot_player = null
	player_health = 100.0
	clear_wanted()
