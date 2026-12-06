extends SceneTree

const GAME_SCENE := preload("res://scenes/main.tscn")
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := GAME_SCENE.instantiate()
	root.add_child(game)
	await process_frame

	test_camera_is_elevated_and_current(game)
	test_build_cells_match_grid_bounds(game)
	test_path_and_objective_cells_are_not_buildable(game)

	_check(game.gold == 260, "Starting gold should be 260")
	_check(game.lives == 20, "Starting lives should be 20")
	_check(game.pads.size() == 12, "Expected 12 build pads")
	_check(game.total_path_length > 30.0, "Enemy route should have a valid length")

	game._place_tower(0)
	_check(game.towers.size() == 1, "Tower placement should create one tower")
	_check(game.gold == 180, "Archer placement should deduct 80 gold")
	_check(game.selection_ring.visible, "Selected tower should show its attack range")

	game._spawn_enemy()
	_check(game.enemies.size() == 1, "Enemy spawn should create one enemy")
	var health_before: float = game.enemies[0]["health"]
	game.towers[0]["cooldown"] = 0.0
	game._update_towers(0.01)
	_check(game.projectiles.size() == 1, "Tower should acquire a target and fire")
	game._update_projectiles(1.0)
	_check(float(game.enemies[0]["health"]) < health_before, "Projectile should damage its target")
	_check(float(game.enemies[0]["health_fill"].scale.x) < 1.0, "Enemy health bar should reflect damage")

	game._upgrade_selected()
	_check(int(game.selected_tower["level"]) == 2, "Upgrade should increase tower level")
	_check(game.gold == 115, "Upgrade should deduct 65 gold")

	game._sell_selected()
	_check(game.towers.is_empty(), "Selling should remove the tower")
	_check(game.gold == 167, "Selling should refund 65 percent of base cost")

	game._start_wave()
	_check(game.wave == 1 and game.wave_active, "Starting a wave should activate wave one")
	game._update_wave_spawning(0.2)
	_check(game.enemies.size() == 2, "Wave spawning should add an enemy to the existing test enemy")

	var remaining_lives: int = game.lives
	game.enemies[0]["distance"] = game.total_path_length + 1.0
	game._update_enemies(0.01)
	_check(game.lives == remaining_lives - 1, "An escaped enemy should cost one life")
	_check(game.enemies.size() == 1, "Escaped enemy should be removed")

	game.wave = 3
	game._spawn_enemy(2)
	_check(game.enemies.back()["kind"] == "runner", "Wave three should include a fast runner")
	var runner_speed: float = game.enemies.back()["speed"]
	game._spawn_enemy(4)
	_check(game.enemies.back()["kind"] == "brute", "Wave three should include a heavy brute")
	_check(int(game.enemies.back()["armor_parts"]) == 3, "Brutes should have three visible armor pieces")
	_check(game.enemies.back()["body"] is MeshInstance3D, "Enemy should expose an animated body mesh")
	_check(game.PAD_PICK_RADIUS > 0.82, "Build pad touch target should be more forgiving")
	_check(float(game.enemies.back()["speed"]) < runner_speed, "Brutes should move slower than runners")
	_check(float(game.enemies.back()["max_health"]) > float(game.enemies[-2]["max_health"]), "Brutes should have substantially more health")

	game.gold = 1000
	test_spawned_enemy_uses_computed_route(game)
	test_enemy_repaths_after_accepted_placement(game)
	test_enemy_is_not_trapped_by_placement_near_its_cell(game)
	test_existing_combat_damage_still_works_after_route_migration(game)

	game.queue_free()
	if failures > 0:
		push_error("GAMEPLAY_SMOKE_TEST: %d failure(s)" % failures)
		quit(1)
	else:
		print("GAMEPLAY_SMOKE_TEST: PASS")
		quit(0)



func test_camera_is_elevated_and_current(game: Node3D) -> void:
	var camera := game.get_viewport().get_camera_3d()
	_check(camera != null, "battlefield camera must be active")
	if camera == null:
		return
	_check(camera.current, "battlefield camera must be the current viewport camera")
	_check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "battlefield camera must use orthographic projection")
	_check(camera.global_position.y > 10.0, "battlefield camera must be elevated above the board")
	_check(absf(camera.global_position.x) > 5.0 and absf(camera.global_position.z) > 5.0, "camera must use an angled isometric viewpoint")
	_check(camera.rotation_degrees.x < -25.0 and camera.rotation_degrees.x > -70.0, "camera must look down at an elevated angle")

func test_build_cells_match_grid_bounds(game: Node3D) -> void:
	var grid: Object = game.get("grid")
	var overlay := game.get("buildable_overlay") as MultiMeshInstance3D
	_check(grid != null, "game must own a battlefield grid")
	_check(overlay != null and overlay.multimesh != null, "buildable cells must have a rendered overlay")
	if grid == null or overlay == null or overlay.multimesh == null:
		return
	var board_size: Vector2i = grid.get("board_size")
	var expected_count := 0
	for x in range(board_size.x):
		for y in range(board_size.y):
			if grid.is_buildable(Vector2i(x, y)):
				expected_count += 1
	_check(overlay.multimesh.instance_count == expected_count, "rendered build cells must match model buildability exactly")

func test_path_and_objective_cells_are_not_buildable(game: Node3D) -> void:
	var grid: Object = game.get("grid")
	var entries: Array = game.get("entry_cells")
	var exits: Array = game.get("exit_cells")
	_check(grid != null, "game must own a battlefield grid")
	if grid == null:
		return
	for cell in entries:
		_check(not grid.is_buildable(cell), "enemy entry cells must be reserved from tower placement")
	for cell in exits:
		_check(not grid.is_buildable(cell), "objective exit cells must be reserved from tower placement")
	_check(not grid.is_buildable(Vector2i(11, 2)), "authored blocked path cells must not be buildable")
	var route_finder: Object = game.get("route_finder")
	var active_route: Array = route_finder.find_path(grid, entries[0], exits)
	_check(active_route.size() > 1 and grid.is_buildable(active_route[1]), "active traversable route cells remain buildable so the player can shape routes")

func test_spawned_enemy_uses_computed_route(game: Node3D) -> void:
	_clear_enemies(game)
	game._spawn_enemy(0)
	var enemy: Dictionary = game.enemies.back()
	_check(enemy.has("path"), "spawned enemy must store its computed route")
	if not enemy.has("path"):
		return
	var path: Array = enemy["path"]
	var entries: Array = game.get("entry_cells")
	var exits: Array = game.get("exit_cells")
	_check(not path.is_empty(), "spawned enemy must receive a computed route")
	if path.is_empty():
		return
	_check(path.front() == entries[0], "enemy route must begin at its configured entry")
	_check(exits.has(path.back()), "enemy route must end at a configured exit")
	_check(int(enemy["route_version"]) == int(game.get("route_version")), "enemy must record the current route version")
	_clear_enemies(game)
	game._spawn_enemy(1)
	var second_entry_enemy: Dictionary = game.enemies.back()
	var second_path: Array = second_entry_enemy["path"]
	_check(second_path.front() == entries[1], "second spawn must begin at the second configured entry")
	_check(exits.has(second_path.back()), "second spawn must also reach a configured exit")

func test_enemy_repaths_after_accepted_placement(game: Node3D) -> void:
	_clear_enemies(game)
	game._spawn_enemy(0)
	var enemy: Dictionary = game.enemies.back()
	_check(enemy.has("path"), "enemy must store its current path")
	_check(game.has_method("_place_tower_at_cell"), "game controller must expose validated cell placement")
	var grid: Object = game.get("grid")
	_check(grid != null, "game controller must own the battlefield grid")
	if not enemy.has("path") or not game.has_method("_place_tower_at_cell") or grid == null:
		return
	var old_path: Array = enemy["path"].duplicate()
	var placement_cell: Vector2i = old_path[old_path.size() / 2]
	var old_version: int = int(enemy["route_version"])
	_check(grid.is_buildable(placement_cell), "an active route cell must be eligible for route-shaping placement")
	var accepted: bool = game.call("_place_tower_at_cell", placement_cell)
	_check(accepted, "a placement preserving all entry routes must be accepted")
	_check(not grid.is_walkable(placement_cell), "accepted tower placement must occupy its grid cell")
	_check(not enemy["path"].has(placement_cell), "enemy must be rerouted around the newly occupied cell")
	_check(int(enemy["route_version"]) > old_version, "accepted placement must advance the route version")

func test_enemy_is_not_trapped_by_placement_near_its_cell(game: Node3D) -> void:
	_clear_enemies(game)
	game._spawn_enemy(0)
	game._update_enemies(0.25)
	var enemy: Dictionary = game.enemies.back()
	_check(enemy.has("current_cell") and enemy.has("path"), "active enemy must track its current cell and route")
	_check(game.has_method("_place_tower_at_cell"), "game controller must expose validated cell placement")
	if not enemy.has("current_cell") or not enemy.has("path") or not game.has_method("_place_tower_at_cell"):
		return
	var current_cell: Vector2i = enemy["current_cell"]
	var path: Array = enemy["path"]
	_check(path.size() >= 2, "enemy route must contain a next cell")
	if path.size() < 2:
		return
	var next_cell: Vector2i = path[1]
	var accepted: bool = game.call("_place_tower_at_cell", next_cell)
	_check(accepted, "blocking the next cell must be accepted when an alternate route exists")
	_check(not enemy["path"].is_empty(), "enemy must retain a route after a nearby placement")
	_check(enemy["path"].front() == current_cell, "repath must begin at the enemy's current cell")
	_check(enemy["path"].size() < 2 or enemy["path"][1] != next_cell, "enemy must not be directed into the newly occupied next cell")

func test_existing_combat_damage_still_works_after_route_migration(game: Node3D) -> void:
	_clear_enemies(game)
	game._place_tower(0)
	game._spawn_enemy(0)
	var enemy: Dictionary = game.enemies.back()
	var health_before: float = float(enemy["health"])
	game.towers.back()["cooldown"] = 0.0
	game._update_towers(0.01)
	_check(not game.projectiles.is_empty(), "tower must still fire at enemies following computed routes")
	game._update_projectiles(1.0)
	_check(float(enemy["health"]) < health_before, "computed-route enemies must still receive combat damage")

func _clear_enemies(game: Node3D) -> void:
	for enemy in game.enemies:
		if is_instance_valid(enemy["node"]):
			enemy["node"].queue_free()
	game.enemies.clear()
	for projectile in game.projectiles:
		if is_instance_valid(projectile["node"]):
			projectile["node"].queue_free()
	game.projectiles.clear()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("GAMEPLAY_SMOKE_TEST: " + message)
