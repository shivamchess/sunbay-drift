class_name SunbayHUD
extends CanvasLayer

signal play_pressed

const GLASS := Color(0.05, 0.068, 0.095, 0.72)
const GLASS_CARD := Color(0.035, 0.048, 0.072, 0.90)
const WHITE := Color(0.95, 0.97, 0.99, 1.0)
const MUTED := Color(0.74, 0.80, 0.87, 0.90)
const CRIMSON := Color(0.92, 0.24, 0.28, 1.0)
const CYAN := Color(0.20, 0.78, 0.96, 1.0)
const EMERALD := Color(0.18, 0.84, 0.54, 1.0)
const GOLD := Color(0.98, 0.78, 0.22, 1.0)
const BORDER := Color(1.0, 1.0, 1.0, 0.16)

var _menu_root: Control
var _hud_root: Control
var _foot_ctrl: Control
var _drive_ctrl: Control
var _metro_ctrl: Control
var _pause_root: Control
var _settings_root: Control
var _howto_root: Control

# HUD widgets
var _minimap: Control
var _speed_gauge: SpeedGauge
var _hp_fill: ColorRect
var _armor_fill: ColorRect
var _stars: Array[Label] = []
var _cash_lbl: Label
var _ammo_lbl: Label
var _weapon_btn: Button
var _enter_btn: Button
var _metro_btn: Button
var _cam_btn: Button
var _foot_cam_btn: Button
var _fps_lbl: Label
var _crosshair: Control
var _hit_x: Label

# Floating responsive touch joystick on foot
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


func _pill(bg: Color, border: Color = BORDER, radius: int = 16, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0, 0, 0, 0.24)
	sb.shadow_size = 6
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
	if f: c.add_theme_font_override("font", f)


func _place(c: Control, ax: float, ay: float, ox: float, oy: float, w: float, h: float) -> void:
	c.anchor_left = ax; c.anchor_right = ax
	c.anchor_top = ay; c.anchor_bottom = ay
	c.offset_left = ox; c.offset_top = oy
	c.offset_right = ox + w; c.offset_bottom = oy + h


func _safe_pad() -> Vector2:
	# Respect Android punch-hole / rounded screen safe areas gracefully!
	if OS.has_feature("android") or OS.has_feature("ios"):
		var sa := DisplayServer.get_display_safe_area()
		var ws := DisplayServer.window_get_size()
		if ws.x > 0 and sa.size.x > 0:
			var left := clampf(float(sa.position.x), 18.0, 52.0)
			var top := clampf(float(sa.position.y), 14.0, 34.0)
			return Vector2(left, top)
	return Vector2(22.0, 18.0)


# ================= MODERN RADIAL ARC SPEEDOMETER =================
class SpeedGauge extends Control:
	var speed_kmh: float = 0.0
	var max_kmh: float = 190.0
	var hull_pct: float = 1.0
	var gear: int = 1
	var veh_name: String = ""

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.56)
		var r := minf(size.x, size.y) * 0.44
		draw_circle(c, r + 9.0, Color(0.04, 0.055, 0.08, 0.78))
		draw_arc(c, r + 9.0, 0.0, TAU, 48, Color(1, 1, 1, 0.14), 1.5, true)
		var a0 := deg_to_rad(135.0)
		var sweep := deg_to_rad(270.0)
		draw_arc(c, r, a0, a0 + sweep, 40, Color(1, 1, 1, 0.14), 6.0, true)
		var frac := clampf(speed_kmh / maxf(max_kmh, 60.0), 0.0, 1.0)
		var col := Color(0.20, 0.78, 0.96).lerp(Color(0.95, 0.28, 0.24), smoothstep(0.68, 1.0, frac))
		if frac > 0.01:
			draw_arc(c, r, a0, a0 + sweep * frac, 40, col, 6.5, true)
		# Hull arc along bottom
		var hcol := Color(0.18, 0.84, 0.54) if hull_pct > 0.48 else Color(0.92, 0.24, 0.28)
		draw_arc(c, r - 10.0, deg_to_rad(60.0), deg_to_rad(60.0 + 60.0 * hull_pct), 20, hcol, 3.5, true)
		# Gear pip & digital speed
		var f_disp := GameState.font_display
		if f_disp:
			draw_string(f_disp, c + Vector2(-46, 6), "%d" % int(round(speed_kmh)), HORIZONTAL_ALIGNMENT_CENTER, 92, 36, Color(0.96, 0.98, 1.0))
			draw_string(f_disp, c + Vector2(-46, 22), "KM/H  •  G%d" % gear, HORIZONTAL_ALIGNMENT_CENTER, 92, 12, Color(0.70, 0.82, 0.94))
			draw_string(f_disp, c + Vector2(-50, -24), veh_name.left(14), HORIZONTAL_ALIGNMENT_CENTER, 100, 10, Color(0.20, 0.78, 0.96))


# ================= MODERN GPS MINIMAP WITH METRO LOOP & STATIONS =================
class MinimapView extends Control:
	func _draw() -> void:
		var s := size
		var c := s * 0.5
		var scale_m := 0.42
		var ppos := GameState.get_active_pos()
		var pyaw := GameState.get_active_yaw()

		draw_rect(Rect2(Vector2.ZERO, s), Color(0.08, 0.13, 0.16, 0.92))
		var bay_y := c.y + (-104.0 - ppos.z) * scale_m
		draw_rect(Rect2(0, 0, s.x, clampf(bay_y, 0.0, s.y)), Color(0.07, 0.30, 0.52, 0.95))
		var b_y2 := c.y + (-96.0 - ppos.z) * scale_m
		draw_rect(Rect2(0, clampf(bay_y, 0, s.y), s.x, maxf(0, clampf(b_y2, 0, s.y) - clampf(bay_y, 0, s.y))), Color(0.76, 0.67, 0.48, 0.85))

		for px: float in [-32.0, 32.0]:
			draw_rect(Rect2(c.x + (px - 4.0 - ppos.x) * scale_m, c.y + (-140.0 - ppos.z) * scale_m, 8.0 * scale_m, 44.0 * scale_m), Color(0.52, 0.38, 0.24))

		# Expanded 6x5 Road Grid
		var road_top := clampf(c.y + (-90.0 - ppos.z) * scale_m, 0.0, s.y)
		for rz in TrafficGraph.ROAD_ZS:
			var ry: float = c.y + (float(rz) - ppos.z) * scale_m
			if ry >= -8 and ry <= s.y + 8:
				draw_rect(Rect2(0, ry - 2.8, s.x, 5.6), Color(0.24, 0.27, 0.32))
		for rx in TrafficGraph.ROAD_XS:
			var cx: float = c.x + (float(rx) - ppos.x) * scale_m
			if cx >= -8 and cx <= s.x + 8 and road_top < s.y:
				draw_rect(Rect2(cx - 2.8, road_top, 5.6, s.y - road_top), Color(0.24, 0.27, 0.32))

		# Building Footprints
		for br: Rect2 in GameState.building_rects:
			var r := Rect2(c.x + (br.position.x - ppos.x) * scale_m, c.y + (br.position.y - ppos.z) * scale_m, br.size.x * scale_m, br.size.y * scale_m)
			if r.intersects(Rect2(Vector2.ZERO, s)):
				draw_rect(r, Color(0.32, 0.38, 0.46, 0.82))

		# Elevated Metro Loop Overlay + Live Moving Train!
		var mr := Rect2(c.x + (-96.0 - ppos.x) * scale_m, c.y + (-24.0 - ppos.z) * scale_m, 192.0 * scale_m, 120.0 * scale_m)
		draw_rect(mr, Color(0.20, 0.82, 0.98, 0.72), false, 2.2)
		for sp: Vector3 in GameState.station_positions:
			var sp2 := c + Vector2(sp.x - ppos.x, sp.z - ppos.z) * scale_m
			if Rect2(4, 4, s.x - 8, s.y - 8).has_point(sp2):
				draw_rect(Rect2(sp2 - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0.20, 0.88, 1.0))
		if GameState.metro_system and GameState.metro_system.has_method("get_train_pos"):
			var tp3: Vector3 = GameState.metro_system.get_train_pos()
			var tp2 := c + Vector2(tp3.x - ppos.x, tp3.z - ppos.z) * scale_m
			if Rect2(4, 4, s.x - 8, s.y - 8).has_point(tp2):
				draw_circle(tp2, 4.6, Color(1.0, 0.95, 0.40))

		# Repair Bay
		var rp := c + Vector2(GameState.repair_pos.x - ppos.x, GameState.repair_pos.z - ppos.z) * scale_m
		if Rect2(4, 4, s.x - 8, s.y - 8).has_point(rp):
			draw_circle(rp, 4.0, Color(0.18, 0.88, 0.56))

		# Mission Checkpoint Beacon
		if GameState.mission_active:
			var mp := c + Vector2(GameState.mission_pos.x - ppos.x, GameState.mission_pos.z - ppos.z) * scale_m
			mp.x = clampf(mp.x, 8.0, s.x - 8.0)
			mp.y = clampf(mp.y, 8.0, s.y - 8.0)
			draw_circle(mp, 5.2, Color(0.98, 0.80, 0.22, 0.96))

		# Vehicles & flashing police blips
		for v in GameState.vehicles:
			if not is_instance_valid(v) or v == GameState.active_vehicle: continue
			var vp := c + Vector2(v.global_position.x - ppos.x, v.global_position.z - ppos.z) * scale_m
			if Rect2(4, 4, s.x - 8, s.y - 8).has_point(vp):
				var dv := v as DrivableVehicle
				var col := Color(0.24, 0.78, 0.96)
				if dv and dv.is_police:
					col = Color(0.95, 0.22, 0.24) if (GameState.wanted_level > 0 and fmod(Time.get_ticks_msec() * 0.006, 1.0) > 0.5) else Color(0.22, 0.54, 1.0)
				elif dv and dv.is_traffic:
					col = Color(0.76, 0.80, 0.84)
				draw_circle(vp, 3.8 if (dv and dv.is_police) else 2.6, col)

		var fwd := Vector2(-sin(pyaw), -cos(pyaw)) if (GameState.active_vehicle == null and GameState.active_metro_train == null) else Vector2(sin(pyaw), cos(pyaw))
		var perp := Vector2(-fwd.y, fwd.x)
		draw_colored_polygon(PackedVector2Array([c, c + (fwd * 18.0 + perp * 11.0), c + (fwd * 18.0 - perp * 11.0)]), Color(1, 1, 1, 0.14))
		draw_colored_polygon(PackedVector2Array([c + fwd * 7.5, c - fwd * 4.5 + perp * 4.5, c - fwd * 4.5 - perp * 4.5]), WHITE)
		draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, 0.24), false, 2.0)


func _build_menu() -> void:
	_menu_root = Control.new()
	_menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_menu_root)

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.36, 0.74, 1.0])
	grad.colors = PackedColorArray([
		Color(0.02, 0.032, 0.06, 0.84),
		Color(0.02, 0.032, 0.06, 0.44),
		Color(0.02, 0.032, 0.06, 0.10),
		Color(0.02, 0.032, 0.06, 0.0),
	])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad; gtex.fill = GradientTexture2D.FILL_LINEAR
	gtex.fill_from = Vector2(0, 0.5); gtex.fill_to = Vector2(1, 0.5)
	var scrim := TextureRect.new()
	scrim.texture = gtex; scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(scrim)

	var pad := _safe_pad()
	var v := VBoxContainer.new()
	_place(v, 0.0, 0.5, pad.x + 34.0, -210, 480, 420)
	v.add_theme_constant_override("separation", 12)
	_menu_root.add_child(v)

	var tag := Label.new()
	tag.text = "COASTAL OPEN WORLD  •  V3.0 ULTRA"
	_font(tag, "mono", 12, CYAN)
	v.add_child(tag)

	var title := Label.new()
	title.text = "SUNBAY\nDRIFT"
	_font(title, "disp", 86, WHITE)
	title.add_theme_constant_override("line_spacing", -14)
	v.add_child(title)

	var sub := Label.new()
	sub.text = "Elevated Metro • Crush Physics • Hinged Doors • 3D Grass\nRagdolls • Ballistics • Smart Traffic & Police Dispatch"
	_font(sub, "body", 15, MUTED)
	v.add_child(sub)

	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 12); v.add_child(sp)

	var play_btn := _big_btn("PLAY CITY", Vector2(248, 58), true)
	play_btn.pressed.connect(func() -> void:
		_menu_root.visible = false
		_hud_root.visible = true
		GameState.game_started = true
		GameState.set_paused(false)
		play_pressed.emit()
	)
	v.add_child(play_btn)

	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10); v.add_child(row)
	var how_btn := _big_btn("CONTROLS", Vector2(148, 46), false)
	how_btn.pressed.connect(func() -> void: _caller = "menu"; _menu_root.visible = false; _howto_root.visible = true)
	row.add_child(how_btn)
	var set_btn := _big_btn("SETTINGS", Vector2(148, 46), false)
	set_btn.pressed.connect(func() -> void: _caller = "menu"; _menu_root.visible = false; _settings_root.visible = true)
	row.add_child(set_btn)


func _big_btn(txt: String, min_sz: Vector2, primary: bool) -> Button:
	var b := Button.new()
	b.text = txt; b.custom_minimum_size = min_sz
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; b.focus_mode = Control.FOCUS_NONE
	_font(b, "disp", 22 if primary else 17, WHITE)
	var rad := 28 if primary else 22
	b.add_theme_stylebox_override("normal", _pill(CRIMSON if primary else GLASS, BORDER, rad, 0 if primary else 1))
	b.add_theme_stylebox_override("hover", _pill(Color(0.96, 0.34, 0.36) if primary else Color(0.14, 0.20, 0.28, 0.88), WHITE, rad, 1))
	b.add_theme_stylebox_override("pressed", _pill(Color(0.74, 0.16, 0.20) if primary else Color(0.08, 0.12, 0.18, 0.96), CYAN, rad, 1))
	return b


func _pill_btn(txt: String, sz: Vector2, accent := Color(0, 0, 0, 0), radius: int = 24, fsize: int = 16) -> Button:
	var b := Button.new()
	b.text = txt; b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE; b.mouse_filter = Control.MOUSE_FILTER_STOP
	_font(b, "disp", fsize, WHITE)
	var bg := Color(accent.r, accent.g, accent.b, 0.78) if accent.a > 0.0 else GLASS
	b.add_theme_stylebox_override("normal", _pill(bg, Color(1, 1, 1, 0.24), radius, 1))
	b.add_theme_stylebox_override("hover", _pill(bg.lightened(0.14), WHITE, radius, 1))
	b.add_theme_stylebox_override("pressed", _pill(CYAN if accent.a == 0.0 else bg.darkened(0.20), WHITE, radius, 2))
	return b


func _build_hud() -> void:
	var pad := _safe_pad()
	_hud_root = Control.new()
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.visible = false
	add_child(_hud_root)

	# TOP-LEFT: Rounded Minimap + Cash/Mission pills
	var map_wrap := Panel.new()
	_place(map_wrap, 0.0, 0.0, pad.x, pad.y, 134, 134)
	map_wrap.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	map_wrap.add_theme_stylebox_override("panel", _pill(Color(0, 0, 0, 1), Color(1, 1, 1, 0.28), 16, 0))
	map_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(map_wrap)
	_minimap = MinimapView.new()
	_minimap.size = Vector2(134, 134)
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_wrap.add_child(_minimap)

	var cash_box := PanelContainer.new()
	_place(cash_box, 0.0, 0.0, pad.x, pad.y + 140, 168, 28)
	var csb := _pill(GLASS, BORDER, 14, 1)
	csb.content_margin_left = 10; csb.content_margin_right = 10; csb.content_margin_top = 4; csb.content_margin_bottom = 4
	cash_box.add_theme_stylebox_override("panel", csb)
	_hud_root.add_child(cash_box)
	_cash_lbl = Label.new(); _font(_cash_lbl, "mono", 11, WHITE); cash_box.add_child(_cash_lbl)

	_mission_box = PanelContainer.new()
	_place(_mission_box, 0.0, 0.0, pad.x, pad.y + 174, 198, 44)
	var msb := _pill(GLASS, Color(0.98, 0.78, 0.22, 0.55), 10, 1)
	msb.border_width_left = 3; msb.content_margin_left = 10; msb.content_margin_right = 10; msb.content_margin_top = 4; msb.content_margin_bottom = 4
	_mission_box.add_theme_stylebox_override("panel", msb)
	_hud_root.add_child(_mission_box)
	var mv := VBoxContainer.new(); mv.add_theme_constant_override("separation", 1); _mission_box.add_child(mv)
	_mission_t = Label.new(); _font(_mission_t, "disp", 15, GOLD); mv.add_child(_mission_t)
	_mission_s = Label.new(); _font(_mission_s, "mono", 10, WHITE); mv.add_child(_mission_s)

	_toast_lbl = Label.new()
	_place(_toast_lbl, 0.5, 0.0, -250, pad.y + 4, 500, 34)
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_font(_toast_lbl, "disp", 22, GOLD)
	_toast_lbl.visible = false
	_hud_root.add_child(_toast_lbl)

	_fps_lbl = Label.new()
	_place(_fps_lbl, 0.0, 0.0, pad.x + 144, pad.y + 4, 90, 22)
	_font(_fps_lbl, "mono", 12, EMERALD)
	_fps_lbl.visible = GameState.show_fps
	_hud_root.add_child(_fps_lbl)

	# TOP-RIGHT: Wanted Stars, Pause Icon Pill, Health + Armor bars
	var tr := VBoxContainer.new()
	_place(tr, 1.0, 0.0, -pad.x - 216, pad.y, 216, 120)
	tr.add_theme_constant_override("separation", 6)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(tr)

	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_END
	top_row.add_theme_constant_override("separation", 6)
	tr.add_child(top_row)
	for _i in range(3):
		var st := Label.new(); st.text = "★"
		_font(st, "disp", 28, Color(1, 1, 1, 0.20))
		top_row.add_child(st); _stars.append(st)

	var pbtn := _pill_btn("⏸", Vector2(46, 46), Color(0, 0, 0, 0), 23, 18)
	pbtn.pressed.connect(func() -> void: _pause_root.visible = true; GameState.set_paused(true))
	top_row.add_child(pbtn)

	var hp_bg := ColorRect.new(); hp_bg.color = Color(0, 0, 0, 0.48); hp_bg.custom_minimum_size = Vector2(168, 7)
	hp_bg.size_flags_horizontal = Control.SIZE_SHRINK_END; tr.add_child(hp_bg)
	_hp_fill = ColorRect.new(); _hp_fill.color = EMERALD; _hp_fill.size = Vector2(168, 7); hp_bg.add_child(_hp_fill)

	var ar_bg := ColorRect.new(); ar_bg.color = Color(0, 0, 0, 0.48); ar_bg.custom_minimum_size = Vector2(168, 5)
	ar_bg.size_flags_horizontal = Control.SIZE_SHRINK_END; tr.add_child(ar_bg)
	_armor_fill = ColorRect.new(); _armor_fill.color = CYAN; _armor_fill.size = Vector2(84, 5); ar_bg.add_child(_armor_fill)

	# Modern Radial Arc Speedometer (driving only)
	_speed_gauge = SpeedGauge.new()
	_place(_speed_gauge, 1.0, 0.0, -pad.x - 134, pad.y + 84, 134, 126)
	_speed_gauge.visible = false
	_speed_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_speed_gauge)

	# Crosshair
	_crosshair = Control.new()
	_place(_crosshair, 0.5, 0.5, 0, 0, 0, 0)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_crosshair)
	for r in [Rect2(-9, -1, 5, 2), Rect2(4, -1, 5, 2), Rect2(-1, -9, 2, 5), Rect2(-1, 4, 2, 5)]:
		var bar := ColorRect.new(); bar.color = Color(1, 1, 1, 0.88); bar.position = r.position; bar.size = r.size
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; _crosshair.add_child(bar)
	_hit_x = Label.new(); _hit_x.text = "×"; _hit_x.position = Vector2(-11, -21)
	_font(_hit_x, "disp", 32, CRIMSON); _hit_x.visible = false; _crosshair.add_child(_hit_x)

	# ================= ON-FOOT TOUCH ERGONOMICS =================
	_foot_ctrl = Control.new()
	_foot_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_foot_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_foot_ctrl)

	_joy_base = Panel.new()
	_place(_joy_base, 0.0, 1.0, pad.x + 12, -166, 132, 132)
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.add_theme_stylebox_override("panel", _pill(Color(0.05, 0.08, 0.12, 0.34), Color(1, 1, 1, 0.28), 66, 1))
	_foot_ctrl.add_child(_joy_base)
	_joy_knob = Panel.new()
	_joy_knob.size = Vector2(50, 50); _joy_knob.position = Vector2(41, 41)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_knob.add_theme_stylebox_override("panel", _pill(Color(0.96, 0.98, 1.0, 0.78), CYAN, 25, 2))
	_joy_base.add_child(_joy_knob)

	var fire_btn := _pill_btn("FIRE", Vector2(92, 92), CRIMSON, 46, 19)
	_place(fire_btn, 1.0, 1.0, -pad.x - 102, -118, 92, 92)
	fire_btn.button_down.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.firing_held = true; GameState.foot_player.fire_once()
	)
	fire_btn.button_up.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.firing_held = false
	)
	_foot_ctrl.add_child(fire_btn)

	var jump_btn := _pill_btn("JUMP", Vector2(62, 62), Color(0, 0, 0, 0), 31, 13)
	_place(jump_btn, 1.0, 1.0, -pad.x - 178, -86, 62, 62)
	jump_btn.pressed.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.jump()
	)
	_foot_ctrl.add_child(jump_btn)

	var rel_btn := _pill_btn("R", Vector2(52, 52), Color(0, 0, 0, 0), 26, 18)
	_place(rel_btn, 1.0, 1.0, -pad.x - 172, -148, 52, 52)
	rel_btn.pressed.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.reload_weapon()
	)
	_foot_ctrl.add_child(rel_btn)

	_foot_cam_btn = _pill_btn("3P", Vector2(52, 52), Color(0, 0, 0, 0), 26, 16)
	_place(_foot_cam_btn, 1.0, 1.0, -pad.x - 184, -206, 52, 52)
	_foot_cam_btn.pressed.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.toggle_camera()
	)
	_foot_ctrl.add_child(_foot_cam_btn)

	_weapon_btn = _pill_btn("PISTOL", Vector2(114, 42), Color(0, 0, 0, 0), 21, 15)
	_place(_weapon_btn, 1.0, 1.0, -pad.x - 122, -168, 114, 42)
	_weapon_btn.pressed.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.cycle_weapon()
	)
	_foot_ctrl.add_child(_weapon_btn)

	var ammo_box := PanelContainer.new()
	_place(ammo_box, 1.0, 1.0, -pad.x - 122, -200, 114, 24)
	var asb := _pill(GLASS, BORDER, 12, 1)
	asb.content_margin_left = 8; asb.content_margin_right = 8; asb.content_margin_top = 2; asb.content_margin_bottom = 2
	ammo_box.add_theme_stylebox_override("panel", asb)
	_foot_ctrl.add_child(ammo_box)
	_ammo_lbl = Label.new(); _ammo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_font(_ammo_lbl, "mono", 11, WHITE); ammo_box.add_child(_ammo_lbl)

	_enter_btn = _pill_btn("ENTER", Vector2(216, 52), Color(0.12, 0.56, 0.80), 26, 17)
	_place(_enter_btn, 0.5, 1.0, -108, -86, 216, 52)
	_enter_btn.visible = false
	_enter_btn.pressed.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.try_enter_vehicle()
	)
	_foot_ctrl.add_child(_enter_btn)

	_metro_btn = _pill_btn("BOARD METRO", Vector2(226, 52), Color(0.12, 0.68, 0.72), 26, 17)
	_place(_metro_btn, 0.5, 1.0, -113, -146, 226, 52)
	_metro_btn.visible = false
	_metro_btn.pressed.connect(func() -> void:
		if GameState.metro_system: GameState.metro_system.board_player()
	)
	_foot_ctrl.add_child(_metro_btn)

	# ================= DRIVING TOUCH ERGONOMICS =================
	_drive_ctrl = Control.new()
	_drive_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drive_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_ctrl.visible = false
	_hud_root.add_child(_drive_ctrl)

	var left_btn := _pill_btn("◀", Vector2(86, 82), Color(0, 0, 0, 0), 41, 28)
	_place(left_btn, 0.0, 1.0, pad.x + 10, -108, 86, 82)
	left_btn.button_down.connect(func() -> void: _set_drive("steer", 1.0))
	left_btn.button_up.connect(func() -> void: _set_drive("steer", 0.0))
	_drive_ctrl.add_child(left_btn)

	var right_btn := _pill_btn("▶", Vector2(86, 82), Color(0, 0, 0, 0), 41, 28)
	_place(right_btn, 0.0, 1.0, pad.x + 108, -108, 86, 82)
	right_btn.button_down.connect(func() -> void: _set_drive("steer", -1.0))
	right_btn.button_up.connect(func() -> void: _set_drive("steer", 0.0))
	_drive_ctrl.add_child(right_btn)

	var exit_btn := _pill_btn("EXIT", Vector2(86, 44), Color(0.20, 0.24, 0.30), 22, 15)
	_place(exit_btn, 0.0, 1.0, pad.x + 10, -162, 86, 44)
	exit_btn.pressed.connect(func() -> void:
		var v := GameState.active_vehicle as DrivableVehicle
		if v: v.exit_vehicle()
	)
	_drive_ctrl.add_child(exit_btn)

	var gas_btn := _pill_btn("GAS", Vector2(88, 114), EMERALD, 26, 19)
	_place(gas_btn, 1.0, 1.0, -pad.x - 98, -138, 88, 114)
	gas_btn.button_down.connect(func() -> void: _set_drive("gas", 1.0))
	gas_btn.button_up.connect(func() -> void: _set_drive("gas", 0.0))
	_drive_ctrl.add_child(gas_btn)

	var brk_btn := _pill_btn("BRK", Vector2(78, 76), CRIMSON, 24, 17)
	_place(brk_btn, 1.0, 1.0, -pad.x - 188, -100, 78, 76)
	brk_btn.button_down.connect(func() -> void: _set_drive("brake", 1.0))
	brk_btn.button_up.connect(func() -> void: _set_drive("brake", 0.0))
	_drive_ctrl.add_child(brk_btn)

	var drift_btn := _pill_btn("DRIFT", Vector2(78, 46), Color(0, 0, 0, 0), 23, 14)
	_place(drift_btn, 1.0, 1.0, -pad.x - 188, -156, 78, 46)
	drift_btn.button_down.connect(func() -> void: _set_drive("drift", 1.0))
	drift_btn.button_up.connect(func() -> void: _set_drive("drift", 0.0))
	_drive_ctrl.add_child(drift_btn)

	_cam_btn = _pill_btn("3P", Vector2(62, 44), Color(0, 0, 0, 0), 22, 15)
	_place(_cam_btn, 1.0, 1.0, -pad.x - 78, -190, 62, 44)
	_cam_btn.pressed.connect(func() -> void:
		var v := GameState.active_vehicle as DrivableVehicle
		if v: v.toggle_camera(); _cam_btn.text = "1P" if v.first_person else "3P"
	)
	_drive_ctrl.add_child(_cam_btn)

	# ================= METRO RIDE OVERLAY =================
	_metro_ctrl = Control.new()
	_metro_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_metro_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_metro_ctrl.visible = false
	_hud_root.add_child(_metro_ctrl)
	var m_exit := _pill_btn("EXIT TRAIN", Vector2(204, 52), CRIMSON, 26, 17)
	_place(m_exit, 0.5, 1.0, -102, -88, 204, 52)
	m_exit.pressed.connect(func() -> void:
		if GameState.metro_system: GameState.metro_system.disembark_player()
	)
	_metro_ctrl.add_child(m_exit)


func _set_drive(kind: String, val: float) -> void:
	var v := GameState.active_vehicle as DrivableVehicle
	if not v: return
	match kind:
		"steer": v.touch_steer = val
		"gas": v.touch_gas = val
		"brake": v.touch_brake = val
		"drift": v.touch_drift = (val > 0.5)


func set_metro_prompt(near: bool, st_name: String) -> void:
	if _metro_btn:
		_metro_btn.visible = near and GameState.active_vehicle == null and GameState.active_metro_train == null
		if near: _metro_btn.text = "BOARD METRO  •  " + st_name.left(10)


func _build_pause() -> void:
	_pause_root = _dim(); add_child(_pause_root)
	var card := _sheet(Vector2(360, 440)); _pause_root.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 10); card.add_child(v)
	var t := Label.new(); t.text = "PAUSED"; _font(t, "disp", 34, WHITE); v.add_child(t)
	var r := _big_btn("RESUME", Vector2(300, 50), true)
	r.pressed.connect(func() -> void: _pause_root.visible = false; GameState.set_paused(false))
	v.add_child(r)
	var st := _big_btn("SETTINGS", Vector2(300, 46), false)
	st.pressed.connect(func() -> void: _caller = "pause"; _pause_root.visible = false; _settings_root.visible = true)
	v.add_child(st)
	var cl := _big_btn("CLEAR WANTED", Vector2(300, 46), false)
	cl.pressed.connect(func() -> void: GameState.clear_wanted(); _pause_root.visible = false; GameState.set_paused(false))
	v.add_child(cl)
	_time_btn = _big_btn("TIME: AUTO", Vector2(300, 44), false)
	_time_btn.pressed.connect(func() -> void:
		GameState.time_mode = (GameState.time_mode + 1) % 4
		GameState.save_settings()
		_time_btn.text = "TIME: " + ["AUTO", "DAY", "SUNSET", "NIGHT"][GameState.time_mode]
	)
	v.add_child(_time_btn)
	var sv := _big_btn("SAVE GAME", Vector2(300, 44), false)
	sv.pressed.connect(func() -> void: GameState.save_game(); _pause_root.visible = false; GameState.set_paused(false); _show_toast("PROGRESS SAVED"))
	v.add_child(sv)
	var rs := _big_btn("RESTART CITY", Vector2(300, 44), false)
	rs.pressed.connect(func() -> void: _pause_root.visible = false; GameState.reset_refs(); get_tree().reload_current_scene())
	v.add_child(rs)


func _build_settings() -> void:
	_settings_root = _dim(); add_child(_settings_root)
	var card := _sheet(Vector2(470, 410)); _settings_root.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 10); card.add_child(v)
	var t := Label.new(); t.text = "SETTINGS"; _font(t, "disp", 34, WHITE); v.add_child(t)
	var vl := Label.new(); vl.text = "MASTER VOLUME"; _font(vl, "mono", 11, MUTED); v.add_child(vl)
	_vol_sl = HSlider.new(); _vol_sl.min_value = 0.0; _vol_sl.max_value = 1.0; _vol_sl.step = 0.05
	_vol_sl.value_changed.connect(func(val: float) -> void: GameState.master_volume = val; GameState.muted = val <= 0.01; GameState.save_settings())
	v.add_child(_vol_sl)
	var sl := Label.new(); sl.text = "LOOK SENSITIVITY"; _font(sl, "mono", 11, MUTED); v.add_child(sl)
	_sens_sl = HSlider.new(); _sens_sl.min_value = 0.5; _sens_sl.max_value = 2.0; _sens_sl.step = 0.1
	_sens_sl.value_changed.connect(func(val: float) -> void: GameState.look_sensitivity = val; GameState.save_settings())
	v.add_child(_sens_sl)
	var ql := Label.new(); ql.text = "GRAPHICS QUALITY"; _font(ql, "mono", 11, MUTED); v.add_child(ql)
	var qh := HBoxContainer.new(); qh.add_theme_constant_override("separation", 8); v.add_child(qh)
	for i in range(3):
		var qb := Button.new(); qb.text = ["PERF", "BALANCED", "HIGH"][i]
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; qb.custom_minimum_size = Vector2(0, 42)
		_font(qb, "disp", 17, WHITE)
		var idx := i
		qb.pressed.connect(func() -> void: GameState.quality = idx; GameState.save_settings())
		qh.add_child(qb); _qual_btns.append(qb)
	_fps_tog = Button.new(); _fps_tog.custom_minimum_size = Vector2(0, 40)
	_font(_fps_tog, "mono", 12, WHITE)
	_fps_tog.pressed.connect(func() -> void: GameState.show_fps = not GameState.show_fps; GameState.save_settings())
	v.add_child(_fps_tog)
	var bk := _big_btn("BACK", Vector2(168, 46), true)
	bk.pressed.connect(func() -> void:
		_settings_root.visible = false
		if _caller == "menu": _menu_root.visible = true
		else: _pause_root.visible = true
	)
	v.add_child(bk)


func _build_howto() -> void:
	_howto_root = _dim(); add_child(_howto_root)
	var card := _sheet(Vector2(600, 390)); _howto_root.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 10); card.add_child(v)
	var t := Label.new(); t.text = "CONTROLS & CREDITS"; _font(t, "disp", 32, WHITE); v.add_child(t)
	var body := Label.new(); body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = "• ON FOOT: Left stick to move/sprint (WASD+Shift), swipe right to aim, FIRE (LMB), R reload, Q weapon, Space jump, V 3P/1P.\n• VEHICLES & DOORS: Tap ENTER (E) to walk to the door, swing it open, and drive! Hard crashes dent chassis & pop hoods. DRIFT (Space) leaves tire skid marks.\n• METRO & POLICE: Walk to any elevated Metro station to board the animated train loop. Wanted stars dispatch real police cruisers that brake, open doors & deploy officers.\n• ASSETS (CC0/MIT): Khronos CarConcept, Mint 3D Realistic Catalog (71 GLBs), Poly Haven HDRIs, AmbientCG PBR Textures, OpenGameArt CC0 Audio, Three.js Soldier Rig."
	_font(body, "body", 13, WHITE); v.add_child(body)
	var ok := _big_btn("GOT IT", Vector2(168, 44), true)
	ok.pressed.connect(func() -> void: _howto_root.visible = false; _menu_root.visible = true)
	v.add_child(ok)


func _dim() -> Control:
	var c := Control.new(); c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); c.visible = false
	var d := ColorRect.new(); d.color = Color(0.02, 0.03, 0.05, 0.72); d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); c.add_child(d)
	return c


func _sheet(sz: Vector2) -> PanelContainer:
	var p := PanelContainer.new(); p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -sz.x * 0.5; p.offset_right = sz.x * 0.5; p.offset_top = -sz.y * 0.5; p.offset_bottom = sz.y * 0.5
	var sb := _pill(GLASS_CARD, BORDER, 16, 1)
	sb.content_margin_left = 26; sb.content_margin_right = 26; sb.content_margin_top = 20; sb.content_margin_bottom = 20
	p.add_theme_stylebox_override("panel", sb)
	return p


func bind_foot_player(p: FootPlayer) -> void:
	p.nearby_vehicle_changed.connect(func(v: DrivableVehicle) -> void:
		if v: _enter_btn.text = "ENTER " + v.display_name; _enter_btn.visible = true
		else: _enter_btn.visible = false
	)
	p.ammo_changed.connect(func(nm: String, cur: int, mx: int) -> void:
		_weapon_btn.text = nm; _ammo_lbl.text = "%d / %d" % [cur, mx]
	)
	p.cam_mode_changed.connect(func(is_fp: bool) -> void:
		if _foot_cam_btn: _foot_cam_btn.text = "1P" if is_fp else "3P"
	)


func _sync_settings() -> void:
	_vol_sl.set_value_no_signal(GameState.master_volume)
	_sens_sl.set_value_no_signal(GameState.look_sensitivity)
	_fps_tog.text = "FPS COUNTER: " + ("ON" if GameState.show_fps else "OFF")
	_fps_lbl.visible = GameState.show_fps
	for i in range(_qual_btns.size()):
		var act := (GameState.quality == i)
		_qual_btns[i].add_theme_stylebox_override("normal", _pill(CYAN if act else GLASS, WHITE if act else BORDER, 18, 1))
	if _time_btn:
		_time_btn.text = "TIME: " + ["AUTO", "DAY", "SUNSET", "NIGHT"][clampi(GameState.time_mode, 0, 3)]


func _refresh_stats() -> void:
	var driving := (GameState.active_vehicle != null)
	var riding := (GameState.active_metro_train != null)
	_foot_ctrl.visible = (not driving and not riding)
	_drive_ctrl.visible = driving
	_metro_ctrl.visible = riding
	_crosshair.visible = (not driving and not riding)
	_speed_gauge.visible = driving
	_cash_lbl.text = "$%d  •  KO %d  •  CR %d" % [GameState.cash, GameState.knockdowns, GameState.crashes]
	_hp_fill.size.x = 168.0 * clampf(GameState.player_health / 100.0, 0.0, 1.0)
	_armor_fill.size.x = 168.0 * clampf(GameState.player_armor / 100.0, 0.0, 1.0)
	for i in range(_stars.size()):
		_stars[i].add_theme_color_override("font_color", CRIMSON if i < GameState.wanted_level else Color(1, 1, 1, 0.20))
	if driving:
		var v := GameState.active_vehicle as DrivableVehicle
		_cam_btn.text = "1P" if v.first_person else "3P"


func _on_mission_changed(title_str: String, sub_str: String, active: bool) -> void:
	if _mission_box:
		_mission_box.visible = active
		_mission_t.text = title_str
		_mission_s.text = sub_str


func _show_toast(msg: String) -> void:
	if not _toast_lbl: return
	_toast_token += 1
	var tok := _toast_token
	_toast_lbl.text = msg; _toast_lbl.visible = true
	get_tree().create_timer(2.6, true).timeout.connect(func() -> void:
		if is_instance_valid(_toast_lbl) and _toast_token == tok: _toast_lbl.visible = false
	)


func _flash_hit() -> void:
	_hit_x.visible = true
	get_tree().create_timer(0.11, true).timeout.connect(func() -> void:
		if is_instance_valid(_hit_x): _hit_x.visible = false
	)


func _process(_delta: float) -> void:
	if not _hud_root.visible: return
	_minimap.queue_redraw()
	if _fps_lbl.visible:
		_fps_lbl.text = "%d FPS" % Engine.get_frames_per_second()
	if GameState.active_vehicle and is_instance_valid(GameState.active_vehicle):
		var v := GameState.active_vehicle as DrivableVehicle
		_speed_gauge.speed_kmh = v.speed_kmh
		_speed_gauge.max_kmh = v.max_speed_kmh
		_speed_gauge.hull_pct = clampf(v.hull_hp / 100.0, 0.0, 1.0)
		_speed_gauge.gear = v.current_gear
		_speed_gauge.veh_name = v.display_name
		_speed_gauge.queue_redraw()
		_cam_btn.text = "1P" if v.first_person else "3P"


func _hit_any_button(pos: Vector2) -> bool:
	for c in _foot_ctrl.get_children():
		if c is Button and c.visible and c.get_global_rect().has_point(pos):
			return true
	return false


func _input(event: InputEvent) -> void:
	if not _hud_root.visible or GameState.active_vehicle != null or GameState.active_metro_train != null or _pause_root.visible or _settings_root.visible or _howto_root.visible:
		return
	var p := GameState.foot_player as FootPlayer
	if not p or not p.active: return
	var vw := get_viewport().get_visible_rect().size.x
	if event is InputEventScreenTouch:
		if event.pressed:
			if _hit_any_button(event.position): return
			if event.position.x < vw * 0.42 and _joy_idx == -1:
				_joy_idx = event.index
				_joy_center = event.position
				_joy_base.position = event.position - _joy_base.size * 0.5
				_upd_joy(event.position)
			elif event.position.x >= vw * 0.42 and _look_idx == -1:
				_look_idx = event.index; _last_look = event.position
		else:
			if event.index == _joy_idx:
				_joy_idx = -1; _joy_knob.position = (_joy_base.size - _joy_knob.size) * 0.5; p.move_vec = Vector2.ZERO
			elif event.index == _look_idx:
				_look_idx = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_idx: _upd_joy(event.position)
		elif event.index == _look_idx:
			var d: Vector2 = event.position - _last_look; _last_look = event.position
			p.add_look_delta(d.x, d.y)


func _upd_joy(pos: Vector2) -> void:
	var p := GameState.foot_player as FootPlayer
	if not p: return
	var off := pos - _joy_center
	var rad := 52.0
	if off.length() > rad: off = off.normalized() * rad
	_joy_knob.position = (_joy_base.size - _joy_knob.size) * 0.5 + off
	p.move_vec = off / rad
