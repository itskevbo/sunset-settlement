extends Node3D

# Drag your 3 building .tscn scenes into this array in the Inspector!
@export var building_scenes: Array[PackedScene] = []
@export var grid_size: int = 8
@export var tile_size: float = 2.0

@onready var placed_buildings: Node3D = $"../PlacedBuildings"

# Dictionary keyed by Vector2i(x, z) -> stores building type index (0, 1, or 2)
var grid: Dictionary = {}

var selected_building_index: int = 0
var rotation_steps: int = 0 # 0 = 0°, 1 = 90°, 2 = 180°, 3 = 270°

var ghost_preview: Node3D = null
var ghost_material: StandardMaterial3D = null

var hovered_cell: Vector2i = Vector2i(-1, -1)
var is_valid_cell: bool = false


func _ready() -> void:
	_create_grid_lines()
	_setup_ghost_material()
	_spawn_ghost_preview()


func _physics_process(_delta: float) -> void:
	_update_hover_and_ghost()


func _unhandled_input(event: InputEvent) -> void:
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


func select_building(index: int) -> void:
	if index < 0 or index >= building_scenes.size():
		return
	selected_building_index = index
	_spawn_ghost_preview()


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

		# Tint green if empty, red if occupied
		if grid.has(cell):
			ghost_material.albedo_color = Color(0.95, 0.2, 0.2, 0.5)
		else:
			ghost_material.albedo_color = Color(0.2, 0.9, 0.3, 0.5)


func _try_place_building() -> void:
	if not is_valid_cell or grid.has(hovered_cell):
		return
	if selected_building_index >= building_scenes.size():
		return

	var building := building_scenes[selected_building_index].instantiate() as Node3D
	building.global_position = _grid_to_world(hovered_cell)
	building.rotation_degrees.y = rotation_steps * 90.0
	placed_buildings.add_child(building)

	# Record tile as occupied with the building type index (ready for Week 2 scoring)
	grid[hovered_cell] = selected_building_index
	print("Placed building type %d at grid %s" % [selected_building_index, hovered_cell])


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


func _world_to_grid(world_pos: Vector3) -> Vector2i:
	var half_board := (grid_size * tile_size) / 2.0
	var gx := floori((world_pos.x + half_board) / tile_size)
	var gz := floori((world_pos.z + half_board) / tile_size)
	return Vector2i(gx, gz)


func _grid_to_world(cell: Vector2i) -> Vector3:
	var half_board := (grid_size * tile_size) / 2.0
	var wx := -half_board + (cell.x + 0.5) * tile_size
	var wz := -half_board + (cell.y + 0.5) * tile_size
	return Vector3(wx, 0.0, wz)


func _is_within_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < grid_size and cell.y >= 0 and cell.y < grid_size


func _setup_ghost_material() -> void:
	ghost_material = StandardMaterial3D.new()
	ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_material.albedo_color = Color(0.2, 0.9, 0.3, 0.5)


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


func _apply_ghost_material_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		node.material_override = ghost_material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_apply_ghost_material_recursive(child)


# Draws crisp 8x8 grid lines slightly above the ground plane
func _create_grid_lines() -> void:
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.25, 0.18, 0.12, 0.65)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var half_board := (grid_size * tile_size) / 2.0
	var y := 0.02 # Prevents z-fighting with the ground plane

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