# Verdant Bastion Route-Building Vertical Slice Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the fixed-path/fixed-pad prototype with a playable isometric route-building tower-defense slice where players can place structures, shape enemy routes safely, and complete a match on Android.

**Architecture:** Keep the existing Godot project and migrate incrementally. Introduce a deterministic grid model, a route-finding service, and a placement validator that are independently testable; connect them to the existing match controller and scene before replacing visual systems. Preserve the existing combat loop where possible, adapting enemy movement to computed routes rather than rewriting combat in this slice.

**Tech Stack:** Godot 4.7.2, typed GDScript, Godot SceneTree headless tests, GitHub Actions, Android ARM64 debug export.

**Spec:** `docs/superpowers/specs/2026-12-06-verdant-bastion-3d-overhaul-design.md`

## Global Constraints

- Use Godot 4.7.2 and typed GDScript.
- Use the Compatibility renderer.
- Android ARM64 is the first delivery target; desktop editor and headless tests remain supported.
- Use an elevated isometric fixed camera and landscape-first framing.
- Preserve existing repository history, `godot-3d-foundation`, and the current project/export foundation.
- Work only on `verdant-bastion-overhaul`; do not change `main` or production.
- Do not add paid services, proprietary assets, copied game content, or new external dependencies without approval.
- Use original or appropriately licensed assets and record external asset provenance.
- Keep core rules deterministic and testable without rendering.
- Do not claim device compatibility or performance without device evidence.

## Review Focus

1. **Boundary and coordinate inputs:** cells just inside/outside the board, world positions on cell edges, and non-square viewport framing must map predictably; test grid conversion and bounds in Task 1.
2. **Multiple entrances and exits:** every active spawn must retain at least one reachable exit after any accepted placement; test every entrance/exit reachability in Tasks 2–3.
3. **Near-simultaneous placement and active enemies:** a newly blocked cell must not invalidate an enemy's current route or trap it; test placement while an enemy occupies/approaches a cell in Task 4.
4. **Touch/mouse input overlap:** taps on HUD controls must not also place towers; test input routing and cancellation in Task 6.
5. **No-build or unaffordable states:** invalid cells, occupied cells, insufficient currency, and no legal path must leave currency, occupancy, and selection unchanged; test in Tasks 3 and 6.

---

## File Structure

### Create
- `scripts/battlefield_grid.gd` — board dimensions, world/cell conversion, walkability and occupancy primitives.
- `scripts/route_finder.gd` — deterministic shortest-path search from a cell to any configured exit.
- `scripts/placement_service.gd` — placement eligibility, economy check, and route-preservation validation.
- `tests/battlefield_grid_smoke.gd` — grid dimensions, coordinate conversion, and boundary tests.
- `tests/route_finder_smoke.gd` — route existence, multiple exits, and blocked-cell tests.
- `tests/placement_service_smoke.gd` — placement acceptance/rejection and no-mutation failure tests.
- `docs/PROJECT_DIRECTION.md` — concise active project status and local verification commands if the current file needs updating.

### Modify
- `scripts/game.gd` — integrate grid/route/placement services; retain combat, rewards, and HUD where possible; replace hard-coded path and build-pad placement.
- `scenes/main.tscn` — keep the existing main scene entry point; add scene children only where the implementation needs stable ownership.
- `tests/gameplay_smoke.gd` — preserve existing combat/economy assertions and update placement/path assertions to the new grid.
- `.github/workflows/godot-ci.yml` — run on pushes to `verdant-bastion-overhaul` and PRs targeting it; run all new headless tests.
- `.github/workflows/android-debug.yml` — allow manual dispatch and pushes to `verdant-bastion-overhaul` for isolated debug APK builds.

Do not create a large generic framework or replace all game systems in one task.

---

### Task 1: Deterministic Battlefield Grid

**Files:**
- Create: `scripts/battlefield_grid.gd`
- Create: `tests/battlefield_grid_smoke.gd`

**Interfaces:**
- `BattlefieldGrid.configure(size: Vector2i, cell_size: float, world_origin: Vector3) -> void`
- `BattlefieldGrid.contains(cell: Vector2i) -> bool`
- `BattlefieldGrid.world_to_cell(world_position: Vector3) -> Vector2i`
- `BattlefieldGrid.cell_to_world(cell: Vector2i) -> Vector3`
- `BattlefieldGrid.is_walkable(cell: Vector2i) -> bool`
- `BattlefieldGrid.set_blocked(cell: Vector2i, blocked: bool) -> void`
- Board occupancy is stored in the grid model, not inferred from scene nodes.

- [ ] **Step 1: Write failing grid tests** named `test_configured_dimensions_are_inclusive`, `test_world_cell_conversion_round_trips_cell_centers`, `test_out_of_bounds_cells_are_rejected`, and `test_blocked_cells_are_not_walkable`.
- [ ] **Step 2: Run the test** with `godot --headless --path . --script res://tests/battlefield_grid_smoke.gd`; confirm expected failures before implementation.
- [ ] **Step 3: Implement the typed grid model** with a fixed cell size of 1.0 world unit and explicit origin/size supplied by the game controller. Use floor-based conversion and document that cells are centered at half-cell offsets.
- [ ] **Step 4: Run the grid test** and require `BATTLEFIELD_GRID_SMOKE_TEST: PASS`.
- [ ] **Step 5: Commit** as `feat: add deterministic battlefield grid`.

### Task 2: Multi-Entrance Route Finder

**Files:**
- Create: `scripts/route_finder.gd`
- Create: `tests/route_finder_smoke.gd`

**Interfaces:**
- `RouteFinder.find_path(grid: BattlefieldGrid, start: Vector2i, exits: Array[Vector2i]) -> Array[Vector2i]`
- `RouteFinder.all_entries_reach_exit(grid: BattlefieldGrid, entries: Array[Vector2i], exits: Array[Vector2i]) -> bool`
- Return an empty path when no exit is reachable. Returned paths include both start and chosen exit.
- Use deterministic four-direction movement with a fixed neighbor order: up, right, down, left. No diagonal corner cutting.

- [ ] **Step 1: Write failing tests** named `test_path_includes_start_and_exit`, `test_route_uses_alternate_exit_when_nearest_is_blocked`, `test_unreachable_start_returns_empty_path`, `test_all_entries_must_reach_an_exit`, and `test_neighbor_order_is_deterministic`.
- [ ] **Step 2: Run route tests** and confirm failure before implementation.
- [ ] **Step 3: Implement breadth-first search** over walkable grid cells. Reconstruct the path from predecessor data; do not mutate the grid during search.
- [ ] **Step 4: Run route tests** and require `ROUTE_FINDER_SMOKE_TEST: PASS`.
- [ ] **Step 5: Commit** as `feat: add deterministic multi-exit routing`.

### Task 3: Safe Placement Validation

**Files:**
- Create: `scripts/placement_service.gd`
- Create: `tests/placement_service_smoke.gd`

**Interfaces:**
- `PlacementService.can_place(grid: BattlefieldGrid, cell: Vector2i, entries: Array[Vector2i], exits: Array[Vector2i], available_gold: int, tower_cost: int) -> Dictionary`
- Result dictionary keys: `valid: bool`, `reason: String`, `routes: Array` (one path per entry, in entry order).
- `PlacementService.apply_placement(grid: BattlefieldGrid, cell: Vector2i) -> bool` blocks the cell only when it is in bounds and currently walkable.
- Validation must not mutate grid or economy.

- [ ] **Step 1: Write failing tests** named `test_valid_cell_is_accepted`, `test_entry_or_exit_cells_cannot_be_blocked`, `test_occupied_or_out_of_bounds_cell_is_rejected`, `test_insufficient_gold_is_rejected`, `test_placement_that_blocks_all_routes_is_rejected`, and `test_rejected_placement_does_not_mutate_grid`.
- [ ] **Step 2: Run placement tests** and confirm expected failures.
- [ ] **Step 3: Implement validation** by evaluating the candidate on a temporary occupancy view or reversible blocked-cell state; only accept when every entry can reach at least one exit. Keep validation side-effect free.
- [ ] **Step 4: Run placement tests** and require `PLACEMENT_SERVICE_SMOKE_TEST: PASS`.
- [ ] **Step 5: Commit** as `feat: validate tower placement against enemy routes`.

### Task 4: Migrate Enemy Movement to Computed Routes

**Files:**
- Modify: `scripts/game.gd`
- Modify: `tests/gameplay_smoke.gd`

**Interfaces:**
- Game controller owns one `BattlefieldGrid`, one `RouteFinder`, one `PlacementService`, configured `entry_cells: Array[Vector2i]` and `exit_cells: Array[Vector2i]`.
- Each enemy record stores `path: Array[Vector2i]`, `path_distance: float`, and `route_version: int`; retain compatibility aliases only where existing combat tests require them.
- Add `_refresh_enemy_routes() -> bool` and `_repath_enemy(enemy: Dictionary) -> bool`.

- [ ] **Step 1: Add failing gameplay tests** named `test_spawned_enemy_uses_computed_route`, `test_enemy_repaths_after_accepted_placement`, `test_enemy_is_not_trapped_by_placement_near_its_cell`, and `test_existing_combat_damage_still_works_after_route_migration`.
- [ ] **Step 2: Run gameplay tests** and confirm the new route assertions fail while recording current baseline combat assertions.
- [ ] **Step 3: Configure a 24-by-16 grid** covering the existing board footprint, with at least two entry cells and two exit cells. Convert the current path into authored blocked/non-buildable route cells for the initial map; do not make the map randomly generated.
- [ ] **Step 4: Change enemy movement** to follow the cell path returned by `RouteFinder`, preserving current enemy speed, health, armor, and combat behavior. If a placement changes the path, safely recompute routes; an enemy already on a newly blocked cell may leave that cell but no new enemy may enter it.
- [ ] **Step 5: Run gameplay smoke tests** and require existing combat/economy checks plus the new route assertions to pass.
- [ ] **Step 6: Commit** as `feat: move enemies along computed battlefield routes`.

### Task 5: Grid-Based Build Cells and Isometric Battlefield Camera

**Files:**
- Modify: `scripts/game.gd`
- Modify: `scenes/main.tscn`
- Modify: `tests/gameplay_smoke.gd`

**Interfaces:**
- Add `_build_battlefield() -> void`, `_build_grid_visuals() -> void`, and `_update_camera_framing() -> void`.
- Rendered board cells and occupancy must reflect the grid model; decorative meshes must not determine game rules.

- [ ] **Step 1: Add failing tests** named `test_camera_is_elevated_and_current`, `test_build_cells_match_grid_bounds`, and `test_path_and_objective_cells_are_not_buildable`.
- [ ] **Step 2: Run tests** and confirm failure.
- [ ] **Step 3: Replace the vertical top-down camera** with a fixed elevated isometric orthographic camera. Tune the initial transform for the board while keeping all entrances, exits, and route cells visible at the target landscape aspect ratio.
- [ ] **Step 4: Render a readable board** with distinct route, buildable, blocked, entrance, and exit treatments. Use procedural Godot meshes/materials for this slice; do not introduce unlicensed external assets.
- [ ] **Step 5: Run grid/camera gameplay tests** and require the board visuals to remain consistent with model occupancy.
- [ ] **Step 6: Commit** as `feat: render isometric grid battlefield`.

### Task 6: Touch and Mouse Placement Flow

**Files:**
- Modify: `scripts/game.gd`
- Modify: `tests/gameplay_smoke.gd`

**Interfaces:**
- Add `_handle_cell_tap(cell: Vector2i) -> void`, `_show_placement_preview(cell: Vector2i) -> void`, and `_cancel_placement() -> void`.
- A placement attempt consumes gold and creates a tower only after validation succeeds.
- HUD controls must consume their own pointer events and never trigger board placement.

- [ ] **Step 1: Add failing tests** named `test_valid_tap_places_tower_and_deducts_cost_once`, `test_invalid_tap_preserves_gold_and_selection`, `test_occupied_cell_selects_existing_tower`, `test_hud_input_does_not_place_tower`, and `test_cancel_clears_preview_without_spending_gold`.
- [ ] **Step 2: Run tests** and confirm the expected interaction failures.
- [ ] **Step 3: Implement touch/mouse cell selection** using camera projection and grid conversion. Keep UI hit testing separate from board handling.
- [ ] **Step 4: Add placement preview states** for valid, invalid, occupied, and unaffordable cells, with a concise rejection reason in the message area.
- [ ] **Step 5: Run gameplay tests** and require no currency or occupancy mutation for rejected placements.
- [ ] **Step 6: Commit** as `feat: add validated touch-first tower placement`.

### Task 7: Finite Playable Match State

**Files:**
- Modify: `scripts/game.gd`
- Modify: `tests/gameplay_smoke.gd`

**Interfaces:**
- Add explicit match states: `BUILD_PHASE`, `WAVE_ACTIVE`, `VICTORY`, `DEFEAT`.
- Add `_set_match_state(next_state: int) -> void` and `_finish_match(victory: bool) -> void`.
- Initial vertical slice uses five authored waves, with the wave composition defined in one data table and victory after wave five is cleared. Defeat occurs when lives reach zero.

- [ ] **Step 1: Add failing tests** named `test_match_starts_in_build_phase`, `test_wave_start_enters_wave_active`, `test_clearing_fifth_wave_triggers_victory`, `test_zero_lives_triggers_defeat`, and `test_match_end_disables_further_placement_and_wave_start`.
- [ ] **Step 2: Run tests** and confirm failure.
- [ ] **Step 3: Implement finite five-wave match state** and clear victory/defeat presentation. Retain pause/restart behavior.
- [ ] **Step 4: Run gameplay tests** and require all match state transitions and existing tower combat tests to pass.
- [ ] **Step 5: Commit** as `feat: add complete five-wave match loop`.

### Task 8: Regression Test and CI Workflow Coverage

**Files:**
- Modify: `tests/gameplay_smoke.gd`
- Modify: `.github/workflows/godot-ci.yml`
- Modify: `.github/workflows/android-debug.yml`

- [ ] **Step 1: Run all local headless tests** and capture current failures before changing workflow configuration.
- [ ] **Step 2: Update CI triggers** so pushes to `verdant-bastion-overhaul` run Godot validation and the Android debug workflow can be manually dispatched or run on that branch. Keep the existing workflow's original branches where useful; do not redirect production.
- [ ] **Step 3: Add explicit CI steps** for grid, route, placement, and gameplay SceneTree scripts using the same Godot 4.7.2 executable.
- [ ] **Step 4: Run workflow YAML validation** and inspect the diff for accidental permissions or branch-scope expansion.
- [ ] **Step 5: Commit** as `ci: validate route-building overhaul branch`.

### Task 9: Android Debug Build and Delivery Evidence

**Files:**
- No source files unless a build defect is found; any defect fix becomes a separate reviewed commit.

- [ ] **Step 1: Trigger the Android ARM64 debug workflow** on `verdant-bastion-overhaul`.
- [ ] **Step 2: Verify the workflow completed successfully** and that the APK artifact exists and is non-empty.
- [ ] **Step 3: Record the workflow run URL, artifact name, commit SHA, and APK SHA-256** in the final report.
- [ ] **Step 4: If a build or test fails, stop and diagnose it**; do not report success or continue past a failed gate.

---

## Completion Criteria

- A player can build defenses on a grid and meaningfully alter enemy routes.
- At least two entries and two exits are represented, and every entry remains connected to an exit after every accepted placement.
- Invalid, occupied, blocked, out-of-bounds, and unaffordable placements do not mutate the grid or economy.
- Enemies follow computed routes and can be safely rerouted without being trapped.
- The battlefield is presented with a fixed elevated isometric camera and clear mobile-scale route/build cues.
- Touch and mouse placement work without HUD taps leaking into the board.
- The five-wave match can reach victory or defeat.
- Existing combat, tower upgrade/sell, and reward behavior has regression coverage.
- All headless tests and Godot import checks pass on the overhaul branch.
- Android ARM64 debug APK build succeeds; actual-device compatibility remains pending until device testing.
- `main` remains unchanged and no production merge occurs without explicit approval.

## Follow-on Plans (Not Included in This Slice)

After this slice is reviewed and accepted, create separate implementation plans for:
1. Combat depth: five distinct tower roles, five enemy roles, armor/shields/status effects, targeting policies, and combat balancing.
2. Presentation: original 3D models, animation, VFX/SFX, premium HUD refinement, biome art, and accessibility polish.
3. Progression: tower upgrade branches, campaign/map unlocks, profile persistence, save migration, tactical abilities, and release readiness.
