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
	
	# Create a message label for the HUD for powerups
	var message_label = Label.new()
	message_label.name = "MessageLabel"
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.set_anchors_preset(Control.PRESET_CENTER)
	message_label.add_theme_font_size_override("font_size", 48)
	# Add a simple outline
	message_label.add_theme_color_override("font_outline_color", Color.BLACK)
	message_label.add_theme_constant_override("outline_size", 8)
	message_label.hide()
	hud.add_child(message_label)
	
	play_button.pressed.connect(_on_play_pressed)
	theme_button.pressed.connect(_on_theme_pressed)
	retry_button.pressed.connect(_on_retry_pressed)
	
	# Add an informational label about Powerups to the Main Menu
	var info_label = Label.new()
	info_label.text = "Catch GOLDEN Diamonds for Power-Ups!\n✦ SHIELD: Restores Hexagon Health\n✦ SLOW-MO: Slows Time\n✦ SYNC: Recolors Enemies"
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	info_label.offset_top = -160
	info_label.modulate = Color.GOLD
	info_label.add_theme_font_size_override("font_size", 22)
	main_menu.add_child(info_label)

func show_popup_message(text: String, color: Color):
	var msg = hud.get_node("MessageLabel")
	if msg:
		msg.text = text
		msg.modulate = color
		msg.modulate.a = 1.0
		msg.show()
		
		# Cancel previous tween if it exists to avoid overlapping animations
		if msg.has_meta("tween"):
			var old_tween = msg.get_meta("tween")
			if old_tween and old_tween.is_valid():
				old_tween.kill()
				
		var tween = create_tween()
		msg.set_meta("tween", tween)
		tween.tween_interval(1.5)
		tween.tween_property(msg, "modulate:a", 0.0, 0.5)
		tween.tween_callback(msg.hide)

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
