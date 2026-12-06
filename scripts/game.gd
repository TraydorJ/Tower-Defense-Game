extends Node3D

const STARTING_GOLD := 260
const STARTING_LIVES := 20
const MAX_WAVES := 5
enum MatchState { BUILD_PHASE, WAVE_ACTIVE, VICTORY, DEFEAT }
const WAVE_CONFIG := [
	{"grunts": 9, "runners": 0, "brutes": 0, "interval": 0.92, "reward": 53},
	{"grunts": 8, "runners": 3, "brutes": 0, "interval": 0.88, "reward": 61},
	{"grunts": 8, "runners": 3, "brutes": 2, "interval": 0.84, "reward": 69},
	{"grunts": 8, "runners": 5, "brutes": 2, "interval": 0.80, "reward": 77},
	{"grunts": 8, "runners": 6, "brutes": 3, "interval": 0.76, "reward": 85}
]
const TOWER_DATA := {
	"Archer": {"cost": 80, "range": 4.6, "damage": 12.0, "rate": 0.72, "color": Color("#7ed957")},
	"Cannon": {"cost": 125, "range": 3.7, "damage": 34.0, "rate": 1.45, "color": Color("#ff9f43")},
	"Frost": {"cost": 145, "range": 4.1, "damage": 7.0, "rate": 0.95, "color": Color("#61d8ff")}
}
var gold := STARTING_GOLD
var lives := STARTING_LIVES
var wave := 0
var match_state: MatchState = MatchState.BUILD_PHASE
var selected_type := "Archer"
var selected_tower: Dictionary = {}
var towers: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var grid: BattlefieldGrid
var route_finder: RouteFinder
var placement_service: PlacementService
var entry_cells: Array[Vector2i] = []
var exit_cells: Array[Vector2i] = []
var route_version := 0
var path_lengths: Array[float] = []
var buildable_overlay: MultiMeshInstance3D
var blocked_overlay: MultiMeshInstance3D
var route_visuals: Array[MeshInstance3D] = []
var entry_markers: Array[MeshInstance3D] = []
var exit_markers: Array[MeshInstance3D] = []
var hud_hit_regions: Array[Control] = []
var preview_node: MeshInstance3D
var preview_cell := Vector2i(-1, -1)
var preview_state := "none"
var preview_reason := ""
var total_path_length := 0.0
var wave_active := false
var spawn_remaining := 0
var spawn_timer := 0.0
var game_over := false
var hud_label: Label
var message_label: Label
var wave_button: Button
var pause_button: Button
var restart_button: Button
var upgrade_button: Button
var sell_button: Button
var tower_buttons: Dictionary = {}
var selection_ring: MeshInstance3D
var wave_spawned := 0

func _ready() -> void:
	_build_battlefield()
	_build_camera()
	_build_selection_ring()
	_build_ui()
	_update_hud()
	_show_message("Choose a tower, then tap an open grid cell.")

func _build_battlefield() -> void:
	_configure_battlefield()
	_build_world()
	_build_path()
	_build_grid_visuals()

func _process(delta: float) -> void:
	if game_over:
		return
	_update_wave_spawning(delta)
	_update_enemies(delta)
	_update_towers(delta)
	_update_projectiles(delta)
	_update_hud()

func _build_world() -> void:
	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
	key_light.light_energy = 1.35
	key_light.shadow_enabled = true
	add_child(key_light)

	var ground := MeshInstance3D.new()
	var ground_mesh := BoxMesh.new()
	ground_mesh.size = Vector3(24.0, 0.45, 16.0)
	ground.mesh = ground_mesh
	ground.position = Vector3(0.0, -0.28, 0.0)
	ground.material_override = _material(Color("#477c53"))
	add_child(ground)

	var underlay := MeshInstance3D.new()
	var underlay_mesh := BoxMesh.new()
	underlay_mesh.size = Vector3(25.0, 0.5, 17.0)
	underlay.mesh = underlay_mesh
	underlay.position = Vector3(0.0, -0.58, 0.0)
	underlay.material_override = _material(Color("#293f3d"))
	add_child(underlay)

	for x in range(-11, 12, 2):
		for z in range(-7, 8, 2):
			var tuft := MeshInstance3D.new()
			var tuft_mesh := SphereMesh.new()
			tuft_mesh.radius = 0.07
			tuft_mesh.height = 0.12
			tuft.mesh = tuft_mesh
			tuft.position = Vector3(float(x) + randf_range(-0.35, 0.35), 0.02, float(z) + randf_range(-0.35, 0.35))
			tuft.material_override = _material(Color("#75a85d"))
			add_child(tuft)

func _configure_battlefield() -> void:
	grid = BattlefieldGrid.new()
	grid.configure(Vector2i(24, 16), 1.0, Vector3(-12.0, 0.0, -8.0))
	route_finder = RouteFinder.new()
	placement_service = PlacementService.new()
	entry_cells = [Vector2i(0, 2), Vector2i(0, 13)]
	exit_cells = [Vector2i(23, 2), Vector2i(23, 13)]
	for entry in entry_cells:
		grid.set_buildable(entry, false)
	for exit_cell in exit_cells:
		grid.set_buildable(exit_cell, false)

	# Authored islands shape the two initial lanes without disconnecting either entry.
	for y in range(6):
		grid.set_blocked(Vector2i(11, y), true)
	for y in range(10, 16):
		grid.set_blocked(Vector2i(15, y), true)

func _build_path() -> void:
	path_lengths.clear()
	total_path_length = 0.0
	var first_path: Array[Vector2i] = route_finder.find_path(grid, entry_cells[0], exit_cells)
	total_path_length = _route_length(first_path)
	for i in range(first_path.size() - 1):
		path_lengths.append(1.0)
	_refresh_route_visuals()

func _refresh_route_visuals() -> void:
	for visual in route_visuals:
		if is_instance_valid(visual):
			visual.queue_free()
	route_visuals.clear()
	for entry in entry_cells:
		var path: Array[Vector2i] = route_finder.find_path(grid, entry, exit_cells)
		for cell in path:
			var tile := MeshInstance3D.new()
			var tile_mesh := BoxMesh.new()
			tile_mesh.size = Vector3(0.98, 0.14, 0.98)
			tile.mesh = tile_mesh
			tile.position = grid.cell_to_world(cell) + Vector3.UP * 0.12
			tile.material_override = _material(Color("#c6a878"))
			add_child(tile)
			route_visuals.append(tile)

func _build_grid_visuals() -> void:
	_refresh_grid_visuals()
	for marker in entry_markers:
		if is_instance_valid(marker):
			marker.queue_free()
	for marker in exit_markers:
		if is_instance_valid(marker):
			marker.queue_free()
	entry_markers.clear()
	exit_markers.clear()

	for cell in entry_cells:
		var marker := MeshInstance3D.new()
		var marker_mesh := CylinderMesh.new()
		marker_mesh.top_radius = 0.38
		marker_mesh.bottom_radius = 0.46
		marker_mesh.height = 0.12
		marker.mesh = marker_mesh
		marker.position = grid.cell_to_world(cell) + Vector3.UP * 0.18
		marker.material_override = _material(Color("#58c7e8"))
		add_child(marker)
		entry_markers.append(marker)

	for cell in exit_cells:
		var marker := MeshInstance3D.new()
		var marker_mesh := TorusMesh.new()
		marker_mesh.inner_radius = 0.30
		marker_mesh.outer_radius = 0.42
		marker.mesh = marker_mesh
		marker.position = grid.cell_to_world(cell) + Vector3.UP * 0.20
		marker.material_override = _material(Color("#f0c76a"))
		add_child(marker)
		exit_markers.append(marker)

func _refresh_grid_visuals() -> void:
	if is_instance_valid(buildable_overlay):
		buildable_overlay.queue_free()
	if is_instance_valid(blocked_overlay):
		blocked_overlay.queue_free()
	var buildable_cells: Array[Vector2i] = []
	var blocked_cells: Array[Vector2i] = []
	for x in range(grid.board_size.x):
		for y in range(grid.board_size.y):
			var cell := Vector2i(x, y)
			if grid.is_buildable(cell):
				buildable_cells.append(cell)
			elif not grid.is_walkable(cell):
				blocked_cells.append(cell)
	buildable_overlay = _make_cell_overlay(buildable_cells, Vector3(0.94, 0.035, 0.94), Color("#668b5c"), 0.025)
	blocked_overlay = _make_cell_overlay(blocked_cells, Vector3(0.92, 0.10, 0.92), Color("#46534d"), 0.07)

func _make_cell_overlay(cells: Array[Vector2i], mesh_size: Vector3, tint: Color, height: float) -> MultiMeshInstance3D:
	var cell_mesh := BoxMesh.new()
	cell_mesh.size = mesh_size
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = cell_mesh
	instances.instance_count = cells.size()
	for i in range(cells.size()):
		var position := grid.cell_to_world(cells[i]) + Vector3.UP * height
		instances.set_instance_transform(i, Transform3D(Basis.IDENTITY, position))
	var overlay := MultiMeshInstance3D.new()
	overlay.multimesh = instances
	overlay.material_override = _material(tint)
	add_child(overlay)
	return overlay

func _build_selection_ring() -> void:
	selection_ring = MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.94
	ring_mesh.outer_radius = 1.0
	selection_ring.mesh = ring_mesh
	selection_ring.position.y = 0.055
	selection_ring.material_override = _material(Color("#fff0a6"))
	selection_ring.visible = false
	add_child(selection_ring)

func _refresh_selection_ring() -> void:
	if not is_instance_valid(selection_ring):
		return
	if selected_tower.is_empty() or not is_instance_valid(selected_tower.get("node")):
		selection_ring.visible = false
		return
	selection_ring.visible = true
	var tower_node: Node3D = selected_tower["node"]
	selection_ring.position = Vector3(tower_node.global_position.x, 0.055, tower_node.global_position.z)
	var tower_range: float = float(selected_tower["range"])
	var ring_mesh := selection_ring.mesh as TorusMesh
	ring_mesh.inner_radius = maxf(0.1, tower_range - 0.07)
	ring_mesh.outer_radius = tower_range

func _build_camera() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	add_child(camera)
	_update_camera_framing()

	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b9d6c5")
	env.ambient_light_energy = 0.8
	environment.environment = env
	add_child(environment)

func _update_camera_framing() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 24.0
	camera.position = Vector3(20.0, 26.0, 20.0)
	camera.look_at(Vector3.ZERO, Vector3.UP)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	layer.add_child(root)

	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 14
	top.offset_top = 12
	top.offset_right = -14
	top.offset_bottom = 72
	top.add_theme_stylebox_override("panel", _panel_style(Color("#172c2b"), 0.92))
	top.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(top)
	hud_hit_regions.append(top)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 22)
	top.add_child(top_row)
	hud_label = Label.new()
	hud_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_label.add_theme_font_size_override("font_size", 20)
	hud_label.add_theme_color_override("font_color", Color("#f4f2dc"))
	top_row.add_child(hud_label)
	pause_button = _make_button("Ⅱ", Color("#48615b"))
	pause_button.pressed.connect(_toggle_pause)
	top_row.add_child(pause_button)
	restart_button = _make_button("RESTART", Color("#e2a94b"))
	restart_button.visible = false
	restart_button.pressed.connect(_restart_game)
	top_row.add_child(restart_button)

	var bottom := PanelContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 14
	bottom.offset_top = -118
	bottom.offset_right = -14
	bottom.offset_bottom = -12
	bottom.add_theme_stylebox_override("panel", _panel_style(Color("#172c2b"), 0.96))
	bottom.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(bottom)
	hud_hit_regions.append(bottom)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	bottom.add_child(column)
	var tower_row := HBoxContainer.new()
	tower_row.add_theme_constant_override("separation", 8)
	column.add_child(tower_row)
	for tower_name in TOWER_DATA.keys():
		var data: Dictionary = TOWER_DATA[tower_name]
		var button := _make_button("%s  %d" % [tower_name, data["cost"]], data["color"])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select_tower_type.bind(tower_name))
		tower_row.add_child(button)
		tower_buttons[tower_name] = button

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	column.add_child(action_row)
	message_label = Label.new()
	message_label.text = "Build your defense"
	message_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message_label.add_theme_color_override("font_color", Color("#e9e7d2"))
	action_row.add_child(message_label)
	upgrade_button = _make_button("UPGRADE", Color("#4d8d75"))
	upgrade_button.pressed.connect(_upgrade_selected)
	action_row.add_child(upgrade_button)
	sell_button = _make_button("SELL", Color("#8c6554"))
	sell_button.pressed.connect(_sell_selected)
	action_row.add_child(sell_button)
	wave_button = _make_button("START WAVE  ▶", Color("#e2a94b"))
	wave_button.pressed.connect(_start_wave)
	action_row.add_child(wave_button)

func _make_button(caption: String, color: Color) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(0, 42)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", Color("#172522"))
	button.add_theme_stylebox_override("normal", _panel_style(color, 1.0))
	button.add_theme_stylebox_override("hover", _panel_style(color.lightened(0.12), 1.0))
	button.add_theme_stylebox_override("pressed", _panel_style(color.darkened(0.15), 1.0))
	return button

func _panel_style(color: Color, alpha: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color.r, color.g, color.b, alpha)
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	return material

func _select_tower_type(tower_name: String) -> void:
	if game_over:
		return
	_cancel_placement()
	selected_type = tower_name
	selected_tower = {}
	_refresh_selection_ring()
	_show_message("Selected %s — tap an empty grid cell." % tower_name)
	_update_hud()

func _unhandled_input(event: InputEvent) -> void:
	if game_over:
		return
	var pressed := false
	var screen_position := Vector2.ZERO
	if event is InputEventScreenTouch and event.pressed:
		pressed = true
		screen_position = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = true
		screen_position = event.position
	if not pressed or _is_pointer_over_hud(screen_position):
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	if absf(direction.y) < 0.0001:
		return
	var distance := -origin.y / direction.y
	if distance < 0.0:
		return
	var world_position := origin + direction * distance
	_handle_board_tap(world_position)

func _is_pointer_over_hud(screen_position: Vector2) -> bool:
	for region in hud_hit_regions:
		if is_instance_valid(region) and region.visible and region.get_global_rect().has_point(screen_position):
			return true
	return false

func _handle_board_tap(position: Vector3) -> void:
	_handle_cell_tap(grid.world_to_cell(position))

func _handle_cell_tap(cell: Vector2i) -> void:
	if game_over:
		return
	if not grid.contains(cell):
		_cancel_placement()
		_show_message("Choose a cell inside the battlefield.")
		return
	var existing_tower := _tower_at_cell(cell)
	if not existing_tower.is_empty():
		_cancel_placement()
		selected_tower = existing_tower
		_refresh_selection_ring()
		_show_message("%s tower — level %d" % [selected_tower["type"], selected_tower["level"]])
		_update_hud()
		return

	_show_placement_preview(cell)
	if preview_state != "valid":
		_show_message("Cannot build here: %s." % preview_reason.replace("_", " "))
		return
	if _place_tower_at_cell(cell):
		_cancel_placement()

func _tower_at_cell(cell: Vector2i) -> Dictionary:
	for tower in towers:
		if tower["cell"] == cell:
			return tower
	return {}

func _show_placement_preview(cell: Vector2i) -> void:
	preview_cell = cell
	var data: Dictionary = TOWER_DATA[selected_type]
	var validation: Dictionary = placement_service.can_place(grid, cell, entry_cells, exit_cells, gold, int(data["cost"]))
	preview_reason = String(validation["reason"])
	if bool(validation["valid"]):
		preview_state = "valid"
	elif preview_reason == "insufficient_gold":
		preview_state = "unaffordable"
	elif preview_reason == "occupied":
		preview_state = "occupied"
	else:
		preview_state = "invalid"

	if preview_node == null or not is_instance_valid(preview_node):
		preview_node = MeshInstance3D.new()
		var preview_mesh := BoxMesh.new()
		preview_mesh.size = Vector3(0.94, 0.055, 0.94)
		preview_node.mesh = preview_mesh
		preview_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(preview_node)
	preview_node.position = grid.cell_to_world(cell) + Vector3.UP * 0.19
	preview_node.material_override = _material({
		"valid": Color("#8bd66e"),
		"unaffordable": Color("#e8a04a"),
		"occupied": Color("#d75c54"),
		"invalid": Color("#c95b58")
	}[preview_state])
	preview_node.visible = true

func _cancel_placement() -> void:
	if is_instance_valid(preview_node):
		preview_node.queue_free()
	preview_node = null
	preview_cell = Vector2i(-1, -1)
	preview_state = "none"
	preview_reason = ""

func _place_tower_at_cell(cell: Vector2i) -> bool:
	if game_over:
		return false
	var data: Dictionary = TOWER_DATA[selected_type]
	var cost: int = int(data["cost"])
	if gold < cost:
		_show_message("Not enough gold for %s." % selected_type)
		return false

	var validation: Dictionary = placement_service.can_place(grid, cell, entry_cells, exit_cells, gold, cost)
	if not bool(validation["valid"]):
		_show_message("Cannot build here: %s." % String(validation["reason"]).replace("_", " "))
		return false
	if not placement_service.apply_placement(grid, cell):
		return false
	if not _refresh_enemy_routes():
		grid.set_blocked(cell, false)
		_refresh_enemy_routes()
		_show_message("Cannot build here: route unavailable.")
		return false

	gold -= cost
	var tower_node := Node3D.new()
	tower_node.position = grid.cell_to_world(cell) + Vector3.UP * 0.22
	add_child(tower_node)

	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.4
	base_mesh.bottom_radius = 0.48
	base_mesh.height = 0.34
	base.mesh = base_mesh
	base.material_override = _material(Color("#6d776e"))
	tower_node.add_child(base)

	var shaft := MeshInstance3D.new()
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = 0.22
	shaft_mesh.bottom_radius = 0.3
	shaft_mesh.height = 0.88
	shaft.mesh = shaft_mesh
	shaft.position.y = 0.57
	shaft.material_override = _material(data["color"].darkened(0.2))
	tower_node.add_child(shaft)

	if selected_type == "Cannon":
		var barrel := MeshInstance3D.new()
		var barrel_mesh := CylinderMesh.new()
		barrel_mesh.top_radius = 0.13
		barrel_mesh.bottom_radius = 0.19
		barrel_mesh.height = 0.92
		barrel.mesh = barrel_mesh
		barrel.position = Vector3(0.0, 1.08, -0.28)
		barrel.rotation.x = PI * 0.5
		barrel.material_override = _material(Color("#394b50"))
		tower_node.add_child(barrel)
		var muzzle := MeshInstance3D.new()
		var muzzle_mesh := TorusMesh.new()
		muzzle_mesh.inner_radius = 0.12
		muzzle_mesh.outer_radius = 0.17
		muzzle.mesh = muzzle_mesh
		muzzle.position = Vector3(0.0, 1.08, -0.72)
		muzzle.rotation.x = PI * 0.5
		muzzle.material_override = _material(Color("#ffcf79"))
		tower_node.add_child(muzzle)
	elif selected_type == "Frost":
		var crystal := MeshInstance3D.new()
		var crystal_mesh := PrismMesh.new()
		crystal_mesh.size = Vector3(0.58, 0.86, 0.58)
		crystal.mesh = crystal_mesh
		crystal.position.y = 1.1
		crystal.rotation.y = PI * 0.25
		crystal.material_override = _material(Color("#b6f0ff"))
		tower_node.add_child(crystal)
	else:
		var crown := MeshInstance3D.new()
		var crown_mesh := SphereMesh.new()
		crown_mesh.radius = 0.34
		crown_mesh.height = 0.58
		crown.mesh = crown_mesh
		crown.position.y = 1.12
		crown.material_override = _material(data["color"])
		tower_node.add_child(crown)

	var trim := MeshInstance3D.new()
	var trim_mesh := TorusMesh.new()
	trim_mesh.inner_radius = 0.29
	trim_mesh.outer_radius = 0.36
	trim.mesh = trim_mesh
	trim.position.y = 0.91
	trim.material_override = _material(data["color"].lightened(0.28))
	tower_node.add_child(trim)

	var tower := {
		"type": selected_type,
		"level": 1,
		"node": tower_node,
		"cell": cell,
		"range": float(data["range"]),
		"damage": float(data["damage"]),
		"rate": float(data["rate"]),
		"cooldown": randf() * 0.25,
		"color": data["color"]
	}
	towers.append(tower)
	selected_tower = tower
	tower_node.scale = Vector3.ONE * 0.72
	var build_tween := create_tween()
	build_tween.tween_property(tower_node, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_refresh_selection_ring()
	_show_message("%s tower built!" % selected_type)
	_update_hud()
	return true

func _upgrade_selected() -> void:
	if game_over or selected_tower.is_empty():
		return
	var cost := 65 * int(selected_tower["level"])
	if gold < cost:
		_show_message("Need %d gold to upgrade." % cost)
		return
	gold -= cost
	selected_tower["level"] = int(selected_tower["level"]) + 1
	selected_tower["damage"] = float(selected_tower["damage"]) * 1.55
	selected_tower["range"] = float(selected_tower["range"]) + 0.45
	_show_message("Tower upgraded to level %d!" % selected_tower["level"])
	_update_hud()

func _sell_selected() -> void:
	if game_over or selected_tower.is_empty():
		return
	var tower: Dictionary = selected_tower
	gold += int(TOWER_DATA[tower["type"]]["cost"] * 0.65)
	if is_instance_valid(tower["node"]):
		tower["node"].queue_free()
	grid.set_blocked(tower["cell"], false)
	towers.erase(tower)
	selected_tower = {}
	_refresh_enemy_routes()
	_refresh_selection_ring()
	_show_message("Tower sold.")
	_update_hud()

func _start_wave() -> void:
	if match_state != MatchState.BUILD_PHASE or wave >= MAX_WAVES:
		return
	wave += 1
	_set_match_state(MatchState.WAVE_ACTIVE)
	var config: Dictionary = WAVE_CONFIG[wave - 1]
	spawn_remaining = int(config["grunts"]) + int(config["runners"]) + int(config["brutes"])
	wave_spawned = 0
	spawn_timer = 0.15
	_show_message("Wave %d incoming!" % wave)
	_update_hud()

func _update_wave_spawning(delta: float) -> void:
	if match_state != MatchState.WAVE_ACTIVE:
		return
	if spawn_remaining > 0:
		spawn_timer -= delta
		if spawn_timer <= 0.0:
			_spawn_enemy(wave_spawned)
			wave_spawned += 1
			spawn_remaining -= 1
			var config: Dictionary = WAVE_CONFIG[wave - 1]
			spawn_timer = float(config["interval"])
	elif enemies.is_empty():
		var config: Dictionary = WAVE_CONFIG[wave - 1]
		var reward: int = int(config["reward"])
		gold += reward
		if wave >= MAX_WAVES:
			_finish_match(true)
		else:
			_set_match_state(MatchState.BUILD_PHASE)
			_show_message("Wave cleared! Supply bonus +%d gold." % reward)
			_update_hud()

func _spawn_enemy(spawn_index: int = -1) -> void:
	var kind := "grunt"
	if wave > 0 and wave <= MAX_WAVES and spawn_index >= 0:
		var config: Dictionary = WAVE_CONFIG[wave - 1]
		var runner_start: int = int(config["grunts"])
		var brute_start: int = runner_start + int(config["runners"])
		if spawn_index >= runner_start and spawn_index < brute_start:
			kind = "runner"
		elif spawn_index >= brute_start:
			kind = "brute"

	var enemy := Node3D.new()
	add_child(enemy)
	var body := MeshInstance3D.new()
	if kind == "brute":
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.78, 0.68, 0.78)
		body.mesh = mesh
		body.material_override = _material(Color("#8d72d9"))
	elif kind == "runner":
		var mesh := CapsuleMesh.new()
		mesh.radius = 0.23
		mesh.height = 0.82
		body.mesh = mesh
		body.rotation.z = PI * 0.5
		body.material_override = _material(Color("#e7b84d"))
	else:
		var mesh := SphereMesh.new()
		mesh.radius = 0.34
		mesh.height = 0.68
		body.mesh = mesh
		body.material_override = _material(Color("#d85c54"))
	enemy.add_child(body)

	var armor_parts := 0
	if kind == "brute":
		for side in [-1.0, 1.0]:
			var plate := MeshInstance3D.new()
			var plate_mesh := BoxMesh.new()
			plate_mesh.size = Vector3(0.22, 0.42, 0.52)
			plate.mesh = plate_mesh
			plate.position = Vector3(side * 0.39, 0.08, 0.0)
			plate.material_override = _material(Color("#594b8c"))
			enemy.add_child(plate)
			armor_parts += 1
		var crest := MeshInstance3D.new()
		var crest_mesh := PrismMesh.new()
		crest_mesh.size = Vector3(0.34, 0.32, 0.32)
		crest.mesh = crest_mesh
		crest.position = Vector3(0.0, 0.47, 0.0)
		crest.material_override = _material(Color("#c5a7ff"))
		enemy.add_child(crest)
		armor_parts += 1

	var eye := MeshInstance3D.new()
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.09
	eye_mesh.height = 0.18
	eye.mesh = eye_mesh
	eye.position = Vector3(0.13, 0.12, -0.22)
	eye.material_override = _material(Color("#fff2c8"))
	enemy.add_child(eye)

	var health_back := MeshInstance3D.new()
	var health_back_mesh := BoxMesh.new()
	health_back_mesh.size = Vector3(0.78, 0.045, 0.12)
	health_back.mesh = health_back_mesh
	health_back.position = Vector3(0.0, 0.57, 0.0)
	health_back.material_override = _material(Color("#402d31"))
	enemy.add_child(health_back)

	var health_fill := MeshInstance3D.new()
	var health_fill_mesh := BoxMesh.new()
	health_fill_mesh.size = Vector3(0.72, 0.055, 0.09)
	health_fill.mesh = health_fill_mesh
	health_fill.position = Vector3(0.0, 0.60, 0.0)
	health_fill.material_override = _material(Color("#80d77a"))
	enemy.add_child(health_fill)

	var entry_index := posmod(spawn_index if spawn_index >= 0 else 0, entry_cells.size())
	var path: Array[Vector2i] = route_finder.find_path(grid, entry_cells[entry_index], exit_cells)
	if path.is_empty():
		enemy.queue_free()
		return
	enemy.position = grid.cell_to_world(path.front()) + Vector3.UP * 0.48
	var health := 42.0 + float(wave) * 12.0
	var speed := 1.8 + float(wave) * 0.045
	if kind == "runner":
		health *= 0.68
		speed *= 1.65
	elif kind == "brute":
		health *= 2.8
		speed *= 0.58
	var route_length := _route_length(path)
	enemies.append({
		"node": enemy,
		"distance": 0.0,
		"path": path,
		"path_distance": 0.0,
		"path_length": route_length,
		"route_version": route_version,
		"current_cell": path.front(),
		"health": health,
		"max_health": health,
		"speed": speed,
		"slow": 0.0,
		"kind": kind,
		"body": body,
		"armor_parts": armor_parts,
		"animation_phase": randf() * TAU,
		"health_fill": health_fill
	})

func _route_length(path: Array[Vector2i]) -> float:
	var length := 0.0
	for i in range(path.size() - 1):
		length += grid.cell_to_world(path[i]).distance_to(grid.cell_to_world(path[i + 1]))
	return length

func _position_on_route(path: Array[Vector2i], distance: float) -> Vector3:
	if path.is_empty():
		return Vector3.ZERO
	var remaining := maxf(0.0, distance)
	for i in range(path.size() - 1):
		var start: Vector3 = grid.cell_to_world(path[i])
		var finish: Vector3 = grid.cell_to_world(path[i + 1])
		var segment_length := start.distance_to(finish)
		if remaining <= segment_length:
			return start.lerp(finish, clampf(remaining / segment_length, 0.0, 1.0))
		remaining -= segment_length
	return grid.cell_to_world(path.back())

func _refresh_enemy_routes() -> bool:
	route_version += 1
	for enemy in enemies:
		if not _repath_enemy(enemy):
			return false
	_refresh_route_visuals()
	_refresh_grid_visuals()
	return true

func _repath_enemy(enemy: Dictionary) -> bool:
	var current_cell: Vector2i = enemy.get("current_cell", grid.world_to_cell(enemy["node"].position))
	var current_cell_was_blocked := not grid.is_walkable(current_cell)
	if current_cell_was_blocked:
		grid.set_blocked(current_cell, false)
	var path: Array[Vector2i] = route_finder.find_path(grid, current_cell, exit_cells)
	if current_cell_was_blocked:
		grid.set_blocked(current_cell, true)
	if path.is_empty():
		return false
	enemy["path"] = path
	enemy["path_distance"] = 0.0
	enemy["distance"] = 0.0
	enemy["path_length"] = _route_length(path)
	enemy["current_cell"] = current_cell
	enemy["route_version"] = route_version
	var enemy_node: Node3D = enemy["node"]
	enemy_node.position = grid.cell_to_world(current_cell) + Vector3.UP * 0.48
	return true



func _update_enemies(delta: float) -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var enemy: Dictionary = enemies[i]
		var movement_factor := 1.0
		if enemy["slow"] > 0.0:
			enemy["slow"] = maxf(0.0, float(enemy["slow"]) - delta)
			movement_factor = 0.55
		var path_distance := float(enemy["path_distance"])
		# Keep the legacy distance alias writable for existing gameplay/debug tooling.
		if not is_equal_approx(float(enemy["distance"]), path_distance):
			path_distance = float(enemy["distance"])
		path_distance += float(enemy["speed"]) * movement_factor * delta
		enemy["path_distance"] = path_distance
		enemy["distance"] = path_distance
		if path_distance >= float(enemy["path_length"]):
			_remove_enemy(i, false)
			lives -= 1
			if lives <= 0:
				_end_game()
			continue
		var enemy_node: Node3D = enemy["node"]
		var path: Array[Vector2i] = enemy["path"]
		var route_position := _position_on_route(path, path_distance)
		enemy_node.position = route_position + Vector3.UP * 0.48
		enemy["current_cell"] = grid.world_to_cell(route_position)
		enemy["animation_phase"] = float(enemy["animation_phase"]) + delta * (7.0 if enemy["kind"] == "runner" else 4.0)
		var body_node: Node3D = enemy["body"]
		body_node.position.y = sin(float(enemy["animation_phase"])) * 0.055
		body_node.rotation.z = sin(float(enemy["animation_phase"]) * 0.5) * 0.07

func _update_towers(delta: float) -> void:
	for tower in towers:
		tower["cooldown"] = float(tower["cooldown"]) - delta
		if float(tower["cooldown"]) > 0.0:
			continue
		var tower_position: Vector3 = tower["node"].global_position
		var target_index := -1
		var best_progress := -1.0
		for i in range(enemies.size()):
			var enemy: Dictionary = enemies[i]
			var enemy_position: Vector3 = enemy["node"].global_position
			var distance := Vector2(tower_position.x - enemy_position.x, tower_position.z - enemy_position.z).length()
			if distance <= float(tower["range"]) and float(enemy["distance"]) > best_progress:
				best_progress = float(enemy["distance"])
				target_index = i
		if target_index >= 0:
			var target: Dictionary = enemies[target_index]
			var aim_direction: Vector3 = target["node"].global_position - tower_position
			tower["node"].rotation.y = atan2(aim_direction.x, aim_direction.z)
			_fire_projectile(tower, target)
			tower["cooldown"] = float(tower["rate"])

func _fire_projectile(tower: Dictionary, target: Dictionary) -> void:
	var shot := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.13
	mesh.height = 0.26
	shot.mesh = mesh
	shot.material_override = _material(tower["color"])
	shot.position = tower["node"].global_position + Vector3.UP * 1.25
	add_child(shot)
	projectiles.append({"node": shot, "target": target, "damage": tower["damage"], "speed": 10.5, "slow": tower["type"] == "Frost"})

func _update_projectiles(delta: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var shot: Dictionary = projectiles[i]
		var node: Node3D = shot["node"]
		var target: Dictionary = shot["target"]
		if not is_instance_valid(node) or not is_instance_valid(target["node"]):
			if is_instance_valid(node):
				node.queue_free()
			projectiles.remove_at(i)
			continue
		var destination: Vector3 = target["node"].global_position + Vector3.UP * 0.25
		var offset := destination - node.global_position
		var step := float(shot["speed"]) * delta
		if offset.length() <= step + 0.12:
			target["health"] = float(target["health"]) - float(shot["damage"])
			var health_fill: MeshInstance3D = target["health_fill"]
			var health_ratio := clampf(float(target["health"]) / float(target["max_health"]), 0.0, 1.0)
			health_fill.scale.x = health_ratio
			health_fill.position.x = -0.36 * (1.0 - health_ratio)
			_spawn_impact(destination, Color("#79dcff") if shot["slow"] else Color("#ffe09a"))
			if shot["slow"]:
				target["slow"] = 1.1
			if float(target["health"]) <= 0.0:
				var enemy_index := enemies.find(target)
				if enemy_index >= 0:
					_remove_enemy(enemy_index, true)
			node.queue_free()
			projectiles.remove_at(i)
		else:
			node.global_position += offset.normalized() * step

func _spawn_impact(position: Vector3, tint: Color) -> void:
	var flash := MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.16
	flash_mesh.height = 0.32
	flash.mesh = flash_mesh
	flash.position = position
	flash.material_override = _material(tint)
	add_child(flash)
	var tween := create_tween()
	tween.tween_property(flash, "scale", Vector3.ONE * 2.1, 0.16)
	tween.tween_callback(flash.queue_free)

func _remove_enemy(index: int, reward: bool) -> void:
	var enemy: Dictionary = enemies[index]
	if reward:
		gold += 12 + wave
	if is_instance_valid(enemy["node"]):
		enemy["node"].queue_free()
	enemies.remove_at(index)

func _toggle_pause() -> void:
	if game_over:
		return
	get_tree().paused = not get_tree().paused
	pause_button.text = "▶" if get_tree().paused else "Ⅱ"
	if get_tree().paused:
		_show_message("Paused — tap ▶ to resume.")
	else:
		_show_message("Defend the greenlands!")

func _restart_game() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func _set_match_state(next_state: int) -> void:
	match_state = next_state
	wave_active = match_state == MatchState.WAVE_ACTIVE
	game_over = match_state == MatchState.VICTORY or match_state == MatchState.DEFEAT
	if is_instance_valid(wave_button):
		wave_button.disabled = match_state != MatchState.BUILD_PHASE or wave >= MAX_WAVES
	if is_instance_valid(pause_button):
		pause_button.disabled = game_over
	if is_instance_valid(restart_button):
		restart_button.visible = game_over

func _finish_match(victory: bool) -> void:
	_set_match_state(MatchState.VICTORY if victory else MatchState.DEFEAT)
	spawn_remaining = 0
	if victory:
		_show_message("VICTORY! The Verdant Bastion is safe. Tap RESTART to play again.")
	else:
		_show_message("DEFEAT. The bastion has fallen. Tap RESTART to try again.")
	_update_hud()

func _end_game() -> void:
	_finish_match(false)

func _show_message(text: String) -> void:
	if is_instance_valid(message_label):
		message_label.text = text

func _update_hud() -> void:
	if not is_instance_valid(hud_label):
		return
	hud_label.text = "✦ %d     ♥ %d     WAVE %d/%d     ENEMIES %d" % [gold, lives, wave, MAX_WAVES, enemies.size()]
	_refresh_selection_ring()
	if is_instance_valid(upgrade_button):
		upgrade_button.disabled = selected_tower.is_empty() or game_over
	if is_instance_valid(sell_button):
		sell_button.disabled = selected_tower.is_empty() or game_over
	if is_instance_valid(wave_button):
		wave_button.disabled = match_state != MatchState.BUILD_PHASE or wave >= MAX_WAVES
	for tower_name in tower_buttons:
		var data: Dictionary = TOWER_DATA[tower_name]
		tower_buttons[tower_name].disabled = gold < int(data["cost"]) or game_over
