extends CanvasLayer

## Neon glass UI controller for Main Menu, HUD (with reactive score pop,
## music tier/BPM pill, Slow-Mo bar, and auto-fading touch hints), Pause, and Game Over.

signal start_game
signal change_theme
signal pause_toggled(paused: bool)
signal restart_game
signal main_menu_requested
signal skip_tutorial
signal replay_tutorial

const SUPPORT_URL: String = "https://buymeacoffee.com/kasalahtinen"

@onready var hud: Control = $HUD
@onready var score_label: Label = $HUD/ScoreLabel
@onready var combo_label: Label = $HUD/ComboLabel
@onready var music_pill: Label = $HUD/MusicPill
@onready var message_label: Label = $HUD/MessageLabel
@onready var slow_mo_bar: ProgressBar = $HUD/SlowMoBar
@onready var pause_button: Button = $HUD/PauseButton
@onready var skip_tutorial_button: Button = $HUD/SkipTutorialButton
@onready var tutorial_banner: Label = $HUD/TutorialBanner
@onready var touch_hint_label: Label = $HUD/TouchHintLabel

@onready var main_menu: Control = $MainMenu
@onready var title_label: Label = $MainMenu/TitleLabel
@onready var best_score_label: Label = $MainMenu/BestScoreLabel
@onready var play_button: Button = $MainMenu/PlayButton
@onready var theme_button: Button = $MainMenu/ThemeButton
@onready var leaderboard_button: Button = $MainMenu/LeaderboardButton
@onready var replay_tutorial_button: Button = $MainMenu/ReplayTutorialButton
@onready var legend_label: Label = $MainMenu/LegendLabel
@onready var account_button: Button = $MainMenu/AccountButton
@onready var about_button: Button = $MainMenu/AboutButton

@onready var about_modal: Control = $AboutModal
@onready var about_card: Panel = $AboutModal/Card
@onready var about_version_label: Label = $AboutModal/Card/VersionLabel
@onready var report_bug_button: Button = $AboutModal/Card/ReportBugButton
@onready var copy_diag_button: Button = $AboutModal/Card/CopyDiagButton
@onready var support_button: Button = $AboutModal/Card/SupportButton
@onready var copy_status_label: Label = $AboutModal/Card/CopyStatusLabel
@onready var licenses_text: RichTextLabel = $AboutModal/Card/LicensesText
@onready var close_about_button: Button = $AboutModal/Card/CloseAboutButton

@onready var pause_menu: Control = $PauseMenu
@onready var pause_card: Panel = $PauseMenu/Card
@onready var resume_button: Button = $PauseMenu/Card/ResumeButton
@onready var restart_button: Button = $PauseMenu/Card/RestartButton
@onready var pause_menu_button: Button = $PauseMenu/Card/MenuButton

@onready var game_over_menu: Control = $GameOverMenu
@onready var game_over_card: Panel = $GameOverMenu/Card
@onready var new_best_badge: Label = $GameOverMenu/Card/NewBestBadge
@onready var final_score_label: Label = $GameOverMenu/Card/FinalScoreLabel
@onready var game_over_best_label: Label = $GameOverMenu/Card/BestScoreLabel
@onready var online_status_label: Label = $GameOverMenu/Card/OnlineStatusLabel
@onready var retry_button: Button = $GameOverMenu/Card/RetryButton
@onready var game_over_menu_button: Button = $GameOverMenu/Card/MenuButton

@onready var leaderboard_modal: Control = $LeaderboardModal
@onready var leaderboard_card: Panel = $LeaderboardModal/Card
@onready var leaderboard_status_label: Label = $LeaderboardModal/Card/StatusLabel
@onready var leaderboard_entries_text: RichTextLabel = $LeaderboardModal/Card/EntriesText
@onready var leaderboard_my_rank_label: Label = $LeaderboardModal/Card/MyRankLabel
@onready var leaderboard_refresh_button: Button = $LeaderboardModal/Card/RefreshButton
@onready var leaderboard_signin_button: Button = $LeaderboardModal/Card/BoardSignInButton
@onready var close_leaderboard_button: Button = $LeaderboardModal/Card/CloseLeaderboardButton

@onready var account_modal: Control = $AccountModal
@onready var account_card: Panel = $AccountModal/Card
@onready var account_info_label: Label = $AccountModal/Card/AccountInfoLabel
@onready var pairing_code_label: Label = $AccountModal/Card/PairingCodeLabel
@onready var pairing_hint_label: Label = $AccountModal/Card/PairingHintLabel
@onready var auth_status_label: Label = $AccountModal/Card/AuthStatusLabel
@onready var sign_in_action_button: Button = $AccountModal/Card/SignInActionButton
@onready var open_browser_button: Button = $AccountModal/Card/OpenBrowserButton
@onready var copy_code_button: Button = $AccountModal/Card/CopyCodeButton
@onready var new_code_button: Button = $AccountModal/Card/NewCodeButton
@onready var sign_out_button: Button = $AccountModal/Card/SignOutButton
@onready var server_label: Label = $AccountModal/Card/ServerLabel
@onready var close_account_button: Button = $AccountModal/Card/CloseAccountButton

@onready var feedback_modal: Control = $FeedbackModal
@onready var feedback_card: Panel = $FeedbackModal/Card
@onready var feedback_identity_label: Label = $FeedbackModal/Card/IdentityLabel
@onready var bug_category_button: Button = $FeedbackModal/Card/BugCategoryButton
@onready var feedback_category_button: Button = $FeedbackModal/Card/FeedbackCategoryButton
@onready var feedback_title_input: LineEdit = $FeedbackModal/Card/TitleInput
@onready var feedback_message_input: TextEdit = $FeedbackModal/Card/MessageInput
@onready var include_diag_check: CheckBox = $FeedbackModal/Card/IncludeDiagCheck
@onready var feedback_status_label: Label = $FeedbackModal/Card/FeedbackStatusLabel
@onready var submit_feedback_button: Button = $FeedbackModal/Card/SubmitFeedbackButton
@onready var open_github_fallback_button: Button = $FeedbackModal/Card/OpenGithubFallbackButton
@onready var close_feedback_button: Button = $FeedbackModal/Card/CloseFeedbackButton

var _last_score: int = 0
var _hints_faded: bool = false
var _base_offsets: Dictionary = {}
var _licenses_populated: bool = false
var _pending_verify_url: String = ""
var _pending_user_code: String = ""
var _last_countdown_sec: int = -1
var _feedback_category: String = "bug"
var _last_created_issue_url: String = ""

func _ready():
	hud.hide()
	pause_menu.hide()
	game_over_menu.hide()
	about_modal.hide()
	leaderboard_modal.hide()
	account_modal.hide()
	feedback_modal.hide()
	main_menu.show()

	play_button.pressed.connect(_on_play_pressed)
	theme_button.pressed.connect(_on_theme_pressed)
	leaderboard_button.pressed.connect(_on_leaderboard_pressed)
	replay_tutorial_button.pressed.connect(_on_replay_tutorial_pressed)
	account_button.pressed.connect(_on_account_pressed)
	about_button.pressed.connect(_on_about_pressed)
	leaderboard_refresh_button.pressed.connect(_on_leaderboard_refresh_pressed)
	leaderboard_signin_button.pressed.connect(_on_leaderboard_signin_pressed)
	close_leaderboard_button.pressed.connect(_on_close_leaderboard_pressed)
	sign_in_action_button.pressed.connect(_on_sign_in_action_pressed)
	open_browser_button.pressed.connect(_on_open_browser_pressed)
	copy_code_button.pressed.connect(_on_copy_code_pressed)
	new_code_button.pressed.connect(_on_sign_in_action_pressed)
	sign_out_button.pressed.connect(_on_sign_out_pressed)
	close_account_button.pressed.connect(_on_close_account_pressed)
	bug_category_button.pressed.connect(func(): set_feedback_category("bug"))
	feedback_category_button.pressed.connect(func(): set_feedback_category("feedback"))
	submit_feedback_button.pressed.connect(_on_submit_feedback_pressed)
	open_github_fallback_button.pressed.connect(_on_open_github_fallback_pressed)
	close_feedback_button.pressed.connect(_on_close_feedback_pressed)
	report_bug_button.pressed.connect(_on_report_bug_pressed)
	copy_diag_button.pressed.connect(_on_copy_diag_pressed)
	support_button.pressed.connect(_on_support_pressed)
	close_about_button.pressed.connect(_on_close_about_pressed)
	pause_button.pressed.connect(_on_pause_pressed)
	skip_tutorial_button.pressed.connect(_on_skip_tutorial_pressed)
	resume_button.pressed.connect(_on_resume_pressed)
	restart_button.pressed.connect(_on_restart_pressed)
	pause_menu_button.pressed.connect(_on_main_menu_pressed)
	retry_button.pressed.connect(_on_restart_pressed)
	game_over_menu_button.pressed.connect(_on_main_menu_pressed)

	apply_theme_colors()
	_cache_base_offsets()
	get_viewport().size_changed.connect(_apply_safe_area_insets)
	_apply_safe_area_insets()

	ScoreClient.device_flow_started.connect(_on_device_flow_started)
	ScoreClient.device_flow_status.connect(_on_device_flow_status)
	ScoreClient.leaderboard_loaded.connect(_on_leaderboard_loaded)
	ScoreClient.auth_state_changed.connect(_on_ui_auth_state_changed)
	ScoreClient.feedback_submitted.connect(_on_feedback_submitted)

func _process(_delta: float) -> void:
	if account_modal.visible and not _pending_user_code.is_empty():
		var rem: int = ScoreClient.get_pending_remaining_sec()
		if rem > 0 and rem != _last_countdown_sec:
			_last_countdown_sec = rem
			@warning_ignore("integer_division")
			var mins: int = rem / 60
			var secs: int = rem % 60
			auth_status_label.modulate = Palette.get_accent()
			auth_status_label.text = "WAITING FOR APPROVAL · %02d:%02d LEFT" % [mins, secs]

func apply_theme_colors():
	var accent: Color = Palette.get_accent()
	var colors: Array = Palette.get_colors()
	var secondary: Color = colors[0]

	title_label.modulate = accent * 1.15
	best_score_label.modulate = Color(0.85, 0.9, 1.0, 0.85)
	legend_label.modulate = Color(1.0, 0.88, 0.45, 0.92)
	music_pill.modulate = accent

	_style_button(play_button, accent)
	_style_button(theme_button, secondary)
	_style_button(leaderboard_button, accent)
	_style_button(replay_tutorial_button, Color(0.65, 0.72, 0.88))
	_style_button(account_button, accent)
	_style_button(about_button, Color(0.65, 0.72, 0.88))
	_style_button(leaderboard_refresh_button, secondary)
	_style_button(leaderboard_signin_button, accent)
	_style_button(close_leaderboard_button, Color(0.65, 0.72, 0.88))
	_style_button(sign_in_action_button, accent)
	_style_button(open_browser_button, secondary)
	_style_button(copy_code_button, secondary)
	_style_button(new_code_button, accent)
	_style_button(sign_out_button, Color(1.0, 0.35, 0.45))
	_style_button(close_account_button, Color(0.65, 0.72, 0.88))
	_style_button(submit_feedback_button, accent)
	_style_button(open_github_fallback_button, secondary)
	_style_button(close_feedback_button, Color(0.65, 0.72, 0.88))
	_update_feedback_category_styles()
	_style_button(report_bug_button, Color(1.0, 0.85, 0.35))
	_style_button(copy_diag_button, secondary)
	_style_button(support_button, Color(1.0, 0.87, 0.0))
	support_button.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45))
	_style_button(close_about_button, accent)
	_style_button(pause_button, accent)
	_style_button(skip_tutorial_button, Color(1.0, 0.88, 0.45))
	_style_button(resume_button, accent)
	_style_button(restart_button, secondary)
	_style_button(pause_menu_button, Color(0.65, 0.7, 0.85))
	_style_button(retry_button, accent)
	_style_button(game_over_menu_button, Color(0.65, 0.7, 0.85))

	_style_panel(pause_card, accent)
	_style_panel(game_over_card, Color(1.0, 0.22, 0.35))
	_style_panel(about_card, accent)
	_style_panel(leaderboard_card, accent)
	_style_panel(account_card, accent)
	_style_panel(feedback_card, accent)

	var pill_style := StyleBoxFlat.new()
	pill_style.bg_color = Color(0.05, 0.06, 0.12, 0.75)
	pill_style.border_color = accent
	pill_style.set_border_width_all(1)
	pill_style.set_corner_radius_all(14)
	music_pill.add_theme_stylebox_override("normal", pill_style)

	var banner_style := StyleBoxFlat.new()
	banner_style.bg_color = Color(0.05, 0.06, 0.14, 0.86)
	banner_style.border_color = Color(1.0, 0.9, 0.45, 0.9)
	banner_style.set_border_width_all(2)
	banner_style.set_corner_radius_all(16)
	banner_style.content_margin_left = 14
	banner_style.content_margin_right = 14
	tutorial_banner.add_theme_stylebox_override("normal", banner_style)
	tutorial_banner.modulate = Color(1.0, 0.96, 0.78)

func _style_button(btn: Button, border_c: Color):
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.06, 0.07, 0.14, 0.86)
	normal.border_color = border_c
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(16)

	var hover := normal.duplicate()
	hover.bg_color = border_c.darkened(0.68)
	hover.border_color = border_c.lightened(0.25)

	var pressed := normal.duplicate()
	pressed.bg_color = border_c.darkened(0.45)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)

func _style_panel(panel: Panel, border_c: Color):
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.11, 0.92)
	style.border_color = border_c
	style.set_border_width_all(2)
	style.set_corner_radius_all(22)
	panel.add_theme_stylebox_override("panel", style)

func set_best_score(best: int):
	best_score_label.text = "BEST: " + str(best)

func show_touch_hints(visible_state: bool):
	_hints_faded = false
	touch_hint_label.modulate.a = 0.85
	if DisplayServer.is_touchscreen_available():
		touch_hint_label.text = "TAP L / R: ROTATE OUTER   •   TAP CENTER / SWIPE: SHIFT RINGS"
	else:
		touch_hint_label.text = "L / R CLICK (or A / D): ROTATE   •   MIDDLE CLICK (or SPACE): SHIFT RINGS"
	touch_hint_label.visible = visible_state

func fade_touch_hints():
	if _hints_faded or not touch_hint_label.visible:
		return
	_hints_faded = true
	var tw = create_tween()
	tw.tween_interval(1.0)
	tw.tween_property(touch_hint_label, "modulate:a", 0.0, 0.8)
	tw.tween_callback(touch_hint_label.hide)

func show_tutorial_banner(text: String, show_skip: bool = true):
	tutorial_banner.text = text
	tutorial_banner.show()
	skip_tutorial_button.visible = show_skip

func hide_tutorial_banner():
	tutorial_banner.hide()
	skip_tutorial_button.hide()

func show_popup_message(text: String, color: Color):
	message_label.text = text
	message_label.modulate = color
	message_label.modulate.a = 1.0
	message_label.show()

	if message_label.has_meta("tween"):
		var old_tween = message_label.get_meta("tween")
		if old_tween and old_tween.is_valid():
			old_tween.kill()

	var tween = create_tween()
	message_label.set_meta("tween", tween)
	tween.tween_interval(1.2)
	tween.tween_property(message_label, "modulate:a", 0.0, 0.45)
	tween.tween_callback(message_label.hide)

func set_slow_mo_visible(active: bool):
	slow_mo_bar.visible = active
	if active:
		slow_mo_bar.value = 1.0

func update_slow_mo_bar(ratio: float):
	slow_mo_bar.value = clamp(ratio, 0.0, 1.0)

func update_music_pill(tier_name: String, bpm: float):
	music_pill.text = "%s · %d BPM" % [tier_name, int(round(bpm))]

func update_hud(score: int, combo: int, multiplier: int):
	score_label.text = str(score)
	if score > _last_score:
		score_label.scale = Vector2(1.18, 1.18)
		var tw = create_tween()
		tw.tween_property(score_label, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_last_score = score

	if combo > 0:
		combo_label.text = "COMBO %d  (x%d)" % [combo, multiplier]
		if multiplier >= 5:
			combo_label.text += " MAX"
			combo_label.modulate = Color(1.0, 0.85, 0.2)
		else:
			combo_label.modulate = Palette.get_accent()
	else:
		combo_label.text = ""

func show_game_over(final_score: int, best_score: int, max_combo: int, is_new_best: bool):
	hud.hide()
	pause_menu.hide()
	final_score_label.text = "SCORE: " + str(final_score)
	game_over_best_label.text = "BEST: %d   •   MAX COMBO: %d" % [best_score, max_combo]
	new_best_badge.visible = is_new_best
	new_best_badge.modulate = Color(1.0, 0.85, 0.25)
	game_over_menu.show()

func update_theme_button(scheme_name: String):
	theme_button.text = "THEME: " + scheme_name.to_upper()

func _on_play_pressed():
	main_menu.hide()
	hud.show()
	start_game.emit()

func _on_theme_pressed():
	change_theme.emit()

func _on_pause_pressed():
	pause_menu.show()
	pause_toggled.emit(true)

func _on_resume_pressed():
	pause_menu.hide()
	pause_toggled.emit(false)

func _on_restart_pressed():
	restart_game.emit()

func _on_main_menu_pressed():
	main_menu_requested.emit()

func _on_skip_tutorial_pressed():
	skip_tutorial.emit()

func _on_replay_tutorial_pressed():
	main_menu.hide()
	hud.show()
	replay_tutorial.emit()

func _cache_base_offsets() -> void:
	var nodes: Array[Control] = [
		score_label, combo_label, music_pill, message_label, slow_mo_bar,
		pause_button, skip_tutorial_button, tutorial_banner,
		title_label, best_score_label, account_button, about_button,
		touch_hint_label, legend_label
	]
	for node in nodes:
		if is_instance_valid(node):
			_base_offsets[node] = Vector2(node.offset_top, node.offset_bottom)

func _apply_safe_area_insets() -> void:
	var win_size: Vector2 = Vector2(DisplayServer.window_get_size())
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if win_size.x <= 0.0 or win_size.y <= 0.0 or vp_size.y <= 0.0:
		apply_safe_area_insets(0.0, 0.0)
		return
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		apply_safe_area_insets(0.0, 0.0)
		return
	var scale_y: float = vp_size.y / win_size.y
	var top_inset: float = clampf(float(safe.position.y) * scale_y, 0.0, 140.0)
	var bottom_px: float = maxf(0.0, win_size.y - float(safe.position.y + safe.size.y))
	var bottom_inset: float = clampf(bottom_px * scale_y, 0.0, 140.0)
	apply_safe_area_insets(top_inset, bottom_inset)

## Shifts top and bottom HUD/menu controls from their base offsets to clear display cutouts and gesture bars.
func apply_safe_area_insets(top_inset: float, bottom_inset: float) -> void:
	if _base_offsets.is_empty():
		_cache_base_offsets()
	var top_nodes: Array[Control] = [
		score_label, combo_label, music_pill, message_label, slow_mo_bar,
		pause_button, skip_tutorial_button, tutorial_banner,
		title_label, best_score_label, account_button, about_button
	]
	for node in top_nodes:
		if is_instance_valid(node) and _base_offsets.has(node):
			var base: Vector2 = _base_offsets[node]
			node.offset_top = base.x + top_inset
			node.offset_bottom = base.y + top_inset
	var bottom_nodes: Array[Control] = [touch_hint_label, legend_label]
	for node in bottom_nodes:
		if is_instance_valid(node) and _base_offsets.has(node):
			var base: Vector2 = _base_offsets[node]
			node.offset_top = base.x - bottom_inset
			node.offset_bottom = base.y - bottom_inset

## Shows or hides the pause menu overlay.
func set_pause_menu_visible(visible_state: bool) -> void:
	pause_menu.visible = visible_state

## Returns true when the game-over menu is currently visible.
func is_game_over_visible() -> bool:
	return game_over_menu.visible

## Returns true when the main menu is currently visible.
func is_main_menu_visible() -> bool:
	return main_menu.visible

## Shows or hides the Main Menu About / Bug Report / Licenses modal.
func set_about_visible(visible_state: bool) -> void:
	if visible_state:
		var ver: String = str(ProjectSettings.get_setting("application/config/version", "0.1.1"))
		about_version_label.text = "v%s · eu.nekrodomos.hexagonshooter · MIT" % ver
		copy_status_label.text = ""
		if not _licenses_populated:
			licenses_text.text = build_licenses_text()
			_licenses_populated = true
	about_modal.visible = visible_state

## Returns true when the About modal is currently visible.
func is_about_visible() -> bool:
	return about_modal.visible

## Shows or hides the Global Leaderboard modal and triggers a refresh when opened.
func set_leaderboard_visible(visible_state: bool) -> void:
	leaderboard_modal.visible = visible_state
	if visible_state:
		leaderboard_signin_button.visible = not ScoreClient.is_signed_in()
		leaderboard_status_label.modulate = Palette.get_accent()
		leaderboard_status_label.text = "LOADING GLOBAL TOP 20..."
		leaderboard_entries_text.text = ""
		leaderboard_my_rank_label.text = ""
		ScoreClient.fetch_leaderboard(20)

## Returns true when the Global Leaderboard modal is currently visible.
func is_leaderboard_visible() -> bool:
	return leaderboard_modal.visible

## Shows or hides the Nekrodomos.EU Account / Browser Sign-In modal.
func set_account_visible(visible_state: bool) -> void:
	account_modal.visible = visible_state
	if visible_state:
		_refresh_account_modal()
	else:
		ScoreClient.cancel_device_sign_in()

## Returns true when the Account modal is currently visible.
func is_account_visible() -> bool:
	return account_modal.visible

## Updates Main Menu account button text and Account modal summary.
func update_account_state(signed_in: bool, handle: String, _global_best: int = 0, _global_rank: int = 0) -> void:
	if signed_in:
		account_button.text = "@" + handle.to_upper()
	else:
		account_button.text = "SIGN IN"
	if account_modal.visible:
		_refresh_account_modal()
	if leaderboard_modal.visible:
		leaderboard_signin_button.visible = not signed_in
	if feedback_modal.visible:
		_refresh_feedback_modal()

## Updates the Game Over card's online verification / rank status line.
func set_game_over_online_status(text: String, color: Color) -> void:
	online_status_label.modulate = color
	online_status_label.text = text

func _refresh_account_modal() -> void:
	server_label.text = "SERVER: " + ScoreClient.get_api_base_url()
	if ScoreClient.is_signed_in():
		var best_str: String = str(ScoreClient.get_global_best())
		var rank_str: String = ("#%d" % ScoreClient.get_global_rank()) if ScoreClient.get_global_rank() > 0 else "UNRANKED"
		account_info_label.text = "SIGNED IN AS @%s\nGLOBAL BEST: %s  (%s)" % [
			ScoreClient.get_handle().to_upper(), best_str, rank_str
		]
		pairing_code_label.hide()
		pairing_hint_label.hide()
		open_browser_button.hide()
		copy_code_button.hide()
		new_code_button.hide()
		sign_in_action_button.hide()
		sign_out_button.show()
		auth_status_label.modulate = Palette.get_accent()
		auth_status_label.text = "ARCADE RUNS AUTO-VERIFY ON GAME OVER"
	else:
		account_info_label.text = "SIGN IN VIA GITHUB TO VERIFY SCORES & SEND IN-APP FEEDBACK."
		sign_out_button.hide()
		if _pending_user_code.is_empty():
			sign_in_action_button.show()
			sign_in_action_button.disabled = false
			pairing_code_label.hide()
			pairing_hint_label.hide()
			open_browser_button.hide()
			copy_code_button.hide()
			new_code_button.hide()
			auth_status_label.text = ""
		else:
			sign_in_action_button.hide()
			pairing_code_label.show()
			pairing_hint_label.text = "ON ANOTHER DEVICE, VISIT:\n" + ScoreClient.get_pending_short_url()
			pairing_hint_label.show()
			open_browser_button.show()
			copy_code_button.show()
			new_code_button.show()
		if not ScoreClient.is_online_auth_supported():
			sign_in_action_button.disabled = true
			auth_status_label.modulate = Color(1.0, 0.85, 0.4)
			auth_status_label.text = "SIGN IN AVAILABLE ON ANDROID & DESKTOP APP"

func _on_leaderboard_pressed() -> void:
	set_leaderboard_visible(true)

func _on_leaderboard_refresh_pressed() -> void:
	set_leaderboard_visible(true)

func _on_leaderboard_signin_pressed() -> void:
	set_leaderboard_visible(false)
	set_account_visible(true)

func _on_close_leaderboard_pressed() -> void:
	set_leaderboard_visible(false)

func _on_account_pressed() -> void:
	set_account_visible(true)

func _on_close_account_pressed() -> void:
	_pending_user_code = ""
	_pending_verify_url = ""
	set_account_visible(false)

func _on_sign_in_action_pressed() -> void:
	_pending_user_code = ""
	_pending_verify_url = ""
	ScoreClient.start_device_sign_in()

func _on_open_browser_pressed() -> void:
	if not _pending_verify_url.is_empty():
		OS.shell_open(_pending_verify_url)

func _on_copy_code_pressed() -> void:
	if not _pending_user_code.is_empty():
		DisplayServer.clipboard_set(_pending_user_code)
		auth_status_label.modulate = Palette.get_accent()
		auth_status_label.text = "PAIRING CODE COPIED TO CLIPBOARD"

func _on_sign_out_pressed() -> void:
	_pending_user_code = ""
	_pending_verify_url = ""
	ScoreClient.sign_out()
	_refresh_account_modal()

func _on_device_flow_started(user_code: String, verification_url: String, _expires_in: int) -> void:
	_pending_user_code = user_code
	_pending_verify_url = verification_url
	_last_countdown_sec = -1
	pairing_code_label.text = user_code
	pairing_code_label.modulate = Color(1.0, 0.88, 0.35)
	pairing_code_label.show()
	pairing_hint_label.text = "ON ANOTHER DEVICE, VISIT:\n" + ScoreClient.get_pending_short_url()
	pairing_hint_label.modulate = Color(0.85, 0.92, 1.0)
	pairing_hint_label.show()
	sign_in_action_button.hide()
	open_browser_button.show()
	copy_code_button.show()
	new_code_button.show()

func _on_device_flow_status(status: String, message: String) -> void:
	if status == "approved":
		_pending_user_code = ""
		_pending_verify_url = ""
		_last_countdown_sec = -1
		auth_status_label.modulate = Color(0.45, 1.0, 0.65)
	elif status == "error" or status == "denied" or status == "expired":
		_pending_user_code = ""
		_pending_verify_url = ""
		_last_countdown_sec = -1
		pairing_code_label.hide()
		pairing_hint_label.hide()
		open_browser_button.hide()
		copy_code_button.hide()
		new_code_button.hide()
		sign_in_action_button.show()
		auth_status_label.modulate = Color(1.0, 0.45, 0.5)
	else:
		auth_status_label.modulate = Palette.get_accent()
	auth_status_label.text = message

func _on_ui_auth_state_changed(signed_in: bool, handle: String) -> void:
	update_account_state(signed_in, handle, ScoreClient.get_global_best(), ScoreClient.get_global_rank())

func _on_leaderboard_loaded(ok: bool, data: Dictionary, error_msg: String) -> void:
	if not leaderboard_modal.visible:
		return
	if not ok:
		leaderboard_status_label.modulate = Color(1.0, 0.55, 0.45)
		leaderboard_status_label.text = error_msg
		leaderboard_entries_text.text = "Could not load global scores.\nPlay offline anytime — your local BEST is saved."
		leaderboard_my_rank_label.text = ""
		return
	var entries: Array = data.get("entries", [])
	var total_players: int = int(data.get("total_players", entries.size()))
	leaderboard_status_label.modulate = Palette.get_accent()
	leaderboard_status_label.text = "%d VERIFIED PLAYERS" % total_players
	if entries.is_empty():
		leaderboard_entries_text.text = "No verified scores yet. Be the first!"
	else:
		var lines: PackedStringArray = []
		for e in entries:
			lines.append("#%02d  %-16s  %7d  (x%d)" % [
				int(e.get("rank", 0)),
				str(e.get("handle", "")),
				int(e.get("score", 0)),
				int(e.get("max_combo", 0)),
			])
		leaderboard_entries_text.text = "\n".join(lines)
	var me: Dictionary = data.get("me", {}) if data.get("me", {}) is Dictionary else {}
	if not me.is_empty():
		var rk: int = int(me.get("rank", 0))
		var rk_txt: String = ("#%d" % rk) if rk > 0 else "UNRANKED"
		leaderboard_my_rank_label.modulate = Color(1.0, 0.88, 0.35)
		leaderboard_my_rank_label.text = "YOU: @%s  •  RANK %s  •  BEST %d" % [
			str(me.get("handle", "")), rk_txt, int(me.get("score", 0))
		]
	else:
		leaderboard_my_rank_label.modulate = Color(0.75, 0.82, 0.95)
		leaderboard_my_rank_label.text = "SIGN IN TO COMPETE ON THE GLOBAL BOARD"

## Builds a lightweight, non-PII diagnostic snapshot for bug reports.
func build_diagnostics_text() -> String:
	var ver: String = str(ProjectSettings.get_setting("application/config/version", "0.1.1"))
	var renderer: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "mobile"))
	var gpu: String = RenderingServer.get_video_adapter_name()
	var win_sz: Vector2i = DisplayServer.window_get_size()
	var vp_sz: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var lines: PackedStringArray = [
		"app_version=%s" % ver,
		"package_id=eu.nekrodomos.hexagonshooter",
		"build_type=%s" % ("debug" if OS.is_debug_build() else "release"),
		"os=%s" % OS.get_name(),
		"arch=%s" % Engine.get_architecture_name(),
		"godot=%s" % Engine.get_version_info().get("string", "4.8"),
		"renderer=%s" % renderer,
		"gpu=%s" % (gpu if not gpu.is_empty() else "unknown"),
		"window_size=%dx%d" % [win_sz.x, win_sz.y],
		"viewport_size=%dx%d" % [int(vp_sz.x), int(vp_sz.y)],
		"dpi=%d" % DisplayServer.screen_get_dpi(),
		"safe_area=(%d,%d,%d,%d)" % [safe.position.x, safe.position.y, safe.size.x, safe.size.y],
		"touchscreen=%s" % str(DisplayServer.is_touchscreen_available()),
	]
	return "\n".join(lines)

## Returns the pre-filled GitHub Issue URL for zero-permission in-app bug reporting.
func build_bug_report_url() -> String:
	var diag: String = build_diagnostics_text()
	return "https://github.com/KasaLahtinen/Hexagon-Shooter/issues/new?template=bug_report.yml&environment=" + diag.uri_encode()

## Returns the pre-filled GitHub Issue URL for gameplay/difficulty feedback.
func build_feedback_url() -> String:
	var ver: String = str(ProjectSettings.get_setting("application/config/version", "0.1.7"))
	var info: String = "v%s, Best %s" % [ver, best_score_label.text.replace("BEST: ", "")]
	return "https://github.com/KasaLahtinen/Hexagon-Shooter/issues/new?template=gameplay_feedback.yml&version=" + info.uri_encode()

## Shows or hides the unified in-app Bug Report & Feedback modal.
func set_feedback_visible(visible_state: bool) -> void:
	feedback_modal.visible = visible_state
	if visible_state:
		_last_created_issue_url = ""
		open_github_fallback_button.text = "OPEN ON GITHUB"
		feedback_status_label.text = ""
		_refresh_feedback_modal()

## Returns true when the Bug Report & Feedback modal is currently visible.
func is_feedback_visible() -> bool:
	return feedback_modal.visible

## Selects the active feedback category ("bug" or "feedback") and updates button highlights.
func set_feedback_category(category: String) -> void:
	var cat: String = "feedback" if category.strip_edges().to_lower() == "feedback" else "bug"
	_feedback_category = cat
	include_diag_check.button_pressed = (cat == "bug")
	_update_feedback_category_styles()

func _update_feedback_category_styles() -> void:
	var accent: Color = Palette.get_accent()
	var muted := Color(0.45, 0.52, 0.65)
	if _feedback_category == "bug":
		_style_button(bug_category_button, accent)
		_style_button(feedback_category_button, muted)
	else:
		_style_button(bug_category_button, muted)
		_style_button(feedback_category_button, accent)

func _refresh_feedback_modal() -> void:
	submit_feedback_button.disabled = false
	if ScoreClient.is_signed_in():
		feedback_identity_label.modulate = Palette.get_accent()
		feedback_identity_label.text = "SENDING IN-APP AS @%s (VERIFIED GITHUB)" % ScoreClient.get_handle().to_upper()
		submit_feedback_button.text = "SEND REPORT"
	else:
		feedback_identity_label.modulate = Color(1.0, 0.88, 0.45)
		feedback_identity_label.text = "SIGN IN VIA GITHUB TO SEND IN-APP, OR USE OPEN ON GITHUB."
		submit_feedback_button.text = "SIGN IN TO SEND"

func _on_submit_feedback_pressed() -> void:
	if not ScoreClient.is_signed_in():
		set_feedback_visible(false)
		set_about_visible(false)
		set_account_visible(true)
		return
	var title_txt: String = feedback_title_input.text.strip_edges()
	var msg_txt: String = feedback_message_input.text.strip_edges()
	var local_err: String = ScoreClient.validate_feedback_locally(_feedback_category, title_txt, msg_txt)
	if local_err == "title_length":
		feedback_status_label.modulate = Color(1.0, 0.45, 0.5)
		feedback_status_label.text = "SUMMARY MUST BE 4-100 CHARACTERS."
		return
	if local_err == "message_length":
		feedback_status_label.modulate = Color(1.0, 0.45, 0.5)
		feedback_status_label.text = "DETAILS MUST BE 10-2000 CHARACTERS."
		return
	var diag: String = build_diagnostics_text() if include_diag_check.button_pressed else ""
	submit_feedback_button.disabled = true
	feedback_status_label.modulate = Palette.get_accent()
	feedback_status_label.text = "SENDING TO GITHUB ISSUES..."
	ScoreClient.submit_feedback(_feedback_category, title_txt, msg_txt, diag)

func _on_feedback_submitted(ok: bool, result: Dictionary) -> void:
	submit_feedback_button.disabled = false
	if not feedback_modal.visible:
		return
	if ok:
		var num: int = int(result.get("issue_number", 0))
		_last_created_issue_url = str(result.get("issue_url", ""))
		feedback_title_input.text = ""
		feedback_message_input.text = ""
		feedback_status_label.modulate = Color(0.45, 1.0, 0.65)
		feedback_status_label.text = "SENT! GITHUB ISSUE #%d CREATED." % num if num > 0 else "SENT! THANK YOU."
		if num > 0 and not _last_created_issue_url.is_empty():
			open_github_fallback_button.text = "VIEW ISSUE #%d" % num
	else:
		var reason: String = str(result.get("reason", "network_error"))
		feedback_status_label.modulate = Color(1.0, 0.45, 0.5)
		if reason == "session_expired":
			feedback_status_label.text = "SESSION EXPIRED · PLEASE SIGN IN AGAIN."
			_refresh_feedback_modal()
		elif reason == "rate_limited":
			feedback_status_label.text = "RATE LIMITED · TRY AGAIN LATER OR OPEN ON GITHUB."
		elif reason == "feedback_unconfigured":
			feedback_status_label.text = "IN-APP BRIDGE PENDING SETUP · USE OPEN ON GITHUB."
		else:
			feedback_status_label.text = "SEND FAILED (%s) · USE OPEN ON GITHUB." % reason.to_upper()

func _on_open_github_fallback_pressed() -> void:
	if not _last_created_issue_url.is_empty():
		OS.shell_open(_last_created_issue_url)
		return
	DisplayServer.clipboard_set(build_diagnostics_text())
	feedback_status_label.modulate = Color(1.0, 0.88, 0.4)
	feedback_status_label.text = "DIAGNOSTICS COPIED · OPENING GITHUB..."
	OS.shell_open(build_feedback_url() if _feedback_category == "feedback" else build_bug_report_url())

func _on_close_feedback_pressed() -> void:
	set_feedback_visible(false)

## Returns the Buy Me a Beer (buymeacoffee.com) support URL opened by the About modal's support button.
func build_support_url() -> String:
	return SUPPORT_URL

## Builds combined Hexagon Shooter, asset, and Godot Engine third-party license text.
func build_licenses_text() -> String:
	var parts: PackedStringArray = [
		"Hexagon Shooter — MIT License\nCopyright (c) 2025-2026 Kasa Lahtinen (nekrodomos.eu)",
		"Audio: 100% procedural GDScript DSP synthesis (MIT).\nVisual Assets: Vectorized SVGs & theme artwork (CC0-1.0).",
		"=== GODOT ENGINE LICENSE ===\n" + Engine.get_license_text(),
		"=== BUNDLED THIRD-PARTY COMPONENTS ===",
	]
	for info in Engine.get_copyright_info():
		var comp_name: String = str(info.get("name", ""))
		var comp_parts: Array = info.get("parts", [])
		var lic_names: PackedStringArray = []
		for p in comp_parts:
			var lic: String = str(p.get("license", ""))
			if not lic.is_empty() and not lic_names.has(lic):
				lic_names.append(lic)
		if not comp_name.is_empty():
			parts.append("- %s (%s)" % [comp_name, ", ".join(lic_names)])
	return "\n\n".join(parts)

func _on_about_pressed() -> void:
	set_about_visible(true)

func _on_close_about_pressed() -> void:
	set_about_visible(false)

func _on_copy_diag_pressed() -> void:
	DisplayServer.clipboard_set(build_diagnostics_text())
	copy_status_label.modulate = Palette.get_accent()
	copy_status_label.text = "DIAGNOSTICS COPIED TO CLIPBOARD"

func _on_report_bug_pressed() -> void:
	set_feedback_visible(true)

func _on_support_pressed() -> void:
	copy_status_label.modulate = Color(1.0, 0.87, 0.0)
	copy_status_label.text = "OPENING BUY ME A BEER IN BROWSER..."
	OS.shell_open(build_support_url())

func _unhandled_input(event: InputEvent) -> void:
	var is_back_key: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_BACK
	if is_back_key or event.is_action_pressed("ui_cancel"):
		var parent := get_parent()
		if parent and parent.has_method("handle_back_request"):
			parent.handle_back_request()
			get_viewport().set_input_as_handled()
