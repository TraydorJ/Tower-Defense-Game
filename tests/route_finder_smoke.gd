extends SceneTree

const GRID_SCRIPT_PATH := "res://scripts/battlefield_grid.gd"
const ROUTE_SCRIPT_PATH := "res://scripts/route_finder.gd"
var failures: int = 0
var grid_script: Script
var route_script: Script

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	grid_script = load(GRID_SCRIPT_PATH) as Script
	route_script = load(ROUTE_SCRIPT_PATH) as Script
	if grid_script == null or route_script == null:
		push_error("BattlefieldGrid or RouteFinder implementation is missing.")
		quit(1)
		return

	test_path_includes_start_and_exit()
	test_route_uses_alternate_exit_when_nearest_is_blocked()
	test_unreachable_start_returns_empty_path()
	test_all_entries_must_reach_an_exit()
	test_neighbor_order_is_deterministic()

	if failures == 0:
		print("ROUTE_FINDER_SMOKE_TEST: PASS")
		quit(0)
	else:
		push_error("ROUTE_FINDER_SMOKE_TEST: %d failure(s)" % failures)
		quit(1)

func test_path_includes_start_and_exit() -> void:
	var grid := _make_grid(Vector2i(5, 3))
	var route: Object = route_script.new()
	var exits: Array[Vector2i] = [Vector2i(4, 1)]
	var path: Array[Vector2i] = route.find_path(grid, Vector2i(0, 1), exits)
	_check(path.size() == 5, "straight route should contain five cells")
	_check(path.front() == Vector2i(0, 1), "route must include its start")
	_check(path.back() == Vector2i(4, 1), "route must include its selected exit")

func test_route_uses_alternate_exit_when_nearest_is_blocked() -> void:
	var grid := _make_grid(Vector2i(5, 3))
	grid.set_blocked(Vector2i(1, 1), true)
	var route: Object = route_script.new()
	var exits: Array[Vector2i] = [Vector2i(1, 1), Vector2i(4, 1)]
	var path: Array[Vector2i] = route.find_path(grid, Vector2i(0, 1), exits)
	_check(not path.is_empty(), "a reachable alternate exit must produce a route")
	_check(path.back() == Vector2i(4, 1), "route must select the reachable alternate exit")
	_check(not path.has(Vector2i(1, 1)), "route must not cross the blocked exit")

func test_unreachable_start_returns_empty_path() -> void:
	var grid := _make_grid(Vector2i(3, 3))
	for cell in [Vector2i(1, 0), Vector2i(2, 1), Vector2i(1, 2), Vector2i(0, 1)]:
		grid.set_blocked(cell, true)
	var route: Object = route_script.new()
	var exits: Array[Vector2i] = [Vector2i(0, 0)]
	var path: Array[Vector2i] = route.find_path(grid, Vector2i(1, 1), exits)
	_check(path.is_empty(), "isolated start must return an empty route")

func test_all_entries_must_reach_an_exit() -> void:
	var grid := _make_grid(Vector2i(5, 5))
	for y in range(5):
		grid.set_blocked(Vector2i(2, y), true)
	var route: Object = route_script.new()
	var entries: Array[Vector2i] = [Vector2i(0, 2), Vector2i(4, 2)]
	var left_exit: Array[Vector2i] = [Vector2i(0, 4)]
	_check(not route.all_entries_reach_exit(grid, entries, left_exit), "every entry must reach at least one exit")
	var both_exits: Array[Vector2i] = [Vector2i(0, 4), Vector2i(4, 4)]
	_check(route.all_entries_reach_exit(grid, entries, both_exits), "both isolated sides must be served by their own exits")

func test_neighbor_order_is_deterministic() -> void:
	var grid := _make_grid(Vector2i(3, 3))
	var route: Object = route_script.new()
	var exits: Array[Vector2i] = [Vector2i(0, 0)]
	var path: Array[Vector2i] = route.find_path(grid, Vector2i(1, 1), exits)
	_check(path.size() == 3, "two-step route should contain three cells")
	_check(path[1] == Vector2i(1, 0), "equal-length ties must prefer up before right, down, and left")

func _make_grid(size: Vector2i) -> Object:
	var grid: Object = grid_script.new()
	grid.configure(size, 1.0, Vector3.ZERO)
	return grid

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("ROUTE_FINDER_SMOKE_TEST: " + message)
