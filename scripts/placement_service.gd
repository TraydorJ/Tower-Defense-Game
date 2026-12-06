class_name PlacementService
extends RefCounted

var _route_finder: RouteFinder = RouteFinder.new()

func can_place(
	grid: BattlefieldGrid,
	cell: Vector2i,
	entries: Array[Vector2i],
	exits: Array[Vector2i],
	available_gold: int,
	tower_cost: int
) -> Dictionary:
	var routes: Array = []
	if not grid.contains(cell):
		return _result(false, "out_of_bounds", routes)
	if not grid.is_walkable(cell):
		return _result(false, "occupied", routes)
	if not grid.is_buildable(cell):
		return _result(false, "not_buildable", routes)
	if entries.has(cell) or exits.has(cell):
		return _result(false, "entry_or_exit", routes)
	if available_gold < tower_cost:
		return _result(false, "insufficient_gold", routes)
	if entries.is_empty() or exits.is_empty():
		return _result(false, "missing_routes", routes)

	# Temporarily test the candidate as blocked, then restore the walkable state.
	# The candidate is known to be walkable above, so this always restores its prior state.
	grid.set_blocked(cell, true)
	var every_entry_has_route := true
	for entry in entries:
		var path: Array[Vector2i] = _route_finder.find_path(grid, entry, exits)
		routes.append(path)
		if path.is_empty():
			every_entry_has_route = false
	grid.set_blocked(cell, false)
	if not every_entry_has_route:
		return _result(false, "blocks_route", routes)
	return _result(true, "ok", routes)

func apply_placement(grid: BattlefieldGrid, cell: Vector2i) -> bool:
	if not grid.is_buildable(cell):
		return false
	grid.set_blocked(cell, true)
	return true

func _result(valid: bool, reason: String, routes: Array) -> Dictionary:
	return {
		"valid": valid,
		"reason": reason,
		"routes": routes
	}
