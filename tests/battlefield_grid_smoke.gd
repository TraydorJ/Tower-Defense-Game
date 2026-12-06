extends SceneTree

const GRID_SCRIPT_PATH := "res://scripts/battlefield_grid.gd"
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var grid_script := load(GRID_SCRIPT_PATH) as Script
	if grid_script == null:
		push_error("BattlefieldGrid implementation is missing.")
		quit(1)
		return

	var grid: Object = grid_script.new()
	grid.configure(Vector2i(24, 16), 1.0, Vector3(-12.0, 0.0, -8.0))

	test_configured_dimensions_are_inclusive(grid)
	test_world_cell_conversion_round_trips_cell_centers(grid)
	test_out_of_bounds_cells_are_rejected(grid)
	test_blocked_cells_are_not_walkable(grid)
	test_buildable_state_is_separate_from_walkability(grid)

	if failures == 0:
		print("BATTLEFIELD_GRID_SMOKE_TEST: PASS")
		quit(0)
	else:
		push_error("BATTLEFIELD_GRID_SMOKE_TEST: %d failure(s)" % failures)
		quit(1)

func test_configured_dimensions_are_inclusive(grid: Object) -> void:
	_check(grid.contains(Vector2i(0, 0)), "first cell must be inside the board")
	_check(grid.contains(Vector2i(23, 15)), "last cell must be inside the board")
	_check(not grid.contains(Vector2i(-1, 0)), "negative x must be outside the board")
	_check(not grid.contains(Vector2i(24, 15)), "x equal to width must be outside the board")
	_check(not grid.contains(Vector2i(23, 16)), "y equal to height must be outside the board")

func test_world_cell_conversion_round_trips_cell_centers(grid: Object) -> void:
	for cell in [Vector2i(0, 0), Vector2i(11, 7), Vector2i(23, 15)]:
		var center: Vector3 = grid.cell_to_world(cell)
		_check(grid.world_to_cell(center) == cell, "cell center must convert back to its source cell")

func test_out_of_bounds_cells_are_rejected(grid: Object) -> void:
	_check(grid.world_to_cell(Vector3(-12.001, 0.0, -7.5)) == Vector2i(-1, 0), "world positions just outside the left edge must floor outside")
	_check(grid.world_to_cell(Vector3(12.0, 0.0, 8.0)) == Vector2i(24, 16), "world positions on the far edge must map outside")
	_check(not grid.is_walkable(Vector2i(-1, 0)), "out-of-bounds cells must not be walkable")
	grid.set_blocked(Vector2i(24, 16), true)
	_check(not grid.contains(Vector2i(24, 16)), "blocking an out-of-bounds cell must not expand the board")

func test_blocked_cells_are_not_walkable(grid: Object) -> void:
	var cell := Vector2i(5, 6)
	_check(grid.is_walkable(cell), "unblocked in-bounds cells must be walkable")
	grid.set_blocked(cell, true)
	_check(not grid.is_walkable(cell), "blocked cells must not be walkable")
	grid.set_blocked(cell, false)
	_check(grid.is_walkable(cell), "unblocking a cell must restore walkability")


func test_buildable_state_is_separate_from_walkability(grid: Object) -> void:
	var cell := Vector2i(8, 8)
	grid.set_buildable(cell, false)
	_check(grid.is_walkable(cell), "reserved route cells must remain traversable")
	_check(not grid.is_buildable(cell), "reserved route cells must reject tower placement")
	grid.set_buildable(cell, true)
	_check(grid.is_buildable(cell), "a cell can be made buildable again")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("BATTLEFIELD_GRID_SMOKE_TEST: " + message)
