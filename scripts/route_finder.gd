class_name RouteFinder
extends RefCounted

const NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-1, 0)
]

func find_path(grid: BattlefieldGrid, start: Vector2i, exits: Array[Vector2i]) -> Array[Vector2i]:
	var empty_path: Array[Vector2i] = []
	if not grid.is_walkable(start) or exits.is_empty():
		return empty_path

	var reachable_exits: Dictionary = {}
	for exit_cell in exits:
		if grid.is_walkable(exit_cell):
			reachable_exits[exit_cell] = true
	if reachable_exits.is_empty():
		return empty_path

	var queue: Array[Vector2i] = [start]
	var visited: Dictionary = {start: true}
	var previous: Dictionary = {}
	var queue_index := 0
	var found_exit := Vector2i(-1, -1)

	while queue_index < queue.size():
		var current: Vector2i = queue[queue_index]
		queue_index += 1
		if reachable_exits.has(current):
			found_exit = current
			break

		for offset in NEIGHBOR_OFFSETS:
			var neighbor: Vector2i = current + offset
			if visited.has(neighbor) or not grid.is_walkable(neighbor):
				continue
			visited[neighbor] = true
			previous[neighbor] = current
			queue.append(neighbor)

	if found_exit == Vector2i(-1, -1):
		return empty_path

	var path: Array[Vector2i] = [found_exit]
	while path.back() != start:
		path.append(previous[path.back()])
	path.reverse()
	return path

func all_entries_reach_exit(grid: BattlefieldGrid, entries: Array[Vector2i], exits: Array[Vector2i]) -> bool:
	if entries.is_empty() or exits.is_empty():
		return false
	for entry in entries:
		if find_path(grid, entry, exits).is_empty():
			return false
	return true
