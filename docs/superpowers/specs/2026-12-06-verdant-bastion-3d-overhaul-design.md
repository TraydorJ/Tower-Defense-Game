# Verdant Bastion — 3D Tower-Defense Overhaul Design

**Status:** Draft for user approval  
**Date:** 2026-12-06  
**Target branch:** `verdant-bastion-overhaul`  
**Engine:** Godot 4.7.2, GDScript, Compatibility renderer

## 1. Intent

Transform the existing Godot foundation into a premium-feeling, original, mobile-first 3D tower-defense game. The player is a frontier commander who shapes defensive routes, chooses tower combinations, responds to enemy counters, and protects objectives through increasingly demanding waves.

The intended quality bar is the clarity, strategic depth, atmosphere, and satisfying feedback associated with polished commercial tower-defense games such as Fieldrunners 2. This is a quality reference only: all maps, models, silhouettes, names, UI, effects, audio, writing, and progression must be original or appropriately licensed.

The primary play target is Android phones. Desktop remains useful for authoring and automated testing.

## 2. Goals

- Deliver an attractive, readable 3D battlefield with a slightly elevated isometric camera.
- Make route shaping and tower placement the central strategic decision.
- Make each tower and enemy archetype tactically distinct and understandable at phone scale.
- Deliver responsive touch-first controls with mouse parity for development.
- Build a reliable playable match loop: build, launch waves, fight, earn, adapt, win or lose.
- Establish modular, data-driven Godot architecture without premature framework complexity.
- Preserve headless regression tests and Android ARM64 debug APK generation.
- Measure performance and verify interactions on real Android hardware when available.

## 3. Non-goals and anti-goals

- Do not modify or merge into `main`; do not change production without explicit approval.
- Do not replace the project with a new scaffold or discard the Godot 4.7.2 foundation.
- Do not copy Fieldrunners 2 assets, maps, names, UI, sounds, or distinctive expression.
- Do not add paid services, proprietary assets, or new external dependencies without approval.
- Do not prioritize visual spectacle over path readability, touch accuracy, frame stability, or strategic clarity.
- Do not claim device compatibility, balance, or performance without appropriate evidence.
- Do not add progression grind or monetization systems as a substitute for satisfying core gameplay.

## 4. Existing project context and constraints

The target branch already contains a Godot 4.7.2 project configured for the Compatibility renderer, an Android ARM64 export workflow, and smoke-test foundations. The existing design brief defines an open-path / maze-building tower-defense loop and a proposed first playable slice.

The current project is a gameplay and presentation overhaul, not a new project scaffold. The existing all-in-one `scripts/game.gd` should be decomposed incrementally into focused scenes, scripts, and data resources as features are introduced. Preserve the known-good `godot-3d-foundation` branch and keep all work isolated on `verdant-bastion-overhaul`.

Technical constraints:
- Godot 4.7.2 and typed GDScript.
- Compatibility renderer for Android reach and predictable mobile rendering.
- Android ARM64 as the first delivery target; desktop editor and headless tests remain supported.
- Landscape-first battlefield framing, safe-area-aware HUD, large touch targets.
- No additional external dependency unless separately reviewed and approved.

## 5. Approaches considered

### A. Fully top-down 3D

A near-vertical camera makes grid cells, route previews, placement boundaries, and enemy movement maximally legible. It is comparatively easy to keep the battlefield visible on small screens, but it gives terrain, structures, and combat less depth and visual personality.

### B. Elevated isometric 3D — selected

A fixed, slightly elevated isometric camera presents the battlefield as a miniature diorama while keeping lanes, towers, and enemies visible. It provides a stronger sense of world, height, and combat spectacle than a fully top-down view. The trade-off is more careful camera framing, occlusion management, and touch-to-world selection. The design must keep gameplay information readable and must not let decorative terrain obscure routes or targets.

### C. 2D or 2.5D presentation

A 2D battlefield with layered art and effects would offer lower rendering cost and simpler interaction. However, it moves away from the selected Godot 3D foundation and the requested 3D visual overhaul, so it is not the preferred direction.

**Decision:** Proceed with Godot 3D and an elevated isometric camera. Use a fixed gameplay camera for the initial release slice; camera rotation or free camera controls are not required. Any camera zoom must preserve UI and route readability.

## 6. Player experience and core loop

1. The player reads the battlefield, entry points, exits, objective health, and upcoming wave preview.
2. The player places towers on valid build cells. Placement previews show cost, attack range, and whether the placement changes or blocks enemy routes.
3. The player launches or accelerates the wave.
4. Enemies follow valid routes while towers acquire targets and deliver role-specific attacks and status effects.
5. The player earns resources for defeating enemies and managing leaks; the HUD communicates rewards and threats clearly.
6. Between waves, the player upgrades, sells, or repositions their defense within the game's rules.
7. The match ends in victory or defeat, with a concise results summary and a clear next action.

The first vertical slice should focus on the match loop and route-building. Persistent campaign progression and tactical abilities follow only after the core loop is reliable.

## 7. Battlefield, camera, and visual direction

### Camera

- Fixed elevated isometric camera, angled to show the board as a readable miniature diorama.
- Landscape-first composition with the active play area centered and enough reserved screen space for HUD and tower controls.
- Use camera framing and zoom bounds designed for common phone aspect ratios.
- Prevent towers, trees, cliffs, particles, and other decorative elements from hiding enemy paths or selection feedback.
- Use clear height separation and subtle ground shadows to distinguish towers, enemies, terrain, and buildable cells.

### Environment and maps

- Stylized original 3D environments with coherent materials, lighting, and color hierarchy.
- Terrain may include elevation, water, vegetation, rocks, structures, and ambient effects, but decorative detail must not compete with route readability.
- Distinct original biomes and map layouts should create different tactical problems rather than merely recoloring the same board.
- Use a grid or similarly deterministic placement/navigation representation beneath the rendered terrain.

### Visual hierarchy

1. Enemies on active routes and objective threats.
2. Placement preview, selected tower, attack range, and route feedback.
3. Tower firing and impact effects.
4. Terrain landmarks and ambient atmosphere.

Use restrained screen shake and optional reduced-effects settings. Avoid excessive flashes, persistent clutter, and small unreadable text.

## 8. Gameplay systems

### Route shaping and placement

- Towers and designated buildable structures influence enemy navigation.
- Before placement, show cost, footprint, attack range, and route impact.
- Reject a placement if it removes every valid route from an active or future spawn to a valid exit.
- Path validation must consider every relevant entry/exit pairing and update deterministically after placement or removal.
- Route previews must be understandable on touch screens.
- No placement may trap enemies or create a state with no legal route.

### Initial tower roster

The first playable combat slice should include five original roles:

1. Rapid single-target: reliable sustained damage against ordinary enemies.
2. Splash artillery: slower attacks with area damage against clustered groups.
3. Slowing control: reduces movement or applies another readable control effect.
4. Chain-energy: jumps between multiple targets with bounded chaining.
5. Long-range precision: high-value shots against priority targets.

Each tower needs a distinct silhouette, attack cadence, range profile, targeting behavior, projectile/attack presentation, and upgrade choices. Avoid one universally dominant tower.

### Initial enemy roster

The first playable slice should include:

1. Basic: baseline movement and durability.
2. Runner: fast, low durability, tests coverage.
3. Armored brute: durable and resistant to selected damage.
4. Shielded support: protects nearby enemies or provides a shield layer.
5. Flying raider: follows a clearly communicated route rule and tests anti-air coverage.

An elite or boss encounter may be added after the core wave and combat loop is stable. Enemy counters must be communicated through readable silhouettes, animation, and concise UI cues.

### Waves, rewards, and match state

- Data-driven wave definitions with authored compositions and spawn pacing.
- Clear wave-start, active-wave, wave-clear, victory, and defeat states.
- Deterministic rewards and leak penalties with visible accounting.
- Speed controls and pause/resume behavior suitable for touch.
- Difficulty should scale through composition and pressure, not only inflated health.

### Upgrades and tactical abilities

- Tower upgrades should create meaningful branch choices, not only linear stat inflation.
- Selling/refund rules must be explicit and displayed before confirmation.
- Tactical abilities are deferred until tower placement, enemy movement, combat, and wave pacing are stable.
- Persistent profile/campaign progression is deferred until match results and save behavior are reliable.

## 9. Mobile UI and controls

- Landscape-first HUD with safe-area-aware layout.
- Large touch targets and clear separation between battlefield gestures and HUD controls.
- Tap a build slot, then tap a valid cell; support cancel/back without losing state.
- Selected tower panel shows name, role, level, next upgrade options, sell value, and targeting policy.
- Route, range, and placement overlays must remain legible over all planned biomes.
- Provide pause, resume, wave start, speed controls, and clear objective status.
- Mouse parity is required for editor and desktop testing.
- Accessibility settings should include reduced screen shake and reduced flashing/particle intensity.

## 10. Architecture direction

Evolve the existing prototype incrementally into focused components and data resources:

- Battlefield grid, terrain, camera, and route/pathfinding.
- Placement validation, build economy, and placement previews.
- Tower definitions, tower instances, targeting, projectiles, and status effects.
- Enemy definitions, movement, health, armor, shields, and damage resolution.
- Wave definitions and wave director.
- Match state, rewards, victory/defeat, and progression/save data.
- HUD, selection panel, overlays, touch input, and accessibility settings.

Prefer typed GDScript, small explicit interfaces, deterministic simulation rules, and data-driven definitions. Keep rendering and presentation separate from core rules where practical so pathfinding, placement, damage, rewards, and wave logic can be tested headlessly.

Do not rewrite all existing code in one pass. Preserve working behavior while establishing seams and migrating one system at a time.

## 11. Delivery phases and acceptance gates

### Phase 0 — baseline and design
- Confirm branch head, scene/script ownership, current gameplay behavior, project settings, tests, and latest CI.
- Record baseline constraints and preserve current workflows.
- Approve the design and implementation plan before gameplay implementation.

### Phase 1 — route-building vertical slice
- A playable isometric battlefield with deterministic grid navigation.
- Touch and mouse placement, removal, and route preview.
- Invalid placements are rejected if they block every valid path.
- Tests cover reachability, placement rejection, and route recalculation.
- A match can progress from wave start to victory/defeat.

### Phase 2 — combat depth
- Five tower roles and five enemy roles behave distinctly.
- Targeting, armor, shields, status effects, and rewards work as specified.
- Tests cover target selection, damage calculations, status duration, and reward accounting.

### Phase 3 — content and presentation
- Additional original maps/biomes and authored wave sets.
- Elite/boss encounters after core combat is stable.
- Original models, animation, VFX, SFX, and refined HUD.
- Performance profiling on representative Android hardware.

### Phase 4 — progression and release readiness
- Upgrade branches, persistent unlocks, campaign flow, save migration, and settings.
- Device testing, accessibility, memory/performance review, APK/AAB validation, and release checklist.
- No production merge or release without explicit user approval.

## 12. Verification and quality gates

For every gameplay change:
- Run Godot import validation.
- Run headless scene/gameplay smoke tests and relevant regression tests.
- Review logs for script errors, missing resources, and warnings.
- Build an Android ARM64 debug APK at meaningful vertical-slice milestones.
- Verify GitHub Actions results and artifact availability.
- Test actual touch interactions on a real Android device when available; headless and emulator checks are not substitutes for device testing.
- Report exact commit SHA, CI run, APK artifact, and SHA-256 when available.

Do not claim performance, balance, or device compatibility without evidence. Do not merge to `main` or publish a release without explicit approval.

## 13. Asset provenance and external resources

All new assets must be original, public-domain, or used under a license compatible with the intended distribution. Record provenance and license for externally sourced assets. Review third-party code, plugins, forks, and dependencies for Godot 4.7.2 compatibility, maintenance status, security, license, and Android suitability before integration. Prefer built-in Godot capabilities and existing repository workflows where practical. Do not integrate a resource merely because it is available.

## 14. Decisions left to implementation

The builder may decide exact grid dimensions, camera transform values, material parameters, scene boundaries, script naming, data serialization format, tower/enemy numerical balance, and initial map layout, provided the decisions satisfy the goals and acceptance gates above. Tune values through playtesting rather than presenting unverified numbers as balanced.
