extends SceneTree

const GRID_SCRIPT_PATH := "res://scripts/battlefield_grid.gd"
const PLACEMENT_SCRIPT_PATH := "res://scripts/placement_service.gd"
var failures: int = 0
var grid_script: Script
var placement_script: Script

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	grid_script = load(GRID_SCRIPT_PATH) as Script
	placement_script = load(PLACEMENT_SCRIPT_PATH) as Script
	if grid_script == null or placement_script == null:
		push_error("BattlefieldGrid or PlacementService implementation is missing.")
		quit(1)
		return

	test_valid_cell_is_accepted()
	test_entry_or_exit_cells_cannot_be_blocked()
	test_occupied_or_out_of_bounds_cell_is_rejected()
	test_insufficient_gold_is_rejected()
	test_reserved_cells_are_not_buildable()
	test_placement_that_blocks_all_routes_is_rejected()
	test_rejected_placement_does_not_mutate_grid()
	test_validation_returns_one_route_per_entry_when_one_is_blocked()

	if failures == 0:
		print("PLACEMENT_SERVICE_SMOKE_TEST: PASS")
		quit(0)
	else:
		push_error("PLACEMENT_SERVICE_SMOKE_TEST: %d failure(s)" % failures)
		quit(1)

func test_valid_cell_is_accepted() -> void:
	var grid := _make_grid(Vector2i(5, 5))
	var service: Object = placement_script.new()
	var entries: Array[Vector2i] = [Vector2i(0, 2)]
	var exits: Array[Vector2i] = [Vector2i(4, 2)]
	var result: Dictionary = service.can_place(grid, Vector2i(2, 1), entries, exits, 100, 50)
	_check(bool(result["valid"]), "a walkable affordable cell preserving the route must be accepted")
	_check(result["reason"] == "ok", "accepted placement must report the ok reason")
	_check(result["routes"].size() == 1, "validation must return one route for each entry")
	_check(grid.is_walkable(Vector2i(2, 1)), "validation must not commit the candidate occupancy")
	_check(service.apply_placement(grid, Vector2i(2, 1)), "valid placement should be applicable")
	_check(not grid.is_walkable(Vector2i(2, 1)), "applying placement must block the cell")
	_check(not service.apply_placement(grid, Vector2i(2, 1)), "an already occupied cell cannot be applied twice")

func test_entry_or_exit_cells_cannot_be_blocked() -> void:
	var grid := _make_grid(Vector2i(5, 5))
	var service: Object = placement_script.new()
	var entries: Array[Vector2i] = [Vector2i(0, 2)]
	var exits: Array[Vector2i] = [Vector2i(4, 2)]
	var entry_result: Dictionary = service.can_place(grid, Vector2i(0, 2), entries, exits, 100, 50)
	var exit_result: Dictionary = service.can_place(grid, Vector2i(4, 2), entries, exits, 100, 50)
	_check(not bool(entry_result["valid"]), "entry cells must remain open")
	_check(not bool(exit_result["valid"]), "exit cells must remain open")

func test_occupied_or_out_of_bounds_cell_is_rejected() -> void:
	var grid := _make_grid(Vector2i(5, 5))
	grid.set_blocked(Vector2i(2, 2), true)
	var service: Object = placement_script.new()
	var entries: Array[Vector2i] = [Vector2i(0, 2)]
	var exits: Array[Vector2i] = [Vector2i(4, 2)]
	var occupied: Dictionary = service.can_place(grid, Vector2i(2, 2), entries, exits, 100, 50)
	var outside: Dictionary = service.can_place(grid, Vector2i(-1, 2), entries, exits, 100, 50)
	_check(not bool(occupied["valid"]), "occupied cells must be rejected")
	_check(not bool(outside["valid"]), "out-of-bounds cells must be rejected")

func test_insufficient_gold_is_rejected() -> void:
	var grid := _make_grid(Vector2i(5, 5))
	var service: Object = placement_script.new()
	var entries: Array[Vector2i] = [Vector2i(0, 2)]
	var exits: Array[Vector2i] = [Vector2i(4, 2)]
	var result: Dictionary = service.can_place(grid, Vector2i(2, 1), entries, exits, 49, 50)
	_check(not bool(result["valid"]), "placement must be rejected when available gold is below tower cost")
	_check(result["reason"] == "insufficient_gold", "unaffordable placement must identify the economy rejection")

func test_placement_that_blocks_all_routes_is_rejected() -> void:
	var grid := _make_grid(Vector2i(3, 1))
	var service: Object = placement_script.new()
	var entries: Array[Vector2i] = [Vector2i(0, 0)]
	var exits: Array[Vector2i] = [Vector2i(2, 0)]
	var result: Dictionary = service.can_place(grid, Vector2i(1, 0), entries, exits, 100, 50)
	_check(not bool(result["valid"]), "blocking the only corridor must be rejected")
	_check(result["reason"] == "blocks_route", "route-destroying placement must identify the path rejection")

func test_rejected_placement_does_not_mutate_grid() -> void:
	var grid := _make_grid(Vector2i(3, 1))
	var service: Object = placement_script.new()
	var entries: Array[Vector2i] = [Vector2i(0, 0)]
	var exits: Array[Vector2i] = [Vector2i(2, 0)]
	var candidate := Vector2i(1, 0)
	var before: bool = grid.is_walkable(candidate)
	var result: Dictionary = service.can_place(grid, candidate, entries, exits, 100, 50)
	_check(not bool(result["valid"]), "the only corridor cell must not be accepted")
	_check(grid.is_walkable(candidate) == before, "rejected validation must leave grid occupancy unchanged")

func test_validation_returns_one_route_per_entry_when_one_is_blocked() -> void:
	var grid := _make_grid(Vector2i(3, 1))
	var service: Object = placement_script.new()
	var entries: Array[Vector2i] = [Vector2i(0, 0), Vector2i(2, 0)]
	var exits: Array[Vector2i] = [Vector2i(2, 0)]
	var result: Dictionary = service.can_place(grid, Vector2i(1, 0), entries, exits, 100, 50)
	_check(not bool(result["valid"]), "blocking one entry's only route must reject placement")
	_check(result["routes"].size() == 2, "validation must return one route for every entry, even after a route fails")
	if result["routes"].size() == 2:
		var second_route: Array = result["routes"][1]
		_check(second_route.front() == Vector2i(2, 0), "route results must retain entry order after a prior entry fails")


func test_reserved_cells_are_not_buildable() -> void:
	var grid := _make_grid(Vector2i(5, 5))
	var reserved := Vector2i(2, 2)
	grid.set_buildable(reserved, false)
	var service: Object = placement_script.new()
	var entries: Array[Vector2i] = [Vector2i(0, 2)]
	var exits: Array[Vector2i] = [Vector2i(4, 2)]
	var result: Dictionary = service.can_place(grid, reserved, entries, exits, 100, 50)
	_check(grid.is_walkable(reserved), "reserved cells must remain walkable for routing")
	_check(not bool(result["valid"]), "reserved cells must reject placement")
	_check(result["reason"] == "not_buildable", "reserved-cell rejection must have a clear reason")
	_check(not service.apply_placement(grid, reserved), "reserved cells must not accept committed placement")


func _make_grid(size: Vector2i) -> Object:
	var grid: Object = grid_script.new()
	grid.configure(size, 1.0, Vector3.ZERO)
	return grid

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("PLACEMENT_SERVICE_SMOKE_TEST: " + message)
