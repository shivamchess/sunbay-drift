class_name SunbayHUD
extends CanvasLayer

signal play_pressed

const GLASS := Color(0.055, 0.072, 0.098, 0.80)
const GLASS_DEEP := Color(0.04, 0.052, 0.072, 0.94)
const WHITE := Color(0.95, 0.96, 0.97, 1.0)
const MUTED := Color(0.76, 0.80, 0.85, 0.92)
const CRIMSON := Color(0.90, 0.22, 0.23, 1.0)
const CYAN := Color(0.24, 0.72, 0.90, 1.0)
const GOLD := Color(0.98, 0.80, 0.24, 1.0)
const LINE := Color(1.0, 1.0, 1.0, 0.16)

var _menu_root: Control
var _hud_root: Control
var _foot_ctrl: Control
var _drive_ctrl: Control
var _pause_root: Control
var _settings_root: Control
var _howto_root: Control

# HUD widgets
var _minimap: Control
var _speed_box: Control
var _speed_val: Label
var _veh_name: Label
var _hull_fill: ColorRect
var _hp_fill: ColorRect
var _stars: Array[Label] = []
var _cash_lbl: Label
var _ammo_lbl: Label
var _weapon_btn: Button
var _enter_btn: Button
var _cam_btn: Button
var _foot_cam_btn: Button
var _fps_lbl: Label
var _crosshair: Control
var _hit_x: Label

# Touch joystick on foot
var _joy_base: Panel
var _joy_knob: Panel
var _joy_idx: int = -1
var _joy_center: Vector2 = Vector2.ZERO
var _look_idx: int = -1
var _last_look: Vector2 = Vector2.ZERO

# Settings widgets
var _vol_sl: HSlider
var _sens_sl: HSlider
var _qual_btns: Array[Button] = []
var _fps_tog: Button
var _time_btn: Button
var _mission_box: PanelContainer
var _mission_t: Label
var _mission_s: Label
var _toast_lbl: Label
var _toast_token: int = 0
var _caller: String = "menu"


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_menu()
	_build_hud()
	_build_pause()
	_build_settings()
	_build_howto()
	GameState.stats_changed.connect(_refresh_stats)
	GameState.settings_changed.connect(_sync_settings)
	GameState.hit_marker.connect(_flash_hit)
	GameState.mission_changed.connect(_on_mission_changed)
	GameState.toast.connect(_show_toast)
	_refresh_stats()
	_sync_settings()


func _box(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 4, bw: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	return sb


func _font(c: Control, kind: String, sz: int, col: Color) -> void:
	c.add_theme_font_size_override("font_size", sz)
	c.add_theme_color_override("font_color", col)
	var f: Font = null
	match kind:
		"disp": f = GameState.font_display
		"semi": f = GameState.font_display_semi
		"mono": f = GameState.font_mono
		_: f = GameState.font_body
	if f:
		c.add_theme_font_override("font", f)


func _place(c: Control, ax: float, ay: float, ox: float, oy: float, w: float, h: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = ox
	c.offset_top = oy
	c.offset_right = ox + w
	c.offset_bottom = oy + h


func _build_menu() -> void:
	_menu_root = Control.new()
	_menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_menu_root)

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.42, 0.80, 1.0])
	grad.colors = PackedColorArray([
		Color(0.025, 0.04, 0.075, 0.88),
		Color(0.025, 0.04, 0.075, 0.52),
		Color(0.025, 0.04, 0.075, 0.14),
		Color(0.025, 0.04, 0.075, 0.0),
	])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_LINEAR
	gtex.fill_from = Vector2(0, 0.5)
	gtex.fill_to = Vector2(1, 0.5)
	var scrim := TextureRect.new()
	scrim.texture = gtex
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(scrim)

	var v := VBoxContainer.new()
	_place(v, 0.0, 0.5, 68, -210, 480, 420)
	v.add_theme_constant_override("separation", 12)
	_menu_root.add_child(v)

	var tag := Label.new()
	tag.text = "OPEN-WORLD COASTAL SANDBOX  •  V2.0 HD"
	_font(tag, "mono", 13, CYAN)
	v.add_child(tag)

	var title := Label.new()
	title.text = "SUNBAY\nDRIFT"
	_font(title, "disp", 82, WHITE)
	title.add_theme_constant_override("line_spacing", -12)
	v.add_child(title)

	var sub := Label.new()
	sub.text = "HD Supercars • Sport Bikes • Trucks • Animated Characters\nPBR Coastal City • HDRI Sky • Ocean Reflections • Police Chase"
	_font(sub, "body", 16, MUTED)
	v.add_child(sub)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 10)
	v.add_child(sp)

	var play_btn := _big_btn("PLAY CITY", Vector2(264, 62), true)
	play_btn.pressed.connect(func() -> void:
		_menu_root.visible = false
		_hud_root.visible = true
		GameState.game_started = true
		GameState.set_paused(false)
		play_pressed.emit()
	)
	v.add_child(play_btn)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var how_btn := _big_btn("CONTROLS & CREDITS", Vector2(198, 48), false)
	how_btn.pressed.connect(func() -> void:
		_caller = "menu"
		_menu_root.visible = false
		_howto_root.visible = true
	)
	row.add_child(how_btn)
	var set_btn := _big_btn("SETTINGS", Vector2(142, 48), false)
	set_btn.pressed.connect(func() -> void:
		_caller = "menu"
		_menu_root.visible = false
		_settings_root.visible = true
	)
	row.add_child(set_btn)


func _big_btn(txt: String, min_sz: Vector2, primary: bool) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = min_sz
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.focus_mode = Control.FOCUS_NONE
	_font(b, "disp", 24 if primary else 18, WHITE)
	b.add_theme_stylebox_override("normal", _box(CRIMSON if primary else GLASS, Color(1, 1, 1, 0.24), 4, 0 if primary else 1))
	b.add_theme_stylebox_override("hover", _box(Color(0.96, 0.30, 0.30) if primary else Color(0.14, 0.18, 0.24, 0.9), WHITE, 4, 1))
	b.add_theme_stylebox_override("pressed", _box(Color(0.70, 0.15, 0.16) if primary else Color(0.08, 0.10, 0.14, 0.95), CYAN, 4, 1))
	return b


func _pad_btn(txt: String, sz: Vector2, accent := Color(0, 0, 0, 0)) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	_font(b, "disp", 20, WHITE)
	var bg := Color(accent.r, accent.g, accent.b, 0.82) if accent.a > 0.0 else GLASS
	var br := Color(1, 1, 1, 0.28)
	b.add_theme_stylebox_override("normal", _box(bg, br, 8, 1))
	b.add_theme_stylebox_override("hover", _box(bg.lightened(0.12), WHITE, 8, 2))
	b.add_theme_stylebox_override("pressed", _box(CYAN if accent.a == 0.0 else bg.darkened(0.18), WHITE, 8, 2))
	return b


# ================= LIVE 2D MINIMAP WITH BUILDING FOOTPRINTS =================
class MinimapView extends Control:
	func _draw() -> void:
		var s := size
		var c := s * 0.5
		var scale_m := 0.56
		var ppos := GameState.get_active_pos()
		var pyaw := GameState.get_active_yaw()

		# Land base
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.10, 0.16, 0.18, 0.94))
		# Ocean bay north (Z < -99)
		var bay_y := c.y + (-99.0 - ppos.z) * scale_m
		draw_rect(Rect2(0, 0, s.x, clampf(bay_y, 0.0, s.y)), Color(0.08, 0.34, 0.56, 0.96))
		# Golden beach strip
		var b_y2 := c.y + (-91.0 - ppos.z) * scale_m
		draw_rect(Rect2(0, clampf(bay_y, 0, s.y), s.x, maxf(0, clampf(b_y2, 0, s.y) - clampf(bay_y, 0, s.y))), Color(0.76, 0.67, 0.48, 0.88))

		# Wooden piers
		for px: float in [-32.0, 32.0]:
			var sx: float = c.x + (px - 4.0 - ppos.x) * scale_m
			var sy: float = c.y + (-137.0 - ppos.z) * scale_m
			draw_rect(Rect2(sx, sy, 8.0 * scale_m, 44.0 * scale_m), Color(0.50, 0.36, 0.22))

		# Asphalt Road grid (clip N-S roads at promenade Z=-88)
		var road_top_y := clampf(c.y + (-88.0 - ppos.z) * scale_m, 0.0, s.y)
		for rz in [-84.0, -24.0, 36.0, 96.0]:
			var ry: float = c.y + (float(rz) - ppos.z) * scale_m
			if ry >= -8 and ry <= s.y + 8:
				draw_rect(Rect2(0, ry - 3.6, s.x, 7.2), Color(0.24, 0.26, 0.30))
		for rx in [-96.0, -32.0, 32.0, 96.0]:
			var cx: float = c.x + (float(rx) - ppos.x) * scale_m
			if cx >= -8 and cx <= s.x + 8 and road_top_y < s.y:
				draw_rect(Rect2(cx - 3.6, road_top_y, 7.2, s.y - road_top_y), Color(0.24, 0.26, 0.30))

		# Actual Building Footprints
		for br: Rect2 in GameState.building_rects:
			var r := Rect2(c.x + (br.position.x - ppos.x) * scale_m, c.y + (br.position.y - ppos.z) * scale_m, br.size.x * scale_m, br.size.y * scale_m)
			if r.intersects(Rect2(Vector2.ZERO, s)):
				draw_rect(r, Color(0.32, 0.36, 0.42, 0.85))

		# Auto-Repair Bay marker (green dot at 54, -35)
		var rp := c + Vector2(54.0 - ppos.x, -35.0 - ppos.z) * scale_m
		if Rect2(4, 4, s.x - 8, s.y - 8).has_point(rp):
			draw_circle(rp, 4.2, Color(0.22, 0.90, 0.56))

		# Mission checkpoint gold beacon
		if GameState.mission_active:
			var mp := c + Vector2(GameState.mission_pos.x - ppos.x, GameState.mission_pos.z - ppos.z) * scale_m
			mp.x = clampf(mp.x, 8.0, s.x - 8.0)
			mp.y = clampf(mp.y, 8.0, s.y - 8.0)
			draw_circle(mp, 5.5, Color(0.98, 0.80, 0.20, 0.96))

		# Vehicles
		for v in GameState.vehicles:
			if not is_instance_valid(v) or v == GameState.active_vehicle:
				continue
			var vp := c + Vector2(v.global_position.x - ppos.x, v.global_position.z - ppos.z) * scale_m
			if Rect2(4, 4, s.x - 8, s.y - 8).has_point(vp):
				var dv := v as DrivableVehicle
				var col := Color(0.26, 0.78, 0.95)
				if dv and dv.is_police:
					col = Color(0.95, 0.22, 0.22) if (GameState.wanted_level > 0 and fmod(Time.get_ticks_msec() * 0.006, 1.0) > 0.5) else Color(0.24, 0.52, 0.98)
				elif dv and dv.is_traffic:
					col = Color(0.76, 0.78, 0.82)
				draw_circle(vp, 4.2 if (dv and dv.is_police) else 3.1, col)

		# Player chevron + FOV wedge
		var fwd := Vector2(-sin(pyaw), -cos(pyaw)) if GameState.active_vehicle == null else Vector2(sin(pyaw), cos(pyaw))
		var perp := Vector2(-fwd.y, fwd.x)
		var fov := PackedVector2Array([c, c + (fwd * 18.0 + perp * 11.0), c + (fwd * 18.0 - perp * 11.0)])
		draw_colored_polygon(fov, Color(1, 1, 1, 0.14))
		var tri := PackedVector2Array([c + fwd * 8.0, c - fwd * 5.0 + perp * 5.0, c - fwd * 5.0 - perp * 5.0])
		draw_colored_polygon(tri, Color(1, 1, 1))
		draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, 0.35), false, 2.0)


func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.visible = false
	add_child(_hud_root)

	# TOP-LEFT: Live 2D Minimap
	_minimap = MinimapView.new()
	_place(_minimap, 0.0, 0.0, 22, 18, 146, 146)
	_minimap.clip_contents = true
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_minimap)

	var cash_box := PanelContainer.new()
	_place(cash_box, 0.0, 0.0, 22, 170, 190, 28)
	var csb := _box(GLASS, LINE, 3, 1)
	csb.content_margin_left = 10
	csb.content_margin_right = 10
	csb.content_margin_top = 4
	csb.content_margin_bottom = 4
	cash_box.add_theme_stylebox_override("panel", csb)
	_hud_root.add_child(cash_box)
	_cash_lbl = Label.new()
	_font(_cash_lbl, "mono", 12, WHITE)
	cash_box.add_child(_cash_lbl)

	_mission_box = PanelContainer.new()
	_place(_mission_box, 0.0, 0.0, 22, 204, 210, 48)
	var msb := _box(GLASS, Color(0.98, 0.80, 0.22, 0.55), 3, 1)
	msb.border_width_left = 3
	msb.content_margin_left = 10
	msb.content_margin_right = 12
	msb.content_margin_top = 5
	msb.content_margin_bottom = 5
	_mission_box.add_theme_stylebox_override("panel", msb)
	_hud_root.add_child(_mission_box)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 1)
	_mission_box.add_child(mv)
	_mission_t = Label.new()
	_mission_t.text = "COASTAL SPRINT"
	_font(_mission_t, "disp", 17, GOLD)
	mv.add_child(_mission_t)
	_mission_s = Label.new()
	_mission_s.text = "CHECKPOINT 1 / 3  •  +$400"
	_font(_mission_s, "mono", 11, WHITE)
	mv.add_child(_mission_s)

	_toast_lbl = Label.new()
	_place(_toast_lbl, 0.5, 0.0, -260, 22, 520, 38)
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_font(_toast_lbl, "disp", 26, GOLD)
	_toast_lbl.visible = false
	_hud_root.add_child(_toast_lbl)

	_fps_lbl = Label.new()
	_place(_fps_lbl, 0.0, 0.0, 178, 22, 100, 24)
	_font(_fps_lbl, "mono", 13, Color(0.75, 0.96, 0.72))
	_fps_lbl.visible = GameState.show_fps
	_hud_root.add_child(_fps_lbl)

	# TOP-RIGHT: Wanted Stars, Health Bar, Speedometer, Pause
	var tr := VBoxContainer.new()
	_place(tr, 1.0, 0.0, -248, 18, 226, 200)
	tr.add_theme_constant_override("separation", 6)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(tr)

	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_END
	top_row.add_theme_constant_override("separation", 8)
	tr.add_child(top_row)

	for _i in range(3):
		var st := Label.new()
		st.text = "★"
		_font(st, "disp", 30, Color(1, 1, 1, 0.22))
		top_row.add_child(st)
		_stars.append(st)

	var pbtn := _pad_btn("||", Vector2(56, 48))
	pbtn.pressed.connect(func() -> void:
		_pause_root.visible = true
		GameState.set_paused(true)
	)
	top_row.add_child(pbtn)

	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0, 0, 0, 0.55)
	hp_bg.custom_minimum_size = Vector2(180, 9)
	hp_bg.size_flags_horizontal = Control.SIZE_SHRINK_END
	tr.add_child(hp_bg)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.28, 0.84, 0.44)
	_hp_fill.size = Vector2(180, 9)
	hp_bg.add_child(_hp_fill)

	_speed_box = PanelContainer.new()
	_speed_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	var ssb := _box(GLASS, LINE, 4, 1)
	ssb.content_margin_left = 14
	ssb.content_margin_right = 14
	ssb.content_margin_top = 8
	ssb.content_margin_bottom = 8
	_speed_box.add_theme_stylebox_override("panel", ssb)
	_speed_box.visible = false
	tr.add_child(_speed_box)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 2)
	_speed_box.add_child(sv)
	_veh_name = Label.new()
	_veh_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_font(_veh_name, "mono", 11, CYAN)
	sv.add_child(_veh_name)
	_speed_val = Label.new()
	_speed_val.text = "0 KM/H"
	_speed_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_font(_speed_val, "disp", 34, WHITE)
	sv.add_child(_speed_val)
	var hull_bg := ColorRect.new()
	hull_bg.color = Color(1, 1, 1, 0.16)
	hull_bg.custom_minimum_size = Vector2(138, 6)
	sv.add_child(hull_bg)
	_hull_fill = ColorRect.new()
	_hull_fill.color = CYAN
	_hull_fill.size = Vector2(138, 6)
	hull_bg.add_child(_hull_fill)

	# Center crosshair + hit marker
	_crosshair = Control.new()
	_place(_crosshair, 0.5, 0.5, 0, 0, 0, 0)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_crosshair)
	for r in [Rect2(-10, -1, 6, 2), Rect2(4, -1, 6, 2), Rect2(-1, -10, 2, 6), Rect2(-1, 4, 2, 6)]:
		var bar := ColorRect.new()
		bar.color = Color(1, 1, 1, 0.85)
		bar.position = r.position
		bar.size = r.size
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(bar)
	_hit_x = Label.new()
	_hit_x.text = "×"
	_hit_x.position = Vector2(-12, -22)
	_font(_hit_x, "disp", 34, CRIMSON)
	_hit_x.visible = false
	_crosshair.add_child(_hit_x)

	# ================= ON-FOOT CONTROLS =================
	_foot_ctrl = Control.new()
	_foot_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_foot_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_foot_ctrl)

	_joy_base = Panel.new()
	_place(_joy_base, 0.0, 1.0, 38, -190, 148, 148)
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.add_theme_stylebox_override("panel", _box(Color(0.06, 0.08, 0.12, 0.42), Color(1, 1, 1, 0.34), 74, 2))
	_foot_ctrl.add_child(_joy_base)

	_joy_knob = Panel.new()
	_joy_knob.size = Vector2(58, 58)
	_joy_knob.position = Vector2(45, 45)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_knob.add_theme_stylebox_override("panel", _box(Color(0.95, 0.96, 0.97, 0.80), CYAN, 29, 2))
	_joy_base.add_child(_joy_knob)

	var fire_btn := _pad_btn("FIRE", Vector2(106, 102), CRIMSON)
	_place(fire_btn, 1.0, 1.0, -134, -134, 106, 102)
	fire_btn.button_down.connect(func() -> void:
		if GameState.foot_player:
			GameState.foot_player.firing_held = true
			GameState.foot_player.fire_once()
	)
	fire_btn.button_up.connect(func() -> void:
		if GameState.foot_player:
			GameState.foot_player.firing_held = false
	)
	_foot_ctrl.add_child(fire_btn)

	var jump_btn := _pad_btn("JUMP", Vector2(88, 66))
	_place(jump_btn, 1.0, 1.0, -236, -98, 88, 66)
	jump_btn.pressed.connect(func() -> void:
		if GameState.foot_player:
			GameState.foot_player.jump()
	)
	_foot_ctrl.add_child(jump_btn)

	var rel_btn := _pad_btn("RELOAD", Vector2(88, 48))
	_place(rel_btn, 1.0, 1.0, -236, -158, 88, 48)
	rel_btn.pressed.connect(func() -> void:
		if GameState.foot_player:
			GameState.foot_player.reload_weapon()
	)
	_foot_ctrl.add_child(rel_btn)

	_foot_cam_btn = _pad_btn("CAM: 3P", Vector2(104, 46))
	_place(_foot_cam_btn, 1.0, 1.0, -278, -214, 104, 46)
	_foot_cam_btn.pressed.connect(func() -> void:
		if GameState.foot_player:
			GameState.foot_player.toggle_camera()
	)
	_foot_ctrl.add_child(_foot_cam_btn)

	_weapon_btn = _pad_btn("PISTOL", Vector2(126, 56))
	_place(_weapon_btn, 1.0, 1.0, -154, -206, 126, 56)
	_weapon_btn.pressed.connect(func() -> void:
		if GameState.foot_player:
			GameState.foot_player.cycle_weapon()
	)
	_foot_ctrl.add_child(_weapon_btn)

	var ammo_box := PanelContainer.new()
	_place(ammo_box, 1.0, 1.0, -154, -242, 126, 28)
	var asb := _box(GLASS, LINE, 3, 1)
	asb.content_margin_left = 10
	asb.content_margin_right = 10
	asb.content_margin_top = 3
	asb.content_margin_bottom = 3
	ammo_box.add_theme_stylebox_override("panel", asb)
	_foot_ctrl.add_child(ammo_box)
	_ammo_lbl = Label.new()
	_ammo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_font(_ammo_lbl, "mono", 13, WHITE)
	ammo_box.add_child(_ammo_lbl)

	_enter_btn = _pad_btn("ENTER CAR", Vector2(246, 62), Color(0.14, 0.56, 0.78))
	_place(_enter_btn, 0.5, 1.0, -123, -108, 246, 62)
	_enter_btn.visible = false
	_enter_btn.pressed.connect(func() -> void:
		if GameState.foot_player:
			GameState.foot_player.try_enter_vehicle()
	)
	_foot_ctrl.add_child(_enter_btn)

	# ================= DRIVING PEDALS =================
	_drive_ctrl = Control.new()
	_drive_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drive_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_ctrl.visible = false
	_hud_root.add_child(_drive_ctrl)

	var left_btn := _pad_btn("◄", Vector2(104, 96))
	_place(left_btn, 0.0, 1.0, 36, -126, 104, 96)
	_font(left_btn, "disp", 40, WHITE)
	left_btn.button_down.connect(func() -> void: _set_drive("steer", 1.0))
	left_btn.button_up.connect(func() -> void: _set_drive("steer", 0.0))
	_drive_ctrl.add_child(left_btn)

	var right_btn := _pad_btn("►", Vector2(104, 96))
	_place(right_btn, 0.0, 1.0, 154, -126, 104, 96)
	_font(right_btn, "disp", 40, WHITE)
	right_btn.button_down.connect(func() -> void: _set_drive("steer", -1.0))
	right_btn.button_up.connect(func() -> void: _set_drive("steer", 0.0))
	_drive_ctrl.add_child(right_btn)

	var gas_btn := _pad_btn("GAS", Vector2(106, 128), Color(0.16, 0.62, 0.36))
	_place(gas_btn, 1.0, 1.0, -132, -156, 106, 128)
	gas_btn.button_down.connect(func() -> void: _set_drive("gas", 1.0))
	gas_btn.button_up.connect(func() -> void: _set_drive("gas", 0.0))
	_drive_ctrl.add_child(gas_btn)

	var brk_btn := _pad_btn("BRAKE\nREV", Vector2(98, 92), CRIMSON)
	_place(brk_btn, 1.0, 1.0, -246, -120, 98, 92)
	_font(brk_btn, "disp", 17, WHITE)
	brk_btn.button_down.connect(func() -> void: _set_drive("brake", 1.0))
	brk_btn.button_up.connect(func() -> void: _set_drive("brake", 0.0))
	_drive_ctrl.add_child(brk_btn)

	var drift_btn := _pad_btn("DRIFT", Vector2(98, 60))
	_place(drift_btn, 1.0, 1.0, -246, -192, 98, 60)
	drift_btn.button_down.connect(func() -> void: _set_drive("drift", 1.0))
	drift_btn.button_up.connect(func() -> void: _set_drive("drift", 0.0))
	_drive_ctrl.add_child(drift_btn)

	_cam_btn = _pad_btn("CAM: 3P", Vector2(106, 56))
	_place(_cam_btn, 1.0, 1.0, -132, -226, 106, 56)
	_cam_btn.pressed.connect(func() -> void:
		var v := GameState.active_vehicle as DrivableVehicle
		if v:
			v.toggle_camera()
			_cam_btn.text = "CAM: " + ("1P" if v.first_person else "3P")
	)
	_drive_ctrl.add_child(_cam_btn)

	var exit_btn := _pad_btn("EXIT", Vector2(104, 60), Color(0.20, 0.24, 0.30))
	_place(exit_btn, 0.0, 1.0, 36, -200, 104, 60)
	exit_btn.pressed.connect(func() -> void:
		var v := GameState.active_vehicle as DrivableVehicle
		if v:
			v.exit_vehicle()
	)
	_drive_ctrl.add_child(exit_btn)


func _set_drive(kind: String, val: float) -> void:
	var v := GameState.active_vehicle as DrivableVehicle
	if not v:
		return
	match kind:
		"steer": v.touch_steer = val
		"gas": v.touch_gas = val
		"brake": v.touch_brake = val
		"drift": v.touch_drift = (val > 0.5)


func _build_pause() -> void:
	_pause_root = _dim()
	add_child(_pause_root)
	var card := _sheet(Vector2(380, 470))
	_pause_root.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	var t := Label.new()
	t.text = "PAUSED"
	_font(t, "disp", 38, WHITE)
	v.add_child(t)
	var r := _big_btn("RESUME", Vector2(320, 54), true)
	r.pressed.connect(func() -> void:
		_pause_root.visible = false
		GameState.set_paused(false)
	)
	v.add_child(r)
	var st := _big_btn("SETTINGS", Vector2(320, 50), false)
	st.pressed.connect(func() -> void:
		_caller = "pause"
		_pause_root.visible = false
		_settings_root.visible = true
	)
	v.add_child(st)
	var cl := _big_btn("CLEAR WANTED", Vector2(320, 50), false)
	cl.pressed.connect(func() -> void:
		GameState.clear_wanted()
		_pause_root.visible = false
		GameState.set_paused(false)
	)
	v.add_child(cl)
	_time_btn = _big_btn("TIME: AUTO", Vector2(320, 48), false)
	_time_btn.pressed.connect(func() -> void:
		GameState.time_mode = (GameState.time_mode + 1) % 4
		GameState.save_settings()
		var names := ["AUTO", "DAY", "SUNSET", "NIGHT"]
		_time_btn.text = "TIME: " + names[GameState.time_mode]
	)
	v.add_child(_time_btn)
	var sv := _big_btn("SAVE GAME", Vector2(320, 48), false)
	sv.pressed.connect(func() -> void:
		GameState.save_game()
		_pause_root.visible = false
		GameState.set_paused(false)
		_show_toast("PROGRESS SAVED")
	)
	v.add_child(sv)
	var rs := _big_btn("RESTART CITY", Vector2(320, 48), false)
	rs.pressed.connect(func() -> void:
		_pause_root.visible = false
		GameState.reset_refs()
		get_tree().reload_current_scene()
	)
	v.add_child(rs)


func _build_settings() -> void:
	_settings_root = _dim()
	add_child(_settings_root)
	var card := _sheet(Vector2(500, 420))
	_settings_root.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	var t := Label.new()
	t.text = "SETTINGS"
	_font(t, "disp", 36, WHITE)
	v.add_child(t)

	var vl := Label.new()
	vl.text = "MASTER VOLUME"
	_font(vl, "mono", 12, MUTED)
	v.add_child(vl)
	_vol_sl = HSlider.new()
	_vol_sl.min_value = 0.0
	_vol_sl.max_value = 1.0
	_vol_sl.step = 0.05
	_vol_sl.value_changed.connect(func(val: float) -> void:
		GameState.master_volume = val
		GameState.muted = val <= 0.01
		GameState.save_settings()
	)
	v.add_child(_vol_sl)

	var sl := Label.new()
	sl.text = "LOOK SENSITIVITY"
	_font(sl, "mono", 12, MUTED)
	v.add_child(sl)
	_sens_sl = HSlider.new()
	_sens_sl.min_value = 0.5
	_sens_sl.max_value = 2.0
	_sens_sl.step = 0.1
	_sens_sl.value_changed.connect(func(val: float) -> void:
		GameState.look_sensitivity = val
		GameState.save_settings()
	)
	v.add_child(_sens_sl)

	var ql := Label.new()
	ql.text = "GRAPHICS QUALITY"
	_font(ql, "mono", 12, MUTED)
	v.add_child(ql)
	var qh := HBoxContainer.new()
	qh.add_theme_constant_override("separation", 8)
	v.add_child(qh)
	for i in range(3):
		var names := ["PERF", "BALANCED", "HIGH"]
		var qb := Button.new()
		qb.text = names[i]
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.custom_minimum_size = Vector2(0, 46)
		_font(qb, "disp", 19, WHITE)
		var idx := i
		qb.pressed.connect(func() -> void:
			GameState.quality = idx
			GameState.save_settings()
		)
		qh.add_child(qb)
		_qual_btns.append(qb)

	_fps_tog = Button.new()
	_fps_tog.custom_minimum_size = Vector2(0, 44)
	_font(_fps_tog, "mono", 13, WHITE)
	_fps_tog.pressed.connect(func() -> void:
		GameState.show_fps = not GameState.show_fps
		GameState.save_settings()
	)
	v.add_child(_fps_tog)

	var bk := _big_btn("BACK", Vector2(180, 50), true)
	bk.pressed.connect(func() -> void:
		_settings_root.visible = false
		if _caller == "menu":
			_menu_root.visible = true
		else:
			_pause_root.visible = true
	)
	v.add_child(bk)


func _build_howto() -> void:
	_howto_root = _dim()
	add_child(_howto_root)
	var card := _sheet(Vector2(620, 400))
	_howto_root.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	var t := Label.new()
	t.text = "CONTROLS & CREDITS"
	_font(t, "disp", 34, WHITE)
	v.add_child(t)
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = "• ON FOOT: Left joystick to walk/sprint (WASD+Shift), swipe right side to aim, FIRE (Left-Click), RELOAD (R), switch PISTOL/SMG/SHOTGUN (Q), JUMP (Space), CAM: 3P/1P (V).\n\n• VEHICLES: Walk near any parked or traffic vehicle and tap ENTER (E). Tap CAM for 3P chase or 1P cockpit, DRIFT (Space) for slides & tire smoke. Drive into the Auto-Repair bay to fix hull damage!\n\n• POLICE & MISSIONS: Follow the gold minimap beacon for cash rewards. Shoot or ram police to trigger 1–3 Wanted Stars!\n\n• ASSETS (CC0 / MIT): Khronos CarConcept (CC0), Mint 3D Models (CC0), Poly Haven HDRIs (CC0), AmbientCG PBR Textures (CC0), Quaternius Characters & Guns (CC0), OpenGameArt Audio (CC0), Three.js Soldier Rig."
	_font(body, "body", 14, WHITE)
	v.add_child(body)
	var ok := _big_btn("GOT IT", Vector2(180, 48), true)
	ok.pressed.connect(func() -> void:
		_howto_root.visible = false
		_menu_root.visible = true
	)
	v.add_child(ok)


func _dim() -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.visible = false
	var d := ColorRect.new()
	d.color = Color(0.02, 0.03, 0.05, 0.72)
	d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_child(d)
	return c


func _sheet(sz: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -sz.x * 0.5
	p.offset_right = sz.x * 0.5
	p.offset_top = -sz.y * 0.5
	p.offset_bottom = sz.y * 0.5
	var sb := _box(GLASS_DEEP, LINE, 6, 1)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	p.add_theme_stylebox_override("panel", sb)
	return p


func bind_foot_player(p: FootPlayer) -> void:
	p.nearby_vehicle_changed.connect(func(v: DrivableVehicle) -> void:
		if v:
			_enter_btn.text = "ENTER " + v.display_name
			_enter_btn.visible = true
		else:
			_enter_btn.visible = false
	)
	p.ammo_changed.connect(func(nm: String, cur: int, mx: int) -> void:
		_weapon_btn.text = nm
		_ammo_lbl.text = "%d / %d" % [cur, mx]
	)
	p.cam_mode_changed.connect(func(is_fp: bool) -> void:
		if _foot_cam_btn:
			_foot_cam_btn.text = "CAM: " + ("1P" if is_fp else "3P")
	)


func _sync_settings() -> void:
	_vol_sl.set_value_no_signal(GameState.master_volume)
	_sens_sl.set_value_no_signal(GameState.look_sensitivity)
	_fps_tog.text = "FPS COUNTER: " + ("ON" if GameState.show_fps else "OFF")
	_fps_lbl.visible = GameState.show_fps
	for i in range(_qual_btns.size()):
		var act := (GameState.quality == i)
		_qual_btns[i].add_theme_stylebox_override("normal", _box(CYAN if act else GLASS, WHITE if act else LINE, 4, 1))
	if _time_btn:
		var tnames: Array[String] = ["AUTO", "DAY", "SUNSET", "NIGHT"]
		_time_btn.text = "TIME: " + tnames[clampi(GameState.time_mode, 0, 3)]


func _refresh_stats() -> void:
	var driving := (GameState.active_vehicle != null)
	_foot_ctrl.visible = not driving
	_drive_ctrl.visible = driving
	_crosshair.visible = not driving
	_speed_box.visible = driving
	_cash_lbl.text = "$%d   •   CRASHES %d" % [GameState.cash, GameState.crashes]
	_hp_fill.size.x = 180.0 * clampf(GameState.player_health / 100.0, 0.0, 1.0)
	for i in range(_stars.size()):
		_stars[i].add_theme_color_override("font_color", CRIMSON if i < GameState.wanted_level else Color(1, 1, 1, 0.22))
	if driving:
		var v := GameState.active_vehicle as DrivableVehicle
		_cam_btn.text = "CAM: " + ("1P" if v.first_person else "3P")


func _on_mission_changed(title_str: String, sub_str: String, active: bool) -> void:
	if _mission_box:
		_mission_box.visible = active
		_mission_t.text = title_str
		_mission_s.text = sub_str


func _show_toast(msg: String) -> void:
	if not _toast_lbl:
		return
	_toast_token += 1
	var tok := _toast_token
	_toast_lbl.text = msg
	_toast_lbl.visible = true
	get_tree().create_timer(2.6, true).timeout.connect(func() -> void:
		if is_instance_valid(_toast_lbl) and _toast_token == tok:
			_toast_lbl.visible = false
	)


func _flash_hit() -> void:
	_hit_x.visible = true
	get_tree().create_timer(0.11, true).timeout.connect(func() -> void:
		if is_instance_valid(_hit_x):
			_hit_x.visible = false
	)


func _process(_delta: float) -> void:
	if not _hud_root.visible:
		return
	_minimap.queue_redraw()
	if _fps_lbl.visible:
		_fps_lbl.text = "%d FPS" % Engine.get_frames_per_second()
	if GameState.active_vehicle and is_instance_valid(GameState.active_vehicle):
		var v := GameState.active_vehicle as DrivableVehicle
		_speed_val.text = "%d KM/H" % int(round(v.speed_kmh))
		_veh_name.text = v.display_name
		_cam_btn.text = "CAM: " + ("1P" if v.first_person else "3P")
		_hull_fill.size.x = 138.0 * clampf(v.hull_hp / 100.0, 0.0, 1.0)
		_hull_fill.color = CYAN if v.hull_hp > 50 else CRIMSON


func _hit_any_button(pos: Vector2) -> bool:
	for c in _foot_ctrl.get_children():
		if c is Button and c.visible and c.get_global_rect().has_point(pos):
			return true
	return false


func _input(event: InputEvent) -> void:
	if not _hud_root.visible or GameState.active_vehicle != null or _pause_root.visible or _settings_root.visible or _howto_root.visible:
		return
	var p := GameState.foot_player as FootPlayer
	if not p or not p.active:
		return
	var vw := get_viewport().get_visible_rect().size.x
	if event is InputEventScreenTouch:
		if event.pressed:
			if _hit_any_button(event.position):
				return
			if event.position.x < vw * 0.42 and _joy_idx == -1:
				_joy_idx = event.index
				_joy_center = _joy_base.global_position + _joy_base.size * 0.5
				_upd_joy(event.position)
			elif event.position.x >= vw * 0.42 and _look_idx == -1:
				_look_idx = event.index
				_last_look = event.position
		else:
			if event.index == _joy_idx:
				_joy_idx = -1
				_joy_knob.position = (_joy_base.size - _joy_knob.size) * 0.5
				p.move_vec = Vector2.ZERO
			elif event.index == _look_idx:
				_look_idx = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_idx:
			_upd_joy(event.position)
		elif event.index == _look_idx:
			var d: Vector2 = event.position - _last_look
			_last_look = event.position
			p.add_look_delta(d.x, d.y)


func _upd_joy(pos: Vector2) -> void:
	var p := GameState.foot_player as FootPlayer
	if not p:
		return
	var off := pos - _joy_center
	var rad := 58.0
	if off.length() > rad:
		off = off.normalized() * rad
	_joy_knob.position = (_joy_base.size - _joy_knob.size) * 0.5 + off
	p.move_vec = off / rad
