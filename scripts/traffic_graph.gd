class_name TrafficGraph
extends RefCounted

## Road grid coordinates shared by CityBuilder, AI traffic, Police Dispatch, and HUD Minimap.
## Expanded 6x5 avenue grid (410m x 300m developed city + beach & bay = ~600m x 520m world).

const ROAD_XS := [-160.0, -96.0, -32.0, 32.0, 96.0, 160.0]
const ROAD_ZS := [-84.0, -24.0, 36.0, 96.0, 156.0]
const ROAD_W := 14.0
const LANE_OFF := 3.4


static func nearest_intersection(pos: Vector3) -> Vector2:
	var bx := ROAD_XS[0]
	var bd := 1e9
	for rx in ROAD_XS:
		var d := absf(pos.x - rx)
		if d < bd:
			bd = d
			bx = rx
	var bz := ROAD_ZS[0]
	bd = 1e9
	for rz in ROAD_ZS:
		var d := absf(pos.z - rz)
		if d < bd:
			bd = d
			bz = rz
	return Vector2(bx, bz)


static func next_grid_node(ix: float, iz: float, axis: String, dir: float) -> Dictionary:
	## Choose straight or valid turn at an intersection without teleport-wrapping!
	var xi := ROAD_XS.find(ix)
	var zi := ROAD_ZS.find(iz)
	var options: Array[Dictionary] = []

	if axis == "x":
		var nx := xi + int(sign(dir))
		if nx >= 0 and nx < ROAD_XS.size():
			options.append({"axis": "x", "dir": dir, "tx": ROAD_XS[nx], "tz": iz, "weight": 3.0})
		if zi + 1 < ROAD_ZS.size():
			options.append({"axis": "z", "dir": 1.0, "tx": ix, "tz": ROAD_ZS[zi + 1], "weight": 1.2})
		if zi - 1 >= 0:
			options.append({"axis": "z", "dir": -1.0, "tx": ix, "tz": ROAD_ZS[zi - 1], "weight": 1.2})
	else:
		var nz := zi + int(sign(dir))
		if nz >= 0 and nz < ROAD_ZS.size():
			options.append({"axis": "z", "dir": dir, "tx": ix, "tz": ROAD_ZS[nz], "weight": 3.0})
		if xi + 1 < ROAD_XS.size():
			options.append({"axis": "x", "dir": 1.0, "tx": ROAD_XS[xi + 1], "tz": iz, "weight": 1.2})
		if xi - 1 >= 0:
			options.append({"axis": "x", "dir": -1.0, "tx": ROAD_XS[xi - 1], "tz": iz, "weight": 1.2})

	if options.is_empty():
		return {"axis": axis, "dir": -dir, "tx": ix, "tz": iz}

	# Prefer straight, occasionally turn — natural city flow
	var total := 0.0
	for o in options:
		total += float(o["weight"])
	var r := randf() * total
	var acc := 0.0
	for o in options:
		acc += float(o["weight"])
		if r <= acc:
			return o
	return options[0]


static func lane_point(ix: float, iz: float, axis: String, dir: float) -> Vector3:
	if axis == "x":
		return Vector3(ix, 0.22, iz + (LANE_OFF if dir > 0.0 else -LANE_OFF))
	return Vector3(ix + (-LANE_OFF if dir > 0.0 else LANE_OFF), 0.22, iz)


static func find_police_spawn_road(player_pos: Vector3) -> Dictionary:
	## Pick an intersection lane point well outside camera view (55m - 125m away) for realistic dispatch.
	var best: Array[Dictionary] = []
	for rx in ROAD_XS:
		for rz in ROAD_ZS:
			var p := Vector3(rx, 0.22, rz)
			var d := p.distance_to(player_pos)
			if d > 58.0 and d < 130.0:
				var axis := "x" if absf(player_pos.x - rx) > absf(player_pos.z - rz) else "z"
				var dir := (1.0 if player_pos.x > rx else -1.0) if axis == "x" else (1.0 if player_pos.z > rz else -1.0)
				best.append({"pos": lane_point(rx, rz, axis, dir), "axis": axis, "dir": dir, "yaw": (90.0 if dir > 0 else -90.0) if axis == "x" else (0.0 if dir > 0 else 180.0)})
	if best.is_empty():
		return {"pos": Vector3(96.0, 0.22, 36.0), "axis": "x", "dir": -1.0, "yaw": -90.0}
	return best[randi() % best.size()]
