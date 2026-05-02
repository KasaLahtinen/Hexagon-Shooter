extends CanvasLayer

signal start_game
signal change_theme

@onready var hud = $HUD
@onready var score_label = $HUD/ScoreLabel
@onready var combo_label = $HUD/ComboLabel

@onready var main_menu = $MainMenu
@onready var play_button = $MainMenu/PlayButton
@onready var theme_button = $MainMenu/ThemeButton

@onready var game_over_menu = $GameOverMenu
@onready var final_score_label = $GameOverMenu/FinalScoreLabel
@onready var retry_button = $GameOverMenu/RetryButton

func _ready():
	# Initially hide everything except main menu
	hud.hide()
	game_over_menu.hide()
	main_menu.show()
	
	play_button.pressed.connect(_on_play_pressed)
	theme_button.pressed.connect(_on_theme_pressed)
	retry_button.pressed.connect(_on_retry_pressed)

func update_hud(score: int, combo: int, multiplier: int):
	score_label.text = str(score)
	if combo > 0:
		combo_label.text = "Combo: " + str(combo) + " (x" + str(multiplier) + ")"
		if multiplier >= 5:
			combo_label.text += " MAX"
			combo_label.modulate = Color(1.0, 0.84, 0.0) # Gold
		else:
			combo_label.modulate = Color.WHITE
	else:
		combo_label.text = ""

func show_game_over(final_score: int):
	hud.hide()
	final_score_label.text = "FINAL SCORE: " + str(final_score)
	game_over_menu.show()

func update_theme_button(scheme_name: String):
	theme_button.text = "THEME: " + scheme_name.to_upper()

func _on_play_pressed():
	main_menu.hide()
	hud.show()
	emit_signal("start_game")

func _on_theme_pressed():
	emit_signal("change_theme")

func _on_retry_pressed():
	# Reload scene
	get_tree().paused = false
	get_tree().reload_current_scene()
