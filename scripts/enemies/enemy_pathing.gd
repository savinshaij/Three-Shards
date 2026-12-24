class_name EnemyPathing
extends Node
## Builds shared AStarGrid2D navigation grids straight from the room's TileMapLayer and Traps.
## Provides separate ground and flying pathfinding so enemies route around walls and spike traps.

@export var is_flying: bool = false
@export var repath_interval: float = 0.35
@export var waypoint_reach_radius: float = 18.0
@export var trap_padding_px: float = 6.0

# Shared per-room grid cache so multiple enemies reuse the same map scan.
static var _cached_room_id: int = 0
static var _tile_size: Vector2i = Vector2i(16, 16)
static var _grid_region: Rect2i = Rect2i()
static var _solid_cells: Dictionary = {}
static var _one_way_cells: Dictionary = {}
static var _trap_cells: Dictionary = {}
static var _ground_astar: AStarGrid2D = null
static var _fly_astar: AStarGrid2D = null
static var _has_tilemap: bool = false

var _path: PackedVector2Array = PackedVector2Array()
var _path_index: int = 0
var _repath_timer: float = 0.0
var _last_goal: Vector2 = Vector2.ZERO


static func ensure_grid_for_room(room: Node) -> void:
	if room == null or not is_instance_valid(room):
		return
	var rid := room.get_instance_id()
	if rid == _cached_room_id and _ground_astar != null and _fly_astar != null:
		return

	_cached_room_id = rid
	_solid_cells.clear()
	_one_way_cells.clear()
	_trap_cells.clear()
	_has_tilemap = false

	var tilemap := _find_tilemap(room)
	if tilemap == null or tilemap.tile_set == null:
		_ground_astar = null
		_fly_astar = null
		return

	_has_tilemap = true
	_tile_size = tilemap.tile_set.tile_size
	var used := tilemap.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		_has_tilemap = false
		_ground_astar = null
		_fly_astar = null
		return

	_grid_region = used

	# Record real solid and one-way cells from the TileSet (ignores stray missing source IDs).
	for cell in tilemap.get_used_cells():
		var src_id := tilemap.get_cell_source_id(cell)
		if src_id < 0 or not tilemap.tile_set.has_source(src_id):
			continue
		var tile_data := tilemap.get_cell_tile_data(cell)
		if tile_data == null:
			continue
		if tile_data.get_collision_polygons_count(0) <= 0:
			continue
		if tile_data.is_collision_polygon_one_way(0, 0):
			_one_way_cells[cell] = true
		else:
			_solid_cells[cell] = true

	# Mark floor spike traps so walkers route around them and flyers give them light clearance.
	for node in _find_traps(room):
		var trap := node as Trap
		if trap == null:
			continue
		var t_width := float(trap.width_tiles) * 16.0
		var y_top := trap.global_position.y if trap.flip_v else trap.global_position.y - 16.0
		var y_bot := trap.global_position.y + 16.0 if trap.flip_v else trap.global_position.y
		var c0 := world_to_cell(Vector2(trap.global_position.x - 2.0, y_top + 2.0))
		var c1 := world_to_cell(Vector2(trap.global_position.x + t_width + 2.0, y_bot - 2.0))
		for cx in range(c0.x, c1.x + 1):
			for cy in range(c0.y, c1.y + 1):
				_trap_cells[Vector2i(cx, cy)] = true

	# Build flying grid (8-way, avoids solid blocks and discourages traps).
	_fly_astar = AStarGrid2D.new()
	_fly_astar.region = _grid_region
	_fly_astar.cell_size = Vector2(_tile_size)
	_fly_astar.offset = Vector2(_tile_size) * 0.5
	_fly_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_fly_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_fly_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_fly_astar.update()

	# Build ground grid (4-way, favors floor-adjacent walkable tiles, blocks solid + trap tiles).
	_ground_astar = AStarGrid2D.new()
	_ground_astar.region = _grid_region
	_ground_astar.cell_size = Vector2(_tile_size)
	_ground_astar.offset = Vector2(_tile_size) * 0.5
	_ground_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_ground_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_ground_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_ground_astar.update()

	var rx0 := _grid_region.position.x
	var rx1 := _grid_region.end.x
	var ry0 := _grid_region.position.y
	var ry1 := _grid_region.end.y

	for cx in range(rx0, rx1):
		for cy in range(ry0, ry1):
			var c := Vector2i(cx, cy)
			var solid := _solid_cells.has(c)
			var trap := _trap_cells.has(c)

			if solid:
				_fly_astar.set_point_solid(c, true)
				_ground_astar.set_point_solid(c, true)
				continue

			# Flying cost: slightly penalize hugging walls or dipping near traps.
			if trap:
				_fly_astar.set_point_weight_scale(c, 5.0)
			elif _has_solid_neighbor(c):
				_fly_astar.set_point_weight_scale(c, 1.8)

			# Ground grid: strictly block traps and give floor-adjacent cells cheap cost so walkers stay grounded.
			if trap:
				_ground_astar.set_point_solid(c, true)
				continue

			var above_solid := _solid_cells.has(Vector2i(cx, cy - 1))
			if above_solid and _has_floor_below(c, 1):
				# Only 1-tile-tall squeeze: avoid getting tall enemies wedged.
				_ground_astar.set_point_weight_scale(c, 6.0)
			elif _has_floor_below(c, 1):
				_ground_astar.set_point_weight_scale(c, 1.0)
			elif _has_floor_below(c, 2):
				_ground_astar.set_point_weight_scale(c, 1.6)
			elif _has_floor_below(c, 4):
				_ground_astar.set_point_weight_scale(c, 3.2)
			else:
				_ground_astar.set_point_weight_scale(c, 6.5)


static func _has_solid_neighbor(c: Vector2i) -> bool:
	return (
		_solid_cells.has(Vector2i(c.x + 1, c.y))
		or _solid_cells.has(Vector2i(c.x - 1, c.y))
		or _solid_cells.has(Vector2i(c.x, c.y + 1))
		or _solid_cells.has(Vector2i(c.x, c.y - 1))
	)


static func _has_floor_below(c: Vector2i, max_dist: int) -> bool:
	for d in range(1, max_dist + 1):
		var below := Vector2i(c.x, c.y + d)
		if _solid_cells.has(below) or _one_way_cells.has(below):
			return true
	return false


static func _find_tilemap(node: Node) -> TileMapLayer:
	if node is TileMapLayer:
		return node as TileMapLayer
	for child in node.get_children():
		var found := _find_tilemap(child)
		if found != null:
			return found
	return null


static func _find_traps(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	for child in node.get_children():
		if child is Trap:
			result.append(child)
		if child.get_child_count() > 0:
			result.append_array(_find_traps(child))
	return result


static func world_to_cell(world_pos: Vector2) -> Vector2i:
	return Vector2i(
		int(floor(world_pos.x / float(_tile_size.x))),
		int(floor(world_pos.y / float(_tile_size.y)))
	)


static func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(
		(float(cell.x) + 0.5) * float(_tile_size.x),
		(float(cell.y) + 0.5) * float(_tile_size.y)
	)


static func is_cell_solid(cell: Vector2i) -> bool:
	return _solid_cells.has(cell)


static func is_cell_trap(cell: Vector2i) -> bool:
	return _trap_cells.has(cell)


static func has_room_tilemap() -> bool:
	return _has_tilemap


## Checks whether a world point sits inside or just above a trap tile.
static func is_point_near_trap(world_pos: Vector2) -> bool:
	var c := world_to_cell(world_pos)
	return _trap_cells.has(c) or _trap_cells.has(Vector2i(c.x, c.y + 1))


## Computes or refreshes a path to `goal_world` and returns the next waypoint position.
func get_next_waypoint(room: Node, from_world: Vector2, goal_world: Vector2, delta: float, force_repath: bool = false) -> Vector2:
	ensure_grid_for_room(room)
	_repath_timer = maxf(_repath_timer - delta, 0.0)

	var grid := _fly_astar if is_flying else _ground_astar
	if not _has_tilemap or grid == null:
		return goal_world

	var goal_moved := goal_world.distance_to(_last_goal) > 24.0
	if force_repath or _path.is_empty() or _repath_timer <= 0.0 or goal_moved:
		_repath_timer = repath_interval
		_last_goal = goal_world
		_rebuild_path(grid, from_world, goal_world)

	while _path_index < _path.size():
		var wp := _path[_path_index]
		if from_world.distance_to(wp) <= waypoint_reach_radius:
			_path_index += 1
		else:
			return wp

	return goal_world


func clear_path() -> void:
	_path = PackedVector2Array()
	_path_index = 0
	_repath_timer = 0.0


func has_active_path() -> bool:
	return _path_index < _path.size()


func _rebuild_path(grid: AStarGrid2D, from_world: Vector2, goal_world: Vector2) -> void:
	var start_cell := _find_nearest_open_cell(grid, world_to_cell(from_world))
	var goal_cell := _find_nearest_open_cell(grid, world_to_cell(goal_world))
	if not _grid_region.has_point(start_cell) or not _grid_region.has_point(goal_cell):
		_path = PackedVector2Array()
		_path_index = 0
		return

	_path = grid.get_point_path(start_cell, goal_cell)
	_path_index = 1 if _path.size() > 1 else 0


func _find_nearest_open_cell(grid: AStarGrid2D, cell: Vector2i) -> Vector2i:
	var clamped := Vector2i(
		clampi(cell.x, _grid_region.position.x, _grid_region.end.x - 1),
		clampi(cell.y, _grid_region.position.y, _grid_region.end.y - 1)
	)
	if not grid.is_point_solid(clamped):
		return clamped

	for radius in range(1, 5):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var candidate := Vector2i(clamped.x + dx, clamped.y + dy)
				if _grid_region.has_point(candidate) and not grid.is_point_solid(candidate):
					return candidate
	return clamped
