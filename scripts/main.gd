extends Node3D

@export var target_score: int = 300
@export var round_duration: float = 10.0

@onready var grid_manager: Node3D = $GridManager
@onready var game_timer: Timer = $GameTimer

@onready var time_label: Label = $UI/HUD/TopBar/TimeLabel
@onready var score_label: Label = $UI/HUD/TopBar/ScoreLabel
@onready var feedback_label: Label = $UI/HUD/TopBar/FeedbackLabel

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
	grid_manager.building_selected.connect(_update_button_highlights)

	# connect timer & UI buttons
	game_timer.timeout.connect(_on_game_timer_timeout)
	cabin_button.pressed.connect(func(): grid_manager.select_building(0))
	saloon_button.pressed.connect(func(): grid_manager.select_building(1))
	watchtower_button.pressed.connect(func(): grid_manager.select_building(2))
	restart_button.pressed.connect(_on_restart_pressed)

	# init round state
	end_screen.visible = false
	feedback_label.text = ""
	_update_score_label(0)
	_update_button_highlights(0)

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

### game timer
func _on_game_timer_timeout() -> void:
	if is_game_over:
		return
	time_label.text = "Time: 0s"
	_end_game(false, grid_manager.total_score)

### end game
func _end_game(did_win: bool, final_score: int) -> void:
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
		result_title_label.text = "SUNDOWN! BANDITS ARRIVED!"
		result_title_label.modulate = Color(1.0, 0.35, 0.35)
		result_details_label.text = "Prosperity: %d / %d\nBuild faster before dusk!" % [
			final_score,
			target_score,
		]

	end_screen.visible = true

### UI helpers
# reload the current scene to restart the game
func _on_restart_pressed() -> void:
	get_tree().reload_current_scene()

# update the score label with the current score and target score
func _update_score_label(current_score: int) -> void:
	score_label.text = "Score: %d / %d" % [current_score, target_score]

# update the button highlights to indicate which building is currently selected
func _update_button_highlights(selected_index: int) -> void:
	for i in range(building_buttons.size()):
		if i == selected_index:
			building_buttons[i].modulate = Color(1.0, 0.88, 0.45)
		else:
			building_buttons[i].modulate = Color(0.75, 0.75, 0.75)