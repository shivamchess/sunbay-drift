class_name SunbayHUD
extends CanvasLayer

signal play_pressed

const GLASS := Color(0.05, 0.072, 0.105, 0.66)
const GLASS_CARD := Color(0.032, 0.048, 0.074, 0.90)
const WHITE := Color(0.96, 0.98, 1.0, 1.0)
const MUTED := Color(0.74, 0.81, 0.88, 0.90)
const CRIMSON := Color(0.94, 0.24, 0.30, 1.0)
const CYAN := Color(0.18, 0.82, 0.98, 1.0)
const EMERALD := Color(0.16, 0.86, 0.54, 1.0)
const GOLD := Color(0.99, 0.78, 0.22, 1.0)
const BORDER := Color(1.0, 1.0, 1.0, 0.22)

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
var _weapon_btn: IconButton
var _enter_btn: Button
var _metro_btn: Button
var _cam_btn: IconButton
var _foot_cam_btn: IconButton
var _fps_lbl: Label
var _crosshair: Control
var _hit_x: Label

# Floating responsive touch joystick
var _joy_base: JoyRing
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
var _blur_layer: CanvasLayer
var _blur_mat: ShaderMaterial


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_blur_layer = CanvasLayer.new()
	_blur_layer.layer = 5
	_blur_layer.visible = false
	_blur_mat = ShaderMaterial.new()
	_blur_mat.shader = load("res://assets/shaders/motion_blur.gdshader")
	var blur_rect := ColorRect.new()
	blur_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blur_rect.material = _blur_mat
	_blur_layer.add_child(blur_rect)
	add_child(_blur_layer)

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


# ================= CUSTOM VECTOR-ICON MOBILE TOUCH BUTTON =================
class IconButton extends Button:
	var icon_kind: String = "circle"
	var accent_col: Color = Color(0.18, 0.82, 0.98, 1.0)
	var is_filled: bool = false
	var sub_label: String = ""
	var _held: bool = false

	func _ready() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_STOP
		text = ""
		button_down.connect(func() -> void:
			_held = true
			pivot_offset = size * 0.5
			var tw := create_tween()
			tw.tween_property(self, "scale", Vector2(0.91, 0.91), 0.06)
			queue_redraw()
		)
		button_up.connect(func() -> void:
			_held = false
			pivot_offset = size * 0.5
			var tw := create_tween()
			tw.tween_property(self, "scale", Vector2.ONE, 0.11).set_trans(Tween.TRANS_BACK)
			queue_redraw()
		)

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 2.0
		var fill_a := 0.82 if (is_filled and _held) else (0.58 if is_filled else (0.72 if _held else 0.52))
		var bg := Color(accent_col.r, accent_col.g, accent_col.b, fill_a) if is_filled else Color(0.04, 0.06, 0.095, fill_a)
		var rim := accent_col if _held else (Color(1, 1, 1, 0.36) if not is_filled else Color(1, 1, 1, 0.45))

		if icon_kind in ["gas", "brake"]:
			var rr := Rect2(Vector2(2, 2), size - Vector2(4, 4))
			draw_rect(rr, bg, true)
			draw_rect(rr, rim, false, 2.5, true)
			# Textured automotive pedal grip grooves!
			var rows := 5 if icon_kind == "gas" else 3
			for i in range(rows):
				var y := lerpf(size.y * 0.22, size.y * 0.72, float(i) / maxf(1.0, rows - 1))
				draw_line(Vector2(size.x * 0.22, y), Vector2(size.x * 0.78, y), Color(1, 1, 1, 0.36), 4.0, true)
			var f := GameState.font_display
			if f:
				draw_string(f, Vector2(0, size.y - 12), "GAS" if icon_kind == "gas" else "BRAKE", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Color(1, 1, 1, 0.94))
			return

		if icon_kind in ["drift", "weapon"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = bg; sb.border_color = rim; sb.set_border_width_all(2); sb.set_corner_radius_all(int(r))
			draw_style_box(sb, Rect2(Vector2(1, 1), size - Vector2(2, 2)))
			var f := GameState.font_display
			if icon_kind == "drift":
				# Brake caliper (!) icon
				var ic := Vector2(28, c.y)
				draw_arc(ic, 12.0, 0.0, TAU, 24, Color(1, 1, 1, 0.92), 2.0, true)
				draw_line(ic + Vector2(0, -6), ic + Vector2(0, 2), accent_col, 2.8, true)
				draw_circle(ic + Vector2(0, 6), 1.8, accent_col)
				if f: draw_string(f, Vector2(40, c.y + 6), "DRIFT", HORIZONTAL_ALIGNMENT_CENTER, size.x - 46, 17, WHITE)
			else:
				# Crisp pistol silhouette icon + label
				var gx := 22.0
				draw_line(Vector2(gx, c.y - 4), Vector2(gx + 22, c.y - 4), WHITE, 4.5, true)
				draw_line(Vector2(gx + 2, c.y - 2), Vector2(gx - 2, c.y + 10), WHITE, 4.0, true)
				if f: draw_string(f, Vector2(48, c.y + 6), sub_label, HORIZONTAL_ALIGNMENT_CENTER, size.x - 54, 17, WHITE)
			return

		# Circular frosted glass pad with subtle outer shadow + glow rim
		draw_circle(c + Vector2(0, 2), r, Color(0, 0, 0, 0.30))
		draw_circle(c, r, bg)
		draw_arc(c, r, 0.0, TAU, 40, rim, 2.8 if _held else 2.0, true)
		var fg := WHITE

		match icon_kind:
			"fire":
				# Crisp tactical reticle + bullet ring
				draw_arc(c, r * 0.44, 0.0, TAU, 32, Color(1, 1, 1, 0.92), 3.0, true)
				draw_circle(c, 5.0, fg)
				for ang: float in [0.0, PI * 0.5, PI, PI * 1.5]:
					var d := Vector2(cos(ang), sin(ang))
					draw_line(c + d * (r * 0.28), c + d * (r * 0.62), fg, 3.0, true)
			"jump":
				# Bold double upward leap chevrons
				for yo: float in [-7.0, 6.0]:
					draw_polyline(PackedVector2Array([c + Vector2(-14, yo + 8), c + Vector2(0, yo - 6), c + Vector2(14, yo + 8)]), fg, 3.8, true)
			"reload":
				# Curved circular reload arrow
				draw_arc(c, r * 0.42, deg_to_rad(-40), deg_to_rad(250), 26, fg, 3.2, true)
				var tip := c + Vector2(cos(deg_to_rad(-40)), sin(deg_to_rad(-40))) * (r * 0.42)
				draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-11, -3), tip + Vector2(-2, 10)]), fg)
			"cam":
				# Camera body + lens ring + 3P/1P badge
				draw_rect(Rect2(c - Vector2(15, 10), Vector2(30, 18)), fg, false, 2.4)
				draw_circle(c + Vector2(0, -1), 5.5, accent_col)
				var f := GameState.font_mono
				if f: draw_string(f, Vector2(0, c.y + 21), sub_label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, WHITE)
			"left":
				draw_polyline(PackedVector2Array([c + Vector2(11, -18), c + Vector2(-11, 0), c + Vector2(11, 18)]), fg, 5.0, true)
			"right":
				draw_polyline(PackedVector2Array([c + Vector2(-11, -18), c + Vector2(11, 0), c + Vector2(-11, 18)]), fg, 5.0, true)
			"pause":
				draw_rect(Rect2(c + Vector2(-9, -11), Vector2(6, 22)), fg, true)
				draw_rect(Rect2(c + Vector2(3, -11), Vector2(6, 22)), fg, true)
			"exit":
				draw_rect(Rect2(c + Vector2(-14, -12), Vector2(16, 24)), fg, false, 2.4)
				draw_line(c + Vector2(-4, 0), c + Vector2(14, 0), fg, 3.2, true)
				draw_polyline(PackedVector2Array([c + Vector2(7, -7), c + Vector2(15, 0), c + Vector2(7, 7)]), fg, 3.2, true)


# ================= TACTILE DIRECTIONAL JOYSTICK RING =================
class JoyRing extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.48
		draw_circle(c, r, Color(0.04, 0.065, 0.10, 0.34))
		draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.30), 2.0, true)
		draw_arc(c, r * 0.72, 0.0, TAU, 40, Color(0.18, 0.82, 0.98, 0.22), 1.4, true)
		for ang: float in [0.0, PI * 0.5, PI, PI * 1.5]:
			var d := Vector2(cos(ang), sin(ang))
			var p := Vector2(-d.y, d.x)
			draw_colored_polygon(PackedVector2Array([
				c + d * (r * 0.90),
				c + d * (r * 0.78) + p * 6.0,
				c + d * (r * 0.78) - p * 6.0,
			]), Color(1, 1, 1, 0.42))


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
		draw_circle(c, r + 9.0, Color(0.035, 0.052, 0.08, 0.78))
		draw_arc(c, r + 9.0, 0.0, TAU, 48, Color(1, 1, 1, 0.16), 1.6, true)
		var a0 := deg_to_rad(135.0)
		var sweep := deg_to_rad(270.0)
		draw_arc(c, r, a0, a0 + sweep, 40, Color(1, 1, 1, 0.14), 6.5, true)
		var frac := clampf(speed_kmh / maxf(max_kmh, 60.0), 0.0, 1.0)
		var col := Color(0.18, 0.82, 0.98).lerp(Color(0.96, 0.28, 0.24), smoothstep(0.68, 1.0, frac))
		if frac > 0.01:
			draw_arc(c, r, a0, a0 + sweep * frac, 40, col, 7.0, true)
		var hcol := Color(0.16, 0.86, 0.54) if hull_pct > 0.48 else Color(0.94, 0.24, 0.30)
		draw_arc(c, r - 11.0, deg_to_rad(60.0), deg_to_rad(60.0 + 60.0 * hull_pct), 20, hcol, 4.0, true)
		var f_disp := GameState.font_display
		if f_disp:
			draw_string(f_disp, c + Vector2(-48, 8), "%d" % int(round(speed_kmh)), HORIZONTAL_ALIGNMENT_CENTER, 96, 38, WHITE)
			draw_string(f_disp, c + Vector2(-48, 25), "KM/H • G%d" % gear, HORIZONTAL_ALIGNMENT_CENTER, 96, 13, Color(0.72, 0.84, 0.95))
			draw_string(f_disp, c + Vector2(-50, -26), veh_name.left(14), HORIZONTAL_ALIGNMENT_CENTER, 100, 11, CYAN)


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

		var road_top := clampf(c.y + (-90.0 - ppos.z) * scale_m, 0.0, s.y)
		for rz in TrafficGraph.ROAD_ZS:
			var ry: float = c.y + (float(rz) - ppos.z) * scale_m
			if ry >= -8 and ry <= s.y + 8:
				draw_rect(Rect2(0, ry - 2.8, s.x, 5.6), Color(0.24, 0.27, 0.32))
		for rx in TrafficGraph.ROAD_XS:
			var cx: float = c.x + (float(rx) - ppos.x) * scale_m
			if cx >= -8 and cx <= s.x + 8 and road_top < s.y:
				draw_rect(Rect2(cx - 2.8, road_top, 5.6, s.y - road_top), Color(0.24, 0.27, 0.32))

		for br: Rect2 in GameState.building_rects:
			var r := Rect2(c.x + (br.position.x - ppos.x) * scale_m, c.y + (br.position.y - ppos.z) * scale_m, br.size.x * scale_m, br.size.y * scale_m)
			if r.intersects(Rect2(Vector2.ZERO, s)):
				draw_rect(r, Color(0.32, 0.38, 0.46, 0.82))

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

		var rp := c + Vector2(GameState.repair_pos.x - ppos.x, GameState.repair_pos.z - ppos.z) * scale_m
		if Rect2(4, 4, s.x - 8, s.y - 8).has_point(rp):
			draw_circle(rp, 4.0, Color(0.18, 0.88, 0.56))

		if GameState.mission_active:
			var mp := c + Vector2(GameState.mission_pos.x - ppos.x, GameState.mission_pos.z - ppos.z) * scale_m
			mp.x = clampf(mp.x, 8.0, s.x - 8.0); mp.y = clampf(mp.y, 8.0, s.y - 8.0)
			draw_circle(mp, 5.2, Color(0.98, 0.80, 0.22, 0.96))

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
		draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, 0.26), false, 2.0)


func _pill(bg: Color, border: Color = BORDER, radius: int = 18, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg; sb.border_color = border
	sb.set_border_width_all(bw); sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0, 0, 0, 0.28); sb.shadow_size = 7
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


func _make_icon_btn(kind: String, sz: Vector2, accent := CYAN, filled := false, sub := "") -> IconButton:
	var b := IconButton.new()
	b.icon_kind = kind; b.accent_col = accent; b.is_filled = filled; b.sub_label = sub
	b.custom_minimum_size = sz; b.size = sz
	return b


func _safe_pad() -> Vector2:
	if OS.has_feature("android") or OS.has_feature("ios"):
		var sa := DisplayServer.get_display_safe_area()
		var ws := DisplayServer.window_get_size()
		if ws.x > 0 and sa.size.x > 0:
			return Vector2(clampf(float(sa.position.x), 20.0, 56.0), clampf(float(sa.position.y), 14.0, 34.0))
	return Vector2(24.0, 18.0)


func _build_menu() -> void:
	_menu_root = Control.new()
	_menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_menu_root)

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.36, 0.74, 1.0])
	grad.colors = PackedColorArray([
		Color(0.02, 0.032, 0.06, 0.84), Color(0.02, 0.032, 0.06, 0.44),
		Color(0.02, 0.032, 0.06, 0.10), Color(0.02, 0.032, 0.06, 0.0),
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
	tag.text = "COASTAL OPEN WORLD  •  V3.2 ULTRA"
	_font(tag, "mono", 12, CYAN); v.add_child(tag)

	var title := Label.new()
	title.text = "SUNBAY\nDRIFT"
	_font(title, "disp", 86, WHITE)
	title.add_theme_constant_override("line_spacing", -14)
	v.add_child(title)

	var sub := Label.new()
	sub.text = "Planar Reflections • Occlusion & Pooling • Elevated Metro\nCrush Physics • Hinged Doors • 3D Grass • Mobile Touch Pro"
	_font(sub, "body", 15, MUTED); v.add_child(sub)

	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 12); v.add_child(sp)
	var play_btn := _big_btn("PLAY CITY", Vector2(264, 64), true)
	play_btn.pressed.connect(func() -> void:
		_menu_root.visible = false; _hud_root.visible = true
		GameState.game_started = true; GameState.set_paused(false)
		play_pressed.emit()
	)
	v.add_child(play_btn)

	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); v.add_child(row)
	var how_btn := _big_btn("CONTROLS", Vector2(158, 52), false)
	how_btn.pressed.connect(func() -> void: _caller = "menu"; _menu_root.visible = false; _howto_root.visible = true)
	row.add_child(how_btn)
	var set_btn := _big_btn("SETTINGS", Vector2(158, 52), false)
	set_btn.pressed.connect(func() -> void: _caller = "menu"; _menu_root.visible = false; _settings_root.visible = true)
	row.add_child(set_btn)


func _big_btn(txt: String, min_sz: Vector2, primary: bool) -> Button:
	var b := Button.new()
	b.text = txt; b.custom_minimum_size = min_sz
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; b.focus_mode = Control.FOCUS_NONE
	_font(b, "disp", 24 if primary else 18, WHITE)
	var rad := int(min_sz.y * 0.5)
	b.add_theme_stylebox_override("normal", _pill(CRIMSON if primary else GLASS, BORDER, rad, 0 if primary else 1))
	b.add_theme_stylebox_override("hover", _pill(Color(0.96, 0.34, 0.36) if primary else Color(0.14, 0.20, 0.28, 0.88), WHITE, rad, 1))
	b.add_theme_stylebox_override("pressed", _pill(Color(0.74, 0.16, 0.20) if primary else Color(0.08, 0.12, 0.18, 0.96), CYAN, rad, 1))
	return b


func _pill_btn(txt: String, sz: Vector2, accent := Color(0, 0, 0, 0), radius: int = 28, fsize: int = 18) -> Button:
	var b := Button.new()
	b.text = txt; b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE; b.mouse_filter = Control.MOUSE_FILTER_STOP
	_font(b, "disp", fsize, WHITE)
	var bg := Color(accent.r, accent.g, accent.b, 0.84) if accent.a > 0.0 else GLASS
	b.add_theme_stylebox_override("normal", _pill(bg, Color(1, 1, 1, 0.28), radius, 1))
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

	# TOP-LEFT: Rounded GPS Minimap + Cash/Mission pills
	var map_wrap := Panel.new()
	_place(map_wrap, 0.0, 0.0, pad.x, pad.y, 138, 138)
	map_wrap.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	map_wrap.add_theme_stylebox_override("panel", _pill(Color(0, 0, 0, 1), Color(1, 1, 1, 0.28), 18, 0))
	map_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(map_wrap)
	_minimap = MinimapView.new()
	_minimap.size = Vector2(138, 138)
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_wrap.add_child(_minimap)

	var cash_box := PanelContainer.new()
	_place(cash_box, 0.0, 0.0, pad.x, pad.y + 144, 178, 30)
	var csb := _pill(GLASS, BORDER, 15, 1)
	csb.content_margin_left = 12; csb.content_margin_right = 12; csb.content_margin_top = 4; csb.content_margin_bottom = 4
	cash_box.add_theme_stylebox_override("panel", csb)
	_hud_root.add_child(cash_box)
	_cash_lbl = Label.new(); _font(_cash_lbl, "mono", 12, WHITE); cash_box.add_child(_cash_lbl)

	_mission_box = PanelContainer.new()
	_place(_mission_box, 0.0, 0.0, pad.x, pad.y + 180, 206, 46)
	var msb := _pill(GLASS, Color(0.98, 0.78, 0.22, 0.55), 10, 1)
	msb.border_width_left = 3; msb.content_margin_left = 10; msb.content_margin_right = 10; msb.content_margin_top = 4; msb.content_margin_bottom = 4
	_mission_box.add_theme_stylebox_override("panel", msb)
	_hud_root.add_child(_mission_box)
	var mv := VBoxContainer.new(); mv.add_theme_constant_override("separation", 1); _mission_box.add_child(mv)
	_mission_t = Label.new(); _font(_mission_t, "disp", 16, GOLD); mv.add_child(_mission_t)
	_mission_s = Label.new(); _font(_mission_s, "mono", 11, WHITE); mv.add_child(_mission_s)

	_toast_lbl = Label.new()
	_place(_toast_lbl, 0.5, 0.0, -250, pad.y + 4, 500, 34)
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_font(_toast_lbl, "disp", 24, GOLD)
	_toast_lbl.visible = false
	_hud_root.add_child(_toast_lbl)

	_fps_lbl = Label.new()
	_place(_fps_lbl, 0.0, 0.0, pad.x + 148, pad.y + 4, 90, 22)
	_font(_fps_lbl, "mono", 12, EMERALD)
	_fps_lbl.visible = GameState.show_fps
	_hud_root.add_child(_fps_lbl)

	# TOP-RIGHT: Wanted Stars, Modern Vector Pause Icon, Health + Armor bars
	var tr := VBoxContainer.new()
	_place(tr, 1.0, 0.0, -pad.x - 230, pad.y, 230, 128)
	tr.add_theme_constant_override("separation", 7)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(tr)

	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_END
	top_row.add_theme_constant_override("separation", 8)
	tr.add_child(top_row)
	for _i in range(3):
		var st := Label.new(); st.text = "★"
		_font(st, "disp", 30, Color(1, 1, 1, 0.20))
		top_row.add_child(st); _stars.append(st)

	var pbtn := _make_icon_btn("pause", Vector2(58, 58), CYAN, false)
	pbtn.pressed.connect(func() -> void: _pause_root.visible = true; GameState.set_paused(true))
	top_row.add_child(pbtn)

	var hp_bg := ColorRect.new(); hp_bg.color = Color(0, 0, 0, 0.50); hp_bg.custom_minimum_size = Vector2(182, 8)
	hp_bg.size_flags_horizontal = Control.SIZE_SHRINK_END; tr.add_child(hp_bg)
	_hp_fill = ColorRect.new(); _hp_fill.color = EMERALD; _hp_fill.size = Vector2(182, 8); hp_bg.add_child(_hp_fill)

	var ar_bg := ColorRect.new(); ar_bg.color = Color(0, 0, 0, 0.50); ar_bg.custom_minimum_size = Vector2(182, 6)
	ar_bg.size_flags_horizontal = Control.SIZE_SHRINK_END; tr.add_child(ar_bg)
	_armor_fill = ColorRect.new(); _armor_fill.color = CYAN; _armor_fill.size = Vector2(91, 6); ar_bg.add_child(_armor_fill)

	_speed_gauge = SpeedGauge.new()
	_place(_speed_gauge, 1.0, 0.0, -pad.x - 144, pad.y + 92, 144, 134)
	_speed_gauge.visible = false
	_speed_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_speed_gauge)

	# Crosshair
	_crosshair = Control.new()
	_place(_crosshair, 0.5, 0.5, 0, 0, 0, 0)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_crosshair)
	for r in [Rect2(-10, -1, 6, 2), Rect2(4, -1, 6, 2), Rect2(-1, -10, 2, 6), Rect2(-1, 4, 2, 6)]:
		var bar := ColorRect.new(); bar.color = Color(1, 1, 1, 0.88); bar.position = r.position; bar.size = r.size
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; _crosshair.add_child(bar)
	_hit_x = Label.new(); _hit_x.text = "×"; _hit_x.position = Vector2(-11, -21)
	_font(_hit_x, "disp", 34, CRIMSON); _hit_x.visible = false; _crosshair.add_child(_hit_x)

	# ================= LARGE MODERN ON-FOOT MOBILE CONTROLS =================
	_foot_ctrl = Control.new()
	_foot_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_foot_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_foot_ctrl)

	_joy_base = JoyRing.new()
	_place(_joy_base, 0.0, 1.0, pad.x + 14, -192, 162, 162)
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foot_ctrl.add_child(_joy_base)
	_joy_knob = Panel.new()
	_joy_knob.size = Vector2(62, 62); _joy_knob.position = Vector2(50, 50)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_knob.add_theme_stylebox_override("panel", _pill(Color(0.96, 0.98, 1.0, 0.82), CYAN, 31, 3))
	_joy_base.add_child(_joy_knob)

	# Thumb-arc right-side controls (72–114 px generous touch targets!)
	var fire_btn := _make_icon_btn("fire", Vector2(114, 114), CRIMSON, true)
	_place(fire_btn, 1.0, 1.0, -pad.x - 122, -134, 114, 114)
	fire_btn.button_down.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.firing_held = true; GameState.foot_player.fire_once()
	)
	fire_btn.button_up.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.firing_held = false
	)
	_foot_ctrl.add_child(fire_btn)

	var jump_btn := _make_icon_btn("jump", Vector2(86, 86), CYAN, false)
	_place(jump_btn, 1.0, 1.0, -pad.x - 222, -104, 86, 86)
	jump_btn.button_down.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.jump()
	)
	_foot_ctrl.add_child(jump_btn)

	var rel_btn := _make_icon_btn("reload", Vector2(72, 72), GOLD, false)
	_place(rel_btn, 1.0, 1.0, -pad.x - 216, -188, 72, 72)
	rel_btn.pressed.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.reload_weapon()
	)
	_foot_ctrl.add_child(rel_btn)

	_foot_cam_btn = _make_icon_btn("cam", Vector2(72, 72), CYAN, false, "3P")
	_place(_foot_cam_btn, 1.0, 1.0, -pad.x - 296, -158, 72, 72)
	_foot_cam_btn.pressed.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.toggle_camera()
	)
	_foot_ctrl.add_child(_foot_cam_btn)

	_weapon_btn = _make_icon_btn("weapon", Vector2(148, 54), CYAN, false, "PISTOL")
	_place(_weapon_btn, 1.0, 1.0, -pad.x - 154, -200, 148, 54)
	_weapon_btn.pressed.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.cycle_weapon()
	)
	_foot_ctrl.add_child(_weapon_btn)

	var ammo_box := PanelContainer.new()
	_place(ammo_box, 1.0, 1.0, -pad.x - 154, -234, 148, 28)
	var asb := _pill(GLASS, BORDER, 14, 1)
	asb.content_margin_left = 10; asb.content_margin_right = 10; asb.content_margin_top = 3; asb.content_margin_bottom = 3
	ammo_box.add_theme_stylebox_override("panel", asb)
	_foot_ctrl.add_child(ammo_box)
	_ammo_lbl = Label.new(); _ammo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_font(_ammo_lbl, "mono", 12, WHITE); ammo_box.add_child(_ammo_lbl)

	_enter_btn = _pill_btn("ENTER", Vector2(246, 60), Color(0.10, 0.56, 0.84), 30, 19)
	_place(_enter_btn, 0.5, 1.0, -123, -92, 246, 60)
	_enter_btn.visible = false
	_enter_btn.pressed.connect(func() -> void:
		if GameState.foot_player: GameState.foot_player.try_enter_vehicle()
	)
	_foot_ctrl.add_child(_enter_btn)

	_metro_btn = _pill_btn("BOARD METRO", Vector2(256, 58), Color(0.12, 0.68, 0.72), 29, 18)
	_place(_metro_btn, 0.5, 1.0, -128, -162, 256, 58)
	_metro_btn.visible = false
	_metro_btn.pressed.connect(func() -> void:
		if GameState.metro_system: GameState.metro_system.board_player()
	)
	_foot_ctrl.add_child(_metro_btn)

	# ================= LARGE MODERN DRIVING PEDALS & ICONS =================
	_drive_ctrl = Control.new()
	_drive_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drive_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drive_ctrl.visible = false
	_hud_root.add_child(_drive_ctrl)

	var left_btn := _make_icon_btn("left", Vector2(112, 104), CYAN, false)
	_place(left_btn, 0.0, 1.0, pad.x + 12, -130, 112, 104)
	left_btn.button_down.connect(func() -> void: _set_drive("steer", 1.0))
	left_btn.button_up.connect(func() -> void: _set_drive("steer", 0.0))
	_drive_ctrl.add_child(left_btn)

	var right_btn := _make_icon_btn("right", Vector2(112, 104), CYAN, false)
	_place(right_btn, 0.0, 1.0, pad.x + 138, -130, 112, 104)
	right_btn.button_down.connect(func() -> void: _set_drive("steer", -1.0))
	right_btn.button_up.connect(func() -> void: _set_drive("steer", 0.0))
	_drive_ctrl.add_child(right_btn)

	var exit_btn := _make_icon_btn("exit", Vector2(72, 72), Color(0.86, 0.88, 0.92), false)
	_place(exit_btn, 0.0, 1.0, pad.x + 14, -214, 72, 72)
	exit_btn.pressed.connect(func() -> void:
		var v := GameState.active_vehicle as DrivableVehicle
		if v: v.exit_vehicle()
	)
	_drive_ctrl.add_child(exit_btn)

	var gas_btn := _make_icon_btn("gas", Vector2(114, 148), EMERALD, true)
	_place(gas_btn, 1.0, 1.0, -pad.x - 122, -170, 114, 148)
	gas_btn.button_down.connect(func() -> void: _set_drive("gas", 1.0))
	gas_btn.button_up.connect(func() -> void: _set_drive("gas", 0.0))
	_drive_ctrl.add_child(gas_btn)

	var brk_btn := _make_icon_btn("brake", Vector2(102, 102), CRIMSON, true)
	_place(brk_btn, 1.0, 1.0, -pad.x - 238, -124, 102, 102)
	brk_btn.button_down.connect(func() -> void: _set_drive("brake", 1.0))
	brk_btn.button_up.connect(func() -> void: _set_drive("brake", 0.0))
	_drive_ctrl.add_child(brk_btn)

	var drift_btn := _make_icon_btn("drift", Vector2(104, 58), GOLD, false)
	_place(drift_btn, 1.0, 1.0, -pad.x - 238, -194, 104, 58)
	drift_btn.button_down.connect(func() -> void: _set_drive("drift", 1.0))
	drift_btn.button_up.connect(func() -> void: _set_drive("drift", 0.0))
	_drive_ctrl.add_child(drift_btn)

	_cam_btn = _make_icon_btn("cam", Vector2(72, 72), CYAN, false, "3P")
	_place(_cam_btn, 1.0, 1.0, -pad.x - 94, -252, 72, 72)
	_cam_btn.pressed.connect(func() -> void:
		var v := GameState.active_vehicle as DrivableVehicle
		if v:
			v.toggle_camera()
			_cam_btn.sub_label = "1P" if v.first_person else "3P"
			_cam_btn.queue_redraw()
	)
	_drive_ctrl.add_child(_cam_btn)

	# ================= METRO RIDE OVERLAY =================
	_metro_ctrl = Control.new()
	_metro_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_metro_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_metro_ctrl.visible = false
	_hud_root.add_child(_metro_ctrl)
	var m_exit := _pill_btn("EXIT TRAIN", Vector2(236, 60), CRIMSON, 30, 19)
	_place(m_exit, 0.5, 1.0, -118, -94, 236, 60)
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
	var card := _sheet(Vector2(380, 460)); _pause_root.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 12); card.add_child(v)
	var t := Label.new(); t.text = "PAUSED"; _font(t, "disp", 34, WHITE); v.add_child(t)
	var r := _big_btn("RESUME", Vector2(320, 54), true)
	r.pressed.connect(func() -> void: _pause_root.visible = false; GameState.set_paused(false))
	v.add_child(r)
	var st := _big_btn("SETTINGS", Vector2(320, 50), false)
	st.pressed.connect(func() -> void: _caller = "pause"; _pause_root.visible = false; _settings_root.visible = true)
	v.add_child(st)
	var cl := _big_btn("CLEAR WANTED", Vector2(320, 50), false)
	cl.pressed.connect(func() -> void: GameState.clear_wanted(); _pause_root.visible = false; GameState.set_paused(false))
	v.add_child(cl)
	_time_btn = _big_btn("TIME: AUTO", Vector2(320, 48), false)
	_time_btn.pressed.connect(func() -> void:
		GameState.time_mode = (GameState.time_mode + 1) % 4
		GameState.save_settings()
		_time_btn.text = "TIME: " + ["AUTO", "DAY", "SUNSET", "NIGHT"][GameState.time_mode]
	)
	v.add_child(_time_btn)
	var sv := _big_btn("SAVE GAME", Vector2(320, 48), false)
	sv.pressed.connect(func() -> void: GameState.save_game(); _pause_root.visible = false; GameState.set_paused(false); _show_toast("PROGRESS SAVED"))
	v.add_child(sv)
	var rs := _big_btn("RESTART CITY", Vector2(320, 48), false)
	rs.pressed.connect(func() -> void: _pause_root.visible = false; GameState.reset_refs(); get_tree().reload_current_scene())
	v.add_child(rs)


func _build_settings() -> void:
	_settings_root = _dim(); add_child(_settings_root)
	var card := _sheet(Vector2(480, 420)); _settings_root.add_child(card)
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
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; qb.custom_minimum_size = Vector2(0, 44)
		_font(qb, "disp", 18, WHITE)
		var idx := i
		qb.pressed.connect(func() -> void: GameState.quality = idx; GameState.save_settings())
		qh.add_child(qb); _qual_btns.append(qb)
	_fps_tog = Button.new(); _fps_tog.custom_minimum_size = Vector2(0, 44)
	_font(_fps_tog, "mono", 12, WHITE)
	_fps_tog.pressed.connect(func() -> void: GameState.show_fps = not GameState.show_fps; GameState.save_settings())
	v.add_child(_fps_tog)
	var bk := _big_btn("BACK", Vector2(180, 48), true)
	bk.pressed.connect(func() -> void:
		_settings_root.visible = false
		if _caller == "menu": _menu_root.visible = true
		else: _pause_root.visible = true
	)
	v.add_child(bk)


func _build_howto() -> void:
	_howto_root = _dim(); add_child(_howto_root)
	var card := _sheet(Vector2(620, 410)); _howto_root.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 10); card.add_child(v)
	var t := Label.new(); t.text = "CONTROLS & CREDITS"; _font(t, "disp", 32, WHITE); v.add_child(t)
	var body := Label.new(); body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = "• ON FOOT: Left floating stick to walk/sprint (WASD+Shift), swipe right to aim, FIRE icon (LMB), JUMP chevron (Space), RELOAD arc (R), weapon pill (Q), CAM icon (V).\n• VEHICLES: Walk near any vehicle and tap ENTER (E) to swing the door open & drive. GAS/BRAKE pedals + DRIFT caliper leave skid marks; live suspension squat/dive/roll, crush dents & popped hoods.\n• TECH (V3.2): ACES tone mapping, HDRI sky, planar water & wet puddle reflections, triplanar PBR grit/AO buildings, reflective curtain-wall glass, clearcoat paint, HDR neon bloom, volumetric lamp cones, rain/steam particles, speed motion blur & forward_plus SSR/SSAO/SDFGI."
	_font(body, "body", 13, WHITE); v.add_child(body)
	var ok := _big_btn("GOT IT", Vector2(180, 48), true)
	ok.pressed.connect(func() -> void: _howto_root.visible = false; _menu_root.visible = true)
	v.add_child(ok)


func _dim() -> Control:
	var c := Control.new(); c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); c.visible = false
	var d := ColorRect.new(); d.color = Color(0.02, 0.03, 0.05, 0.72); d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); c.add_child(d)
	return c


func _sheet(sz: Vector2) -> PanelContainer:
	var p := PanelContainer.new(); p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -sz.x * 0.5; p.offset_right = sz.x * 0.5; p.offset_top = -sz.y * 0.5; p.offset_bottom = sz.y * 0.5
	var sb := _pill(GLASS_CARD, BORDER, 18, 1)
	sb.content_margin_left = 26; sb.content_margin_right = 26; sb.content_margin_top = 20; sb.content_margin_bottom = 20
	p.add_theme_stylebox_override("panel", sb)
	return p


func bind_foot_player(p: FootPlayer) -> void:
	p.nearby_vehicle_changed.connect(func(v: DrivableVehicle) -> void:
		if v: _enter_btn.text = "ENTER " + v.display_name; _enter_btn.visible = true
		else: _enter_btn.visible = false
	)
	p.ammo_changed.connect(func(nm: String, cur: int, mx: int) -> void:
		_weapon_btn.sub_label = nm; _weapon_btn.queue_redraw()
		_ammo_lbl.text = "%d / %d" % [cur, mx]
	)
	p.cam_mode_changed.connect(func(is_fp: bool) -> void:
		if _foot_cam_btn:
			_foot_cam_btn.sub_label = "1P" if is_fp else "3P"
			_foot_cam_btn.queue_redraw()
	)


func _sync_settings() -> void:
	_vol_sl.set_value_no_signal(GameState.master_volume)
	_sens_sl.set_value_no_signal(GameState.look_sensitivity)
	_fps_tog.text = "FPS COUNTER: " + ("ON" if GameState.show_fps else "OFF")
	_fps_lbl.visible = GameState.show_fps
	for i in range(_qual_btns.size()):
		var act := (GameState.quality == i)
		_qual_btns[i].add_theme_stylebox_override("normal", _pill(CYAN if act else GLASS, WHITE if act else BORDER, 22, 1))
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
	_hp_fill.size.x = 182.0 * clampf(GameState.player_health / 100.0, 0.0, 1.0)
	_armor_fill.size.x = 182.0 * clampf(GameState.player_armor / 100.0, 0.0, 1.0)
	for i in range(_stars.size()):
		_stars[i].add_theme_color_override("font_color", CRIMSON if i < GameState.wanted_level else Color(1, 1, 1, 0.20))
	if driving:
		var v := GameState.active_vehicle as DrivableVehicle
		_cam_btn.sub_label = "1P" if v.first_person else "3P"
		_cam_btn.queue_redraw()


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
	if not _hud_root.visible:
		if _blur_layer: _blur_layer.visible = false
		return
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
		_cam_btn.sub_label = "1P" if v.first_person else "3P"
		_cam_btn.queue_redraw()
		if _blur_layer and _blur_mat:
			var want_blur := clampf((v.speed_kmh - 55.0) / 135.0, 0.0, 1.0) * 0.42
			if GameState.quality == 0: want_blur = 0.0
			_blur_layer.visible = want_blur > 0.01
			if _blur_layer.visible:
				_blur_mat.set_shader_parameter("blur_strength", want_blur)
	elif _blur_layer and _blur_layer.visible:
		_blur_layer.visible = false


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
	var rad := 62.0
	if off.length() > rad: off = off.normalized() * rad
	_joy_knob.position = (_joy_base.size - _joy_knob.size) * 0.5 + off
	p.move_vec = off / rad
