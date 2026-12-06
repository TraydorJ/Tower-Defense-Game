class_name BattlefieldGrid
extends RefCounted

var board_size: Vector2i = Vector2i.ZERO
var cell_size: float = 1.0
var world_origin: Vector3 = Vector3.ZERO
var _blocked_cells: Dictionary = {}
var _non_buildable_cells: Dictionary = {}

func configure(size: Vector2i, configured_cell_size: float, origin: Vector3) -> void:
	board_size = Vector2i(maxi(0, size.x), maxi(0, size.y))
	cell_size = maxf(0.0001, configured_cell_size)
	world_origin = origin
	_blocked_cells.clear()
	_non_buildable_cells.clear()

func contains(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < board_size.x and cell.y < board_size.y

func world_to_cell(world_position: Vector3) -> Vector2i:
	var local_position := world_position - world_origin
	return Vector2i(
		floori(local_position.x / cell_size),
		floori(local_position.z / cell_size)
	)

func cell_to_world(cell: Vector2i) -> Vector3:
	return world_origin + Vector3(
		(float(cell.x) + 0.5) * cell_size,
		0.0,
		(float(cell.y) + 0.5) * cell_size
	)

func is_walkable(cell: Vector2i) -> bool:
	return contains(cell) and not _blocked_cells.has(cell)

func is_buildable(cell: Vector2i) -> bool:
	return is_walkable(cell) and not _non_buildable_cells.has(cell)

func set_buildable(cell: Vector2i, buildable: bool) -> void:
	if not contains(cell):
		return
	if buildable:
		_non_buildable_cells.erase(cell)
	else:
		_non_buildable_cells[cell] = true

func set_blocked(cell: Vector2i, blocked: bool) -> void:
	if not contains(cell):
		return
	if blocked:
		_blocked_cells[cell] = true
	else:
		_blocked_cells.erase(cell)
