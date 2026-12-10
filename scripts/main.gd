extends Node3D

@export var target_score: int = 300
@export var round_duration: float = 60.0

@onready var grid_manager: Node3D = $GridManager
@onready var game_timer: Timer = $GameTimer

@onready var time_label: Label = $UI/HUD/TopBar/TimeLabel
@onready var score_label: Label = $UI/HUD/TopBar/ScoreLabel
@onready var feedback_label: Label = $UI/HUD/TopBar/FeedbackLabel
@onready var resource_label: Label = $UI/HUD/ResourceLabel

@onready var cabin_button: Button = $UI/HUD/BuildingBar/CabinButton
@onready var saloon_button: Button = $UI/HUD/BuildingBar/SaloonButton
@onready var watchtower_button: Button = $UI/HUD/BuildingBar/WatchtowerButton

@onready var end_screen: Control = $UI/EndScreen
@onready var result_title_label: Label = $UI/EndScreen/CenterContainer/PanelContainer/VBoxContainer/ResultTitleLabel
@onready var result_details_label: Label = $UI/EndScreen/CenterContainer/PanelContainer/VBoxContainer/ResultDetailsLabel
@onready var restart_button: Button = $UI/EndScreen/CenterContainer/PanelContainer/VBoxContainer/RestartButton

var building_buttons: Array[Button] = []
var is_game_over: bool = false

### initialization
func _ready() -> void:
	building_buttons = [cabin_button, saloon_button, watchtower_button]

	# connect GridManager signals
	grid_manager.score_changed.connect(_on_score_changed)
	grid_manager.building_selected.connect(_on_building_selected)
	grid_manager.resources_changed.connect(_on_resources_changed)
	grid_manager.placement_blocked.connect(_on_placement_blocked)
	grid_manager.out_of_resources.connect(_on_out_of_resources)

	# connect timer & UI buttons
	game_timer.timeout.connect(_on_game_timer_timeout)
	cabin_button.pressed.connect(func(): grid_manager.select_building(0))
	saloon_button.pressed.connect(func(): grid_manager.select_building(1))
	watchtower_button.pressed.connect(func(): grid_manager.select_building(2))
	restart_button.pressed.connect(_on_restart_pressed)

	# init round state
	end_screen.visible = false
	feedback_label.text = ""
	_populate_button_labels()
	_update_score_label(0)
	_update_resource_label(grid_manager.wood, grid_manager.stone, grid_manager.metal)
	_refresh_button_states()

	game_timer.wait_time = round_duration
	game_timer.start()

### process loop
func _process(_delta: float) -> void:
	if is_game_over:
		return

	var remaining: int = ceili(game_timer.time_left)
	time_label.text = "Time: %ds" % remaining

	# turn timer red in the final 10 seconds for urgency
	if remaining <= 10:
		time_label.modulate = Color(1.0, 0.3, 0.3)
	else:
		time_label.modulate = Color(1.0, 1.0, 1.0)

### signal handlers
func _on_score_changed(new_total: int, points_earned: int, bonus_earned: int) -> void:
	if is_game_over:
		return

	_update_score_label(new_total)

	# display feedback for the player
	if bonus_earned > 0:
		feedback_label.text = "+%d pts (+%d Adjacency!)" % [points_earned, bonus_earned]
		feedback_label.modulate = Color(0.4, 1.0, 0.4)
	else:
		feedback_label.text = "+%d pts" % points_earned
		feedback_label.modulate = Color(1.0, 1.0, 1.0)

	# check for win condition
	if new_total >= target_score:
		_end_game(true, new_total)

### resource updates
func _on_resources_changed(wood_amt: int, stone_amt: int, metal_amt: int) -> void:
	_update_resource_label(wood_amt, stone_amt, metal_amt)
	_refresh_button_states()

### building selection
func _on_building_selected(_index: int) -> void:
	_refresh_button_states()

### placement blocked feedback
func _on_placement_blocked(reason: String) -> void:
	if is_game_over:
		return
	feedback_label.text = reason
	feedback_label.modulate = Color(1.0, 0.55, 0.2)

### game timer
func _on_game_timer_timeout() -> void:
	if is_game_over:
		return
	time_label.text = "Time: 0s"
	_end_game(false, grid_manager.total_score, "SUNDOWN! BANDITS ARE HERE!", "Try to build faster next time!")

### out of resources
func _on_out_of_resources() -> void:
	if is_game_over:
		return
	_end_game(false, grid_manager.total_score, "OUT OF SUPPLIES!", "Mix buildings for adjacency bonuses!")

### end game
func _end_game(did_win: bool, final_score: int, loss_title: String = "", loss_subtitle: String = "") -> void:
	is_game_over = true
	game_timer.stop()
	grid_manager.set_placement_enabled(false)

	if did_win:
		var time_left := ceili(game_timer.time_left)
		result_title_label.text = "OUTPOST COMPLETE!"
		result_title_label.modulate = Color(0.4, 1.0, 0.4)
		result_details_label.text = "Prosperity: %d / %d\nTime Remaining: %ds" % [
			final_score,
			target_score,
			time_left,
		]
	else:
		result_title_label.text = loss_title
		result_title_label.modulate = Color(1.0, 0.35, 0.35)
		result_details_label.text = "Prosperity: %d / %d\n%s" % [
			final_score,
			target_score,
			loss_subtitle,
		]

	end_screen.visible = true

### UI helpers
# reload the current scene to restart the game
func _on_restart_pressed() -> void:
	get_tree().reload_current_scene()

# update the score label with the current score and target score
func _update_score_label(current_score: int) -> void:
	score_label.text = "Score: %d / %d" % [current_score, target_score]

# update the resource label with the current amounts
func _update_resource_label(wood_amt: int, stone_amt: int, metal_amt: int) -> void:
	resource_label.text = "Wood: %d  |  Stone: %d  |  Metal: %d" % [wood_amt, stone_amt, metal_amt]

# populate building buttons with names, base scores, and costs
func _populate_button_labels() -> void:
	for i in range(building_buttons.size()):
		var b_name: String = grid_manager.building_names[i] if i < grid_manager.building_names.size() else "Building"
		var pts: int = grid_manager.building_base_scores[i] if i < grid_manager.building_base_scores.size() else 0
		var cost: Dictionary = grid_manager.get_building_cost(i)

		var cost_parts: Array[String] = []
		if cost.wood > 0:
			cost_parts.append("%dW" % cost.wood)
		if cost.stone > 0:
			cost_parts.append("%dS" % cost.stone)
		if cost.metal > 0:
			cost_parts.append("%dM" % cost.metal)

		var cost_str := " ".join(cost_parts) if not cost_parts.is_empty() else "Free"
		building_buttons[i].text = "[%d] %s (+%d)\n%s" % [i + 1, b_name, pts, cost_str]

# refresh button colors based on selection and affordability
func _refresh_button_states() -> void:
	var selected: int = grid_manager.selected_building_index
	for i in range(building_buttons.size()):
		var affordable: bool = grid_manager.can_afford(i)
		if i == selected:
			building_buttons[i].modulate = Color(1.0, 0.88, 0.45) if affordable else Color(1.0, 0.45, 0.3)
		elif not affordable:
			building_buttons[i].modulate = Color(0.45, 0.35, 0.35)
		else:
			building_buttons[i].modulate = Color(0.8, 0.8, 0.8)