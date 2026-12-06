# Execution ledger — plan: docs/superpowers/plans/2026-12-06-verdant-bastion-route-building-vertical-slice.md

Base commit: 8ba18165c8d801894af3ece455f4b5da038fde32
Execution mode: Native
Target branch: verdant-bastion-overhaul
Protected branches: main, godot-3d-foundation

Ruling: The provided runtime cannot resolve GitHub for a local clone and has no Godot executable; use the repository's Godot 4.7.2 GitHub Actions workflow as the execution environment and verification source — this preserves the required engine version and yields recorded CI evidence; cost if wrong: workflow behavior may differ from a local worktree, so inspect every job log and avoid device/performance claims.

Ruling: Enable the Godot CI workflow on the approved overhaul branch and add each task's smoke test to CI as soon as it is introduced, rather than waiting until Task 8 — this is necessary to observe RED→GREEN without a local Godot runtime; cost if wrong: CI configuration lands earlier than the plan's intended Task 8, but will be revisited and completed in Task 8.

Pre-flight: Task 1 produces the BattlefieldGrid API consumed by Task 2 RouteFinder and Task 3 PlacementService; Task 2 consumes Task 1's contains/is_walkable interface, and Task 3 consumes both grid occupancy and Task 2 path search. The planned interfaces align. Task 4 consumes the finalized grid, route finder, and placement validator. Tasks 5–7 consume the integrated controller and grid; Task 8 consumes all four smoke-test scripts. No interface conflict identified.

## Task progress

Task 1: RED test authored in tests/battlefield_grid_smoke.gd. Awaiting CI execution after enabling the branch trigger and test step.

Task 1: complete (commits 7b4269c..7b4269c, tests: GitHub Actions run 47598297586 / Godot 4.7.2 import + scene smoke + battlefield grid smoke + gameplay regression → PASS). RED evidence: run 47598254422 failed at the new grid smoke step because res://scripts/battlefield_grid.gd did not yet exist; expected missing-implementation failure. GREEN evidence: run 47598297586 printed BATTLEFIELD_GRID_SMOKE_TEST: PASS and GAMEPLAY_SMOKE_TEST: PASS. Implementation commit: 7b4269c9e7ab77d8066fe5d8cb8edd5afb88b3ae.

Task 2: complete (commits 5cb9def..5cb9def, tests: GitHub Actions run 47598417240 / Godot 4.7.2 import + scene + grid + route + gameplay → all smoke tests PASS). RED evidence: run 47598374514 failed at the route smoke step because res://scripts/route_finder.gd did not yet exist. GREEN evidence: run 47598417240 printed ROUTE_FINDER_SMOKE_TEST: PASS, BATTLEFIELD_GRID_SMOKE_TEST: PASS, and GAMEPLAY_SMOKE_TEST: PASS. Implementation commit: 5cb9defec94e43c5eee03d518bc2ef74ceada4f8.

Task 3: complete (commits 87808ba..3b3f10f, tests: GitHub Actions run 47598675663 / Godot 4.7.2 import + scene + grid + route + placement + gameplay → all smoke tests PASS). RED evidence: run 47598531933 first exposed a test type-inference issue, corrected in 4904b25; run 47598637632 then demonstrated the implementation defect (only one route returned after an earlier entry failed). GREEN evidence: run 47598675663 printed PLACEMENT_SERVICE_SMOKE_TEST: PASS, BATTLEFIELD_GRID_SMOKE_TEST: PASS, ROUTE_FINDER_SMOKE_TEST: PASS, and GAMEPLAY_SMOKE_TEST: PASS. Placement implementation: 87808ba3def5d35ef8f25c91989607b759be25a5; follow-up correctness fix: 3b3f10f4109992f086db7d63a88b2b04a919392c.

Task 4: Ruling: Keep active route cells buildable; reserve only spawn/exit cells and static obstacles — the design spec makes route-shaping the core player decision, so making every route cell non-buildable would prevent the player from blocking and rerouting the current path. PlacementService still rejects any placement that disconnects an entry, and enemies are repathed from their current cell. Cost if wrong: a player can place directly on an active lane, but that is intentional route-building behavior and is guarded by route-preservation checks.

Task 4: complete (implementation commits 232d2b4..800bfdd; supporting buildability/test commits 24c91a9, b3904ae, c2e14eb, 39f4a69, 5c6350a; CI trigger/timeout commits 10c181f and earlier). Godot Actions run 47599532506 passed import, scene, grid, route, placement, and gameplay smoke tests. Gameplay output: BATTLEFIELD_GRID_SMOKE_TEST: PASS; ROUTE_FINDER_SMOKE_TEST: PASS; PLACEMENT_SERVICE_SMOKE_TEST: PASS; GAMEPLAY_SMOKE_TEST: PASS. Added two authored entries/two exits, grid-computed BFS routes, enemy path distance and route-version state, safe repathing after placement, blocked-current-cell departure handling, and tower sell/unblock route refresh. Existing tower combat damage remains verified. Root cause during migration: an obsolete _position_on_path helper still referenced the removed PATH_POINTS constant, preventing game.gd from parsing; removed that stale helper, then reran and passed the complete CI suite. Diagnostic prints were removed and the workflow gameplay timeout restored to 120 seconds.
