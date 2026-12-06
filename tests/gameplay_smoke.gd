extends SceneTree

const GAME_SCENE := preload("res://scenes/main.tscn")
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := GAME_SCENE.instantiate()
	root.add_child(game)
	await process_frame

	test_match_starts_in_build_phase(game)
	test_camera_is_elevated_and_current(game)
	test_build_cells_match_grid_bounds(game)
	test_path_and_objective_cells_are_not_buildable(game)

	_check(game.gold == 260, "Starting gold should be 260")
	_check(game.lives == 20, "Starting lives should be 20")
	_check(game.grid.board_size == Vector2i(24, 16), "Expected a 24 by 16 build grid")
	_check(game.total_path_length > 30.0, "Enemy route should have a valid length")

	game._place_tower_at_cell(Vector2i(3, 5))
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
	game._spawn_enemy(11)
	_check(game.enemies.back()["kind"] == "brute", "Wave three should include a heavy brute")
	_check(int(game.enemies.back()["armor_parts"]) == 3, "Brutes should have three visible armor pieces")
	_check(game.enemies.back()["body"] is MeshInstance3D, "Enemy should expose an animated body mesh")
	_check(float(game.enemies.back()["speed"]) < runner_speed, "Brutes should move slower than runners")
	_check(float(game.enemies.back()["max_health"]) > float(game.enemies[-2]["max_health"]), "Brutes should have substantially more health")

	game.gold = 1000
	test_spawned_enemy_uses_computed_route(game)
	test_enemy_repaths_after_accepted_placement(game)
	test_enemy_is_not_trapped_by_placement_near_its_cell(game)
	test_existing_combat_damage_still_works_after_route_migration(game)
	_clear_enemies(game)
	_clear_towers(game)
	game.gold = 1000
	test_valid_tap_places_tower_and_deducts_cost_once(game)
	test_invalid_tap_preserves_gold_and_selection(game)
	test_occupied_cell_selects_existing_tower(game)
	test_hud_input_does_not_place_tower(game)
	test_cancel_clears_preview_without_spending_gold(game)
	test_preview_states_cover_valid_invalid_occupied_and_unaffordable(game)
	_clear_enemies(game)
	_clear_towers(game)
	test_wave_start_enters_wave_active(game)
	test_clearing_fifth_wave_triggers_victory(game)
	test_zero_lives_triggers_defeat(game)
	test_match_end_disables_further_placement_and_wave_start(game)

	game.queue_free()
	if failures > 0:
		push_error("GAMEPLAY_SMOKE_TEST: %d failure(s)" % failures)
		quit(1)
	else:
		print("GAMEPLAY_SMOKE_TEST: PASS")
		quit(0)




func test_match_starts_in_build_phase(game: Node3D) -> void:
	_check(game.has_method("_set_match_state"), "game must expose explicit match-state transitions")
	if not game.has_method("_set_match_state"):
		return
	_check(int(game.get("match_state")) == 0, "new match must start in BUILD_PHASE")

func test_wave_start_enters_wave_active(game: Node3D) -> void:
	_check(game.has_method("_set_match_state"), "game must expose explicit match-state transitions")
	if not game.has_method("_set_match_state"):
		return
	game.wave = 0
	game._set_match_state(0)
	game._start_wave()
	_check(game.wave == 1, "starting the first wave must advance the wave number")
	_check(int(game.get("match_state")) == 1, "starting a wave must enter WAVE_ACTIVE")
	_check(game.wave_active, "legacy wave_active flag must reflect WAVE_ACTIVE")

func test_clearing_fifth_wave_triggers_victory(game: Node3D) -> void:
	_check(game.has_method("_set_match_state") and game.has_method("_finish_match"), "game must expose match-state and match-finish transitions")
	if not game.has_method("_set_match_state") or not game.has_method("_finish_match"):
		return
	game.wave = 4
	game._set_match_state(0)
	game._start_wave()
	_check(game.wave == 5, "fifth wave must start after the fourth wave")
	_check(int(game.get("match_state")) == 1, "fifth wave must enter WAVE_ACTIVE")
	game.spawn_remaining = 0
	game.enemies.clear()
	game._update_wave_spawning(0.016)
	_check(int(game.get("match_state")) == 2, "clearing the fifth wave must trigger VICTORY")
	_check(game.game_over, "victory must end active gameplay")

func test_zero_lives_triggers_defeat(game: Node3D) -> void:
	_check(game.has_method("_set_match_state"), "game must expose explicit match-state transitions")
	if not game.has_method("_set_match_state"):
		return
	_clear_enemies(game)
	game.wave = 1
	game.lives = 1
	game._set_match_state(1)
	game._spawn_enemy(0)
	if game.enemies.is_empty():
		_check(false, "defeat test setup must spawn an enemy")
		return
	var enemy: Dictionary = game.enemies.back()
	var beyond_path: float = float(enemy["path_length"]) + 1.0
	enemy["path_distance"] = beyond_path
	enemy["distance"] = beyond_path
	game._update_enemies(0.01)
	_check(game.lives == 0, "enemy escape must decrement the final life")
	_check(int(game.get("match_state")) == 3, "zero lives must trigger DEFEAT")
	_check(game.game_over, "defeat must end active gameplay")

func test_match_end_disables_further_placement_and_wave_start(game: Node3D) -> void:
	_check(game.has_method("_finish_match") and game.has_method("_set_match_state"), "game must expose terminal match transitions")
	if not game.has_method("_finish_match") or not game.has_method("_set_match_state"):
		return
	_clear_enemies(game)
	game._set_match_state(0)
	game.wave = 2
	game._finish_match(true)
	var gold_before: int = game.gold
	var wave_before: int = game.wave
	var cell := Vector2i(7, 8)
	_check(not game._place_tower_at_cell(cell), "tower placement must be disabled after match end")
	_check(game.grid.is_walkable(cell), "rejected post-match placement must not occupy a cell")
	_check(game.gold == gold_before, "rejected post-match placement must not spend gold")
	game._start_wave()
	_check(game.wave == wave_before, "wave start must be disabled after match end")
	_check(int(game.get("match_state")) == 2, "match state must remain terminal after rejected actions")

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
	game._place_tower_at_cell(Vector2i(3, 5))
	game._spawn_enemy(0)
	var enemy: Dictionary = game.enemies.back()
	var health_before: float = float(enemy["health"])
	game.towers.back()["cooldown"] = 0.0
	game._update_towers(0.01)
	_check(not game.projectiles.is_empty(), "tower must still fire at enemies following computed routes")
	game._update_projectiles(1.0)
	_check(float(enemy["health"]) < health_before, "computed-route enemies must still receive combat damage")


func test_valid_tap_places_tower_and_deducts_cost_once(game: Node3D) -> void:
	_clear_towers(game)
	game.gold = 1000
	game._select_tower_type("Archer")
	_check(game.has_method("_handle_cell_tap"), "game controller must handle grid-cell taps")
	if not game.has_method("_handle_cell_tap"):
		return
	var gold_before: int = game.gold
	var cell := Vector2i(4, 8)
	game.call("_handle_cell_tap", cell)
	_check(game.towers.size() == 1, "valid cell tap must create exactly one tower")
	_check(game.gold == gold_before - 80, "valid cell tap must deduct the selected tower cost once")
	game.call("_handle_cell_tap", cell)
	_check(game.towers.size() == 1, "tapping the same occupied cell must select rather than duplicate a tower")
	_check(game.gold == gold_before - 80, "selecting an existing tower must not deduct gold again")

func test_invalid_tap_preserves_gold_and_selection(game: Node3D) -> void:
	_clear_towers(game)
	game.gold = 1000
	game._select_tower_type("Cannon")
	var gold_before: int = game.gold
	var selected_before: String = game.selected_type
	_check(game.has_method("_handle_cell_tap"), "game controller must handle grid-cell taps")
	if not game.has_method("_handle_cell_tap"):
		return
	game.call("_handle_cell_tap", Vector2i(11, 2))
	_check(game.gold == gold_before, "invalid cell tap must not spend gold")
	_check(game.selected_type == selected_before, "invalid cell tap must preserve selected tower type")
	_check(game.towers.is_empty(), "invalid cell tap must not create a tower")

func test_occupied_cell_selects_existing_tower(game: Node3D) -> void:
	_clear_towers(game)
	game.gold = 1000
	game._select_tower_type("Archer")
	var cell := Vector2i(6, 8)
	_check(game.has_method("_handle_cell_tap"), "game controller must handle grid-cell taps")
	if not game.has_method("_handle_cell_tap"):
		return
	game.call("_handle_cell_tap", cell)
	if game.towers.is_empty():
		_check(false, "test setup must create a tower to select")
		return
	var existing: Dictionary = game.towers.back()
	game._select_tower_type("Cannon")
	var gold_before: int = game.gold
	game.call("_handle_cell_tap", cell)
	_check(game.selected_tower.get("cell") == cell, "occupied cell tap must select the existing tower")
	_check(game.selected_tower.get("type") == "Archer", "occupied cell tap must not replace the existing tower")
	_check(game.gold == gold_before, "selecting an occupied cell must not spend gold")
	_check(game.towers.size() == 1 and game.towers[0] == existing, "occupied cell tap must not create a duplicate tower")

func test_hud_input_does_not_place_tower(game: Node3D) -> void:
	_clear_towers(game)
	game.gold = 1000
	game._select_tower_type("Archer")
	var regions_value: Variant = game.get("hud_hit_regions")
	_check(regions_value is Array, "HUD panels must be registered as pointer hit regions")
	if not regions_value is Array:
		return
	var regions: Array = regions_value
	_check(not regions.is_empty(), "HUD panels must include at least one pointer hit region")
	if regions.is_empty():
		return
	var region: Control = regions[0]
	var rect := region.get_global_rect()
	_check(rect.size.x > 0.0 and rect.size.y > 0.0, "HUD hit region must have a measurable screen rectangle")
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = rect.get_center()
	var gold_before: int = game.gold
	game._unhandled_input(event)
	_check(game.towers.is_empty(), "HUD pointer input must not create a battlefield tower")
	_check(game.gold == gold_before, "HUD pointer input must not consume gold")

func test_cancel_clears_preview_without_spending_gold(game: Node3D) -> void:
	_clear_towers(game)
	game.gold = 1000
	game._select_tower_type("Archer")
	_check(game.has_method("_show_placement_preview"), "game controller must show a placement preview")
	_check(game.has_method("_cancel_placement"), "game controller must cancel placement previews")
	if not game.has_method("_show_placement_preview") or not game.has_method("_cancel_placement"):
		return
	var gold_before: int = game.gold
	game.call("_show_placement_preview", Vector2i(7, 8))
	var preview: MeshInstance3D = game.get("preview_node")
	_check(preview != null and preview.visible, "placement preview must be visible before cancellation")
	_check(game.gold == gold_before, "showing a placement preview must not spend gold")
	game.call("_cancel_placement")
	_check(game.get("preview_state") == "none", "cancelling must clear the preview state")
	_check(game.get("preview_node") == null or not preview.visible, "cancelling must hide or release the preview node")
	_check(game.gold == gold_before, "cancelling placement must not spend gold")


func test_preview_states_cover_valid_invalid_occupied_and_unaffordable(game: Node3D) -> void:
	_clear_towers(game)
	game.gold = 1000
	game._select_tower_type("Archer")
	var grid: Object = game.get("grid")
	var entries: Array = game.get("entry_cells")
	var valid_cell := Vector2i(8, 8)
	var gold_before: int = game.gold
	game._show_placement_preview(valid_cell)
	_check(game.get("preview_state") == "valid", "affordable walkable cells must show a valid preview")
	_check(grid.is_walkable(valid_cell), "previewing a valid cell must not occupy it")
	_check(game.gold == gold_before, "previewing a valid cell must not spend gold")

	game._show_placement_preview(entries[0])
	_check(game.get("preview_state") == "invalid", "reserved objective cells must show an invalid preview")

	var occupied_cell := Vector2i(6, 8)
	_check(game._place_tower_at_cell(occupied_cell), "test setup must place a tower for occupied preview")
	game._show_placement_preview(occupied_cell)
	_check(game.get("preview_state") == "occupied", "existing tower cells must show an occupied preview")

	game.gold = 0
	game._show_placement_preview(Vector2i(9, 8))
	_check(game.get("preview_state") == "unaffordable", "cells that exceed available gold must show an unaffordable preview")

func _clear_towers(game: Node3D) -> void:
	for tower in game.towers:
		if is_instance_valid(tower["node"]):
			tower["node"].queue_free()
		game.grid.set_blocked(tower["cell"], false)
	game.towers.clear()
	game.selected_tower = {}
	game._refresh_enemy_routes()
	game._refresh_selection_ring()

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
