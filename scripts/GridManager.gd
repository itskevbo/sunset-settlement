extends Node3D

# emitted whenever a building is placed
signal score_changed(new_total: int, points_earned: int, bonus_earned: int)
signal building_selected(index: int)

const ORTHOGONAL_OFFSETS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1)
]

# exported vars for setting up scene and scoring
@export var building_scenes: Array[PackedScene] = []
@export var building_names: Array[String] = ["Cabin", "Saloon", "Watchtower"]
@export var building_base_scores: Array[int] = [10, 25, 15]
@export var adjacency_bonus_per_unique_type: int = 10

@export var grid_size: int = 8
@export var tile_size: float = 2.0

@onready var placed_buildings: Node3D = $"../PlacedBuildings"

# dictionary keyed by Vector2i(x, z) -> stores building type index (0, 1, or 2)
var grid: Dictionary = {}

var total_score: int = 0
var selected_building_index: int = 0
var rotation_steps: int = 0 # 0 = 0, 1 = 90, 2 = 180, 3 = 270
var is_placement_enabled: bool = true

var ghost_preview: Node3D = null
var ghost_material: StandardMaterial3D = null

var hovered_cell: Vector2i = Vector2i(-1, -1)
var is_valid_cell: bool = false

### initialization
func _ready() -> void:
	_create_grid_lines()
	_setup_ghost_material()
	_spawn_ghost_preview()

### physics process for hover detection and ghost preview updates
func _physics_process(_delta: float) -> void:
	# only update if placement is enabled
	if not is_placement_enabled:
		return
	_update_hover_and_ghost()

### input handling for building selection, rotation, and placement
func _unhandled_input(event: InputEvent) -> void:
	# only handle input if placement is enabled
	if not is_placement_enabled:
		return
	
	# inputs
	if event.is_action_pressed("select_building_1"):
		select_building(0)
	elif event.is_action_pressed("select_building_2"):
		select_building(1)
	elif event.is_action_pressed("select_building_3"):
		select_building(2)
	elif event.is_action_pressed("rotate_building"):
		rotation_steps = (rotation_steps + 1) % 4
		if ghost_preview:
			ghost_preview.rotation_degrees.y = rotation_steps * 90.0
	elif event.is_action_pressed("place_building"):
		_try_place_building()

### helper function to set placement to enabled
func set_placement_enabled(enabled: bool) -> void:
	is_placement_enabled = enabled
	if not enabled and ghost_preview:
		ghost_preview.visible = false

### helper function for selecting building type
func select_building(index: int) -> void:
	if not is_placement_enabled:
		return
		
	if index < 0 or index >= building_scenes.size():
		return
	selected_building_index = index
	# creates ghost preview
	_spawn_ghost_preview()
	building_selected.emit(index)

### updates the hovered cell and ghost preview based on mouse position
func _update_hover_and_ghost() -> void:
	var hit := _raycast_from_mouse()
	if hit.is_empty():
		is_valid_cell = false
		if ghost_preview:
			ghost_preview.visible = false
		return

	var cell := _world_to_grid(hit.position)
	if not _is_within_bounds(cell):
		is_valid_cell = false
		if ghost_preview:
			ghost_preview.visible = false
		return

	hovered_cell = cell
	is_valid_cell = true

	if ghost_preview:
		ghost_preview.visible = true
		ghost_preview.global_position = _grid_to_world(cell)
		ghost_preview.rotation_degrees.y = rotation_steps * 90.0

		# tint green if empty, red if occupied
		if grid.has(cell):
			ghost_material.albedo_color = Color(0.95, 0.2, 0.2, 0.5)
		else:
			ghost_material.albedo_color = Color(0.2, 0.9, 0.3, 0.5)

### attempts to place the selected building at the hovered cell if valid
func _try_place_building() -> void:
	if not is_valid_cell or grid.has(hovered_cell):
		return
	if selected_building_index >= building_scenes.size():
		return

	var building := building_scenes[selected_building_index].instantiate() as Node3D
	placed_buildings.add_child(building)
	building.global_position = _grid_to_world(hovered_cell)
	building.rotation_degrees.y = rotation_steps * 90.0

	# record tile as occupied with the building type index
	grid[hovered_cell] = selected_building_index

	# calculate instant score + orthogonal adjacency bonus
	var score_result := _calculate_placement_score(hovered_cell, selected_building_index)
	total_score += score_result.total_gain
	score_changed.emit(total_score, score_result.total_gain, score_result.bonus)

	var b_name := building_names[selected_building_index] if selected_building_index < building_names.size() else "Building"
	print("Placed %s at %s | Base: +%d | Adjacency Bonus: +%d | Total Score: %d" % [
		b_name,
		hovered_cell,
		score_result.base,
		score_result.bonus,
		total_score
	])

### calculates the score for placing a building at a given cell, including base points and adjacency bonuses
func _calculate_placement_score(cell: Vector2i, building_type: int) -> Dictionary:
	var base_points: int = 0
	if building_type >= 0 and building_type < building_base_scores.size():
		base_points = building_base_scores[building_type]

	var unique_different_neighbors: Array[int] = []

	for offset in ORTHOGONAL_OFFSETS:
		var neighbor_cell := cell + offset
		if grid.has(neighbor_cell):
			var neighbor_type: int = grid[neighbor_cell]
			if neighbor_type != building_type and not unique_different_neighbors.has(neighbor_type):
				unique_different_neighbors.append(neighbor_type)

	var bonus_points: int = unique_different_neighbors.size() * adjacency_bonus_per_unique_type
	return {
		"base": base_points,
		"bonus": bonus_points,
		"total_gain": base_points + bonus_points,
	}


### HELPER FUNCTIONS ###
# perform a raycast from the mouse position into the 3D world
func _raycast_from_mouse() -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return {}
	var mouse_pos := get_viewport().get_mouse_position()
	var ray_origin := camera.project_ray_origin(mouse_pos)
	var ray_end := ray_origin + camera.project_ray_normal(mouse_pos) * 1000.0

	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	var space_state := get_world_3d().direct_space_state
	return space_state.intersect_ray(query)

# convert between world coordinates and grid coordinates, and checking bounds
func _world_to_grid(world_pos: Vector3) -> Vector2i:
	var half_board := (grid_size * tile_size) / 2.0
	var gx := floori((world_pos.x + half_board) / tile_size)
	var gz := floori((world_pos.z + half_board) / tile_size)
	return Vector2i(gx, gz)

# convert grid coordinates back to world coordinates for positioning buildings and ghost previews
func _grid_to_world(cell: Vector2i) -> Vector3:
	var half_board := (grid_size * tile_size) / 2.0
	var wx := -half_board + (cell.x + 0.5) * tile_size
	var wz := -half_board + (cell.y + 0.5) * tile_size
	return Vector3(wx, 0.0, wz)

# check if a given grid cell is within the bounds of the grid
func _is_within_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < grid_size and cell.y >= 0 and cell.y < grid_size

# sets up the ghost material used for the building preview, making it semi-transparent and green
func _setup_ghost_material() -> void:
	ghost_material = StandardMaterial3D.new()
	ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_material.albedo_color = Color(0.2, 0.9, 0.3, 0.5)

# spawns a ghost preview of the selected building type, applying the ghost material and hiding it initially
func _spawn_ghost_preview() -> void:
	if ghost_preview:
		ghost_preview.queue_free()
		ghost_preview = null

	if selected_building_index >= building_scenes.size():
		return

	ghost_preview = building_scenes[selected_building_index].instantiate() as Node3D
	_apply_ghost_material_recursive(ghost_preview)
	ghost_preview.visible = false
	add_child(ghost_preview)

# recursively applies the ghost material to all MeshInstance3D nodes in the given node's hierarchy, and disables shadow casting for them
func _apply_ghost_material_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		node.material_override = ghost_material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_apply_ghost_material_recursive(child)

# draws 8x8 grid lines slightly above the ground plane
func _create_grid_lines() -> void:
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.25, 0.18, 0.12, 0.65)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var half_board := (grid_size * tile_size) / 2.0
	var y := 0.02 # prevents z-fighting with the ground plane

	mesh.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for i in range(grid_size + 1):
		var offset := -half_board + i * tile_size
		mesh.surface_add_vertex(Vector3(offset, y, -half_board))
		mesh.surface_add_vertex(Vector3(offset, y, half_board))
		mesh.surface_add_vertex(Vector3(-half_board, y, offset))
		mesh.surface_add_vertex(Vector3(half_board, y, offset))
	mesh.surface_end()

	var grid_visual := MeshInstance3D.new()
	grid_visual.mesh = mesh
	grid_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grid_visual)