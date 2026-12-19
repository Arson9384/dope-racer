class_name TrackPath extends RefCounted

var points: PackedVector3Array = PackedVector3Array()
var length: float = 0.0
var looped: bool = true

var finish_position: Vector3
var finish_forward: Vector3
var finish_right: Vector3

var start_distance: float = 0.0
var end_distance: float = 0.0
var straight_distance: float = 0.0

var valid: bool = false

const ARC_STEPS := 4

static func build(grid: GridMap) -> TrackPath:

	var result := TrackPath.new()

	if grid == null or grid.mesh_library == null:
		push_error("TrackPath: no GridMap / MeshLibrary given")
		return result

	var tiles := {}
	var finish_cells: Array[Vector3i] = []

	for cell in grid.get_used_cells():

		var item_name := grid.mesh_library.get_item_name(grid.get_cell_item(cell))
		if not item_name.begins_with("track"): continue

		var basis := grid.get_cell_item_basis(cell)
		var is_corner := item_name.contains("corner")

		var opens: Array[Vector3i] = []
		opens.append(_side(basis * Vector3(0, 0, 1)))
		opens.append(_side(basis * (Vector3(-1, 0, 0) if is_corner else Vector3(0, 0, -1))))

		tiles[cell] = {"opens": opens, "corner": is_corner, "finish": item_name.contains("finish")}

		if item_name.contains("finish"): finish_cells.append(cell)

	var start := Vector3i.ZERO
	var steps: Array = []

	for candidate in finish_cells:
		var walk := _walk(tiles, candidate, tiles[candidate]["opens"][0])
		if walk["closed"]:
			start = candidate
			steps = walk["steps"]
			break

	if steps.is_empty():
		result.looped = false
		for candidate in finish_cells:
			var exit_side: Vector3i = tiles[candidate]["opens"][0]
			var walk := _walk(tiles, candidate, exit_side)
			var found := false
			for i in range(1, walk["steps"].size()):
				if tiles[walk["steps"][i][0]]["finish"]: found = true
			if not found: continue

			start = candidate
			var back: Array = _walk(tiles, candidate, tiles[candidate]["opens"][1])["steps"]
			for i in range(back.size() - 1, 0, -1):
				steps.append([back[i][0], back[i][2], back[i][1]])
			steps.append_array(walk["steps"])
			break

	if steps.is_empty():
		push_error("TrackPath: no loop or start-to-end road with 'track-finish' tiles found")
		return result

	var half: float = grid.cell_size.x * 0.5
	var previous := Vector3.ZERO
	var travelled := 0.0

	for step in steps:

		var cell: Vector3i = step[0]
		var entry_vec := Vector3(step[1])
		var exit_vec := Vector3(step[2])
		var centre := grid.map_to_local(cell)
		var tile_points: Array[Vector3] = []

		if tiles[cell]["corner"]:
			var pivot := centre + (entry_vec + exit_vec) * half
			var from_vec := (centre + entry_vec * half) - pivot
			var to_vec := (centre + exit_vec * half) - pivot
			for i in ARC_STEPS:
				tile_points.append(pivot + from_vec.slerp(to_vec, float(i) / ARC_STEPS))
		else:
			tile_points.append(centre + entry_vec * half)
			tile_points.append(centre)

		for local_point in tile_points:
			var p := grid.to_global(local_point)
			if not result.points.is_empty(): travelled += previous.distance_to(p)
			result.points.append(p)
			previous = p

		if tiles[cell]["corner"]:
			result.straight_distance = travelled + previous.distance_to(grid.to_global(centre + exit_vec * half))

		if tiles[cell]["finish"]:
			if cell == start: result.start_distance = travelled
			else: result.end_distance = travelled

	if not result.looped:
		var last: Array = steps[-1]
		var edge := grid.to_global(grid.map_to_local(last[0]) + Vector3(last[2]) * half)
		travelled += previous.distance_to(edge)
		result.points.append(edge)
	else:
		travelled += previous.distance_to(result.points[0])

	result.length = travelled

	var forward := grid.global_transform.basis * Vector3(tiles[start]["opens"][0])
	forward.y = 0.0
	result.finish_position = grid.to_global(grid.map_to_local(start))
	result.finish_forward = forward.normalized()
	result.finish_right = result.finish_forward.cross(Vector3.UP).normalized()

	result.valid = true
	return result

static func _walk(tiles: Dictionary, start: Vector3i, exit_side: Vector3i) -> Dictionary:

	var opens: Array[Vector3i] = tiles[start]["opens"]
	var steps: Array = [[start, opens[0] if opens[1] == exit_side else opens[1], exit_side]]
	var cell := start

	for i in tiles.size():
		var next_cell := cell + exit_side
		if not tiles.has(next_cell): break
		var next_opens: Array[Vector3i] = tiles[next_cell]["opens"]
		var came_from := -exit_side
		if not next_opens.has(came_from): break
		if next_cell == start: return {"closed": true, "steps": steps}
		exit_side = next_opens[0] if next_opens[1] == came_from else next_opens[1]
		cell = next_cell
		steps.append([cell, came_from, exit_side])

	return {"closed": false, "steps": steps}

static func _side(v: Vector3) -> Vector3i:
	return Vector3i(roundi(v.x), 0, roundi(v.z))

func point_at_distance(distance: float) -> Vector3:
	var d := fposmod(distance, length) if looped else clampf(distance, 0.0, length)
	var count := points.size() if looped else points.size() - 1
	for i in count:
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var seg := a.distance_to(b)
		if d <= seg:
			return a.lerp(b, d / maxf(seg, 0.001))
		d -= seg
	return points[0] if looped else points[-1]

func distance_of(pos: Vector3, hint: float = -1.0) -> float:
	var best := maxf(hint, 0.0)
	var best_gap := INF
	var travelled := 0.0
	var count := points.size() if looped else points.size() - 1
	for i in count:
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var seg := Vector2(b.x - a.x, b.z - a.z)
		var t := clampf(Vector2(pos.x - a.x, pos.z - a.z).dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
		var d := travelled + seg.length() * t
		travelled += a.distance_to(b)
		if hint >= 0.0:
			var away := absf(d - hint)
			if looped: away = minf(away, length - away)
			if away > 20.0: continue
		var gap := Vector2(pos.x - a.x - seg.x * t, pos.z - a.z - seg.y * t).length()
		if gap < best_gap:
			best_gap = gap
			best = d
	return best
