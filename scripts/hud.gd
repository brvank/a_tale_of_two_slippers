extends CanvasLayer
## Kid-friendly high-contrast HUD displaying active level/difficulty, shift or endless round status,
## Traffic Permit badges, Box Shake charges, Traffic Cone timer, Help icon dialog,
## Android multi-touch controls, and storybook result popup.

@onready var top_left_card: PanelContainer = $MarginContainer/TopLeftCard
@onready var bottom_left_card: PanelContainer = $MarginContainer/BottomLeftCard
@onready var level_label: Label = $MarginContainer/TopLeftCard/TopLeft/LevelLabel
@onready var round_label: Label = $MarginContainer/TopLeftCard/TopLeft/RoundLabel
@onready var strikes_label: Label = $MarginContainer/TopLeftCard/TopLeft/StrikesLabel
@onready var strike_pips: HBoxContainer = $MarginContainer/TopLeftCard/TopLeft/StrikePips
@onready var help_btn: Button = $MarginContainer/TopButtonsRow/HelpButton
@onready var hud_sound_btn: Button = $MarginContainer/TopButtonsRow/SoundButton
@onready var hud_menu_btn: Button = $MarginContainer/TopButtonsRow/HudMenuButton
@onready var shake_bar: ProgressBar = $MarginContainer/BottomLeftCard/BottomLeft/ShakeBar
@onready var shake_label: Label = $MarginContainer/BottomLeftCard/BottomLeft/ShakeLabel
@onready var cone_label: Label = $MarginContainer/BottomLeftCard/BottomLeft/ConeLabel
@onready var touch_controls: Control = $TouchControls
@onready var reticle_dot: ColorRect = $CenterReticle/Dot
@onready var prompt_label: Label = $CenterReticle/PromptLabel
@onready var toast_panel: PanelContainer = $ToastPanel
@onready var toast_label: Label = $ToastPanel/ToastLabel
@onready var result_panel: PanelContainer = $ResultPanel
@onready var result_title: Label = $ResultPanel/VBox/ResultTitle
@onready var result_stars: Label = $ResultPanel/VBox/ResultStars
@onready var result_subtitle: Label = $ResultPanel/VBox/ResultSubtitle
@onready var lives_info_label: Label = $ResultPanel/VBox/LivesInfoLabel
@onready var watch_ad_button: Button = $ResultPanel/VBox/WatchAdButton
@onready var next_level_button: Button = $ResultPanel/VBox/NextLevelButton
@onready var restart_button: Button = $ResultPanel/VBox/RestartButton
@onready var menu_button: Button = $ResultPanel/VBox/MenuButton
@onready var pause_modal: Control = $PauseModal
@onready var pause_panel: PanelContainer = $PauseModal/Center/Panel
@onready var pause_info: Label = $PauseModal/Center/Panel/VBox/PauseInfo
@onready var pause_resume_btn: Button = $PauseModal/Center/Panel/VBox/PauseResumeBtn
@onready var pause_help_btn: Button = $PauseModal/Center/Panel/VBox/PauseHelpBtn
@onready var pause_restart_btn: Button = $PauseModal/Center/Panel/VBox/PauseRestartBtn
@onready var pause_menu_btn: Button = $PauseModal/Center/Panel/VBox/PauseMenuBtn
@onready var help_dialog: Control = $HelpDialog

var _toast_timer: float = 0.0
var _anim_time: float = 0.0
var _player: Node = null
var _pip_ok_style: StyleBoxFlat
var _pip_used_style: StyleBoxFlat
var _opened_help_from_pause: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	prompt_label.text = ""
	toast_panel.visible = false
	result_panel.visible = false
	next_level_button.visible = false

	_apply_hud_theme()

	if level_label:
		level_label.text = "%s • %s" % [GameManager.get_current_level_name(), GameManager.get_difficulty_name()]

	GameManager.strike_changed.connect(_on_strike_changed)
	GameManager.car_flagged.connect(_on_car_flagged)
	GameManager.round_started.connect(_on_round_started)
	GameManager.round_solved.connect(_on_round_solved)
	GameManager.target_swapped.connect(_on_target_swapped)
	GameManager.level_won.connect(_on_level_won)
	GameManager.level_lost.connect(_on_level_lost)
	GameManager.touch_controls_changed.connect(_on_touch_controls_changed)
	GameManager.lives_changed.connect(_on_lives_changed)
	GameManager.life_timer_updated.connect(_on_life_timer_updated)
	GameManager.session_resumed.connect(_on_session_resumed)
	AdManager.ad_state_changed.connect(_refresh_result_lives_ui)
	AdManager.reward_granted.connect(_on_ad_reward_granted)
	AdManager.ad_failed.connect(_on_ad_failed)
	MusicPlayer.mute_changed.connect(_on_mute_changed)

	help_btn.pressed.connect(_on_help_pressed)
	hud_sound_btn.pressed.connect(func() -> void: MusicPlayer.toggle_mute())
	hud_menu_btn.pressed.connect(_open_pause_menu)
	watch_ad_button.pressed.connect(_on_watch_ad_pressed)
	next_level_button.pressed.connect(_on_next_level_pressed)
	restart_button.pressed.connect(_on_restart_pressed)
	menu_button.pressed.connect(_on_menu_pressed)
	if pause_resume_btn:
		pause_resume_btn.pressed.connect(_close_pause_menu)
	if pause_help_btn:
		pause_help_btn.pressed.connect(_on_pause_help_pressed)
	if pause_restart_btn:
		pause_restart_btn.pressed.connect(_on_restart_pressed)
	if pause_menu_btn:
		pause_menu_btn.pressed.connect(_on_menu_pressed)

	if help_dialog and help_dialog.has_signal("closed"):
		help_dialog.closed.connect(_on_help_closed)

	_setup_touch_controls()
	_on_mute_changed(MusicPlayer.is_muted)
	_on_strike_changed(GameManager.strikes, GameManager.max_strikes)
	_refresh_touch_layout()


func _exit_tree() -> void:
	if get_tree() and get_tree().paused:
		get_tree().paused = false


func _apply_hud_theme() -> void:
	if top_left_card:
		top_left_card.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.09, 0.14, 0.27, 0.86), Color(0.4, 0.88, 1.0, 0.95), 16, 3, 14, 10)
		)
	if bottom_left_card:
		bottom_left_card.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.09, 0.14, 0.27, 0.86), Color(1.0, 0.8, 0.3, 0.95), 16, 3, 14, 10)
		)
	if toast_panel:
		toast_panel.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.11, 0.17, 0.32, 0.94), Color(1.0, 0.84, 0.3, 1.0), 16, 3, 16, 8)
		)
	if result_panel:
		result_panel.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.11, 0.17, 0.33, 0.96), Color(1.0, 0.84, 0.28, 1.0), 22, 4, 24, 20)
		)

	if shake_bar:
		shake_bar.add_theme_stylebox_override(
			"background",
			UIStyler.make_panel_style(Color(0.18, 0.25, 0.4, 1.0), Color(0.5, 0.65, 0.85, 0.8), 8, 2, 0, 0)
		)
		shake_bar.add_theme_stylebox_override(
			"fill",
			UIStyler.make_panel_style(Color(0.24, 0.9, 0.74, 1.0), Color(0.8, 1.0, 0.95, 1.0), 8, 1, 0, 0)
		)

	_pip_ok_style = UIStyler.make_panel_style(Color(0.24, 0.86, 0.56, 1.0), Color.WHITE, 8, 2, 0, 0)
	_pip_used_style = UIStyler.make_panel_style(Color(0.92, 0.28, 0.34, 1.0), Color(1.0, 0.78, 0.78, 1.0), 8, 2, 0, 0)

	UIStyler.style_button(help_btn, Color(0.16, 0.58, 0.86), Color(1.0, 0.90, 0.42), 20, 2)
	UIStyler.style_button(hud_menu_btn, Color(0.84, 0.52, 0.14), Color(1.0, 0.9, 0.45), 12, 2)
	UIStyler.style_button(watch_ad_button, Color(0.18, 0.74, 0.42), Color(1.0, 0.92, 0.42), 14, 3)
	UIStyler.style_button(next_level_button, Color(0.18, 0.74, 0.46), Color(0.85, 1.0, 0.9), 14, 2)
	UIStyler.style_button(restart_button, Color(0.2, 0.56, 0.88), Color(0.82, 0.94, 1.0), 14, 2)
	UIStyler.style_button(menu_button, Color(0.86, 0.36, 0.42), Color(1.0, 0.84, 0.86), 14, 2)
	if pause_panel:
		pause_panel.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.07, 0.13, 0.28, 0.98), Color(0.32, 0.92, 1.0, 1.0), 22, 4, 24, 20)
		)
	UIStyler.style_button(pause_resume_btn, Color(0.16, 0.76, 0.44), Color(1.0, 0.92, 0.42), 16, 3)
	UIStyler.style_button(pause_help_btn, Color(0.18, 0.58, 0.88), Color(0.82, 0.94, 1.0), 14, 2)
	UIStyler.style_button(pause_restart_btn, Color(0.88, 0.56, 0.14), Color(1.0, 0.92, 0.55), 14, 2)
	UIStyler.style_button(pause_menu_btn, Color(0.76, 0.28, 0.36), Color(1.0, 0.84, 0.86), 14, 2)


func _setup_touch_controls() -> void:
	if not touch_controls:
		return
	if touch_controls.has_method("set_blocked_controls"):
		touch_controls.call("set_blocked_controls", [help_btn, hud_sound_btn, hud_menu_btn])
	touch_controls.move_vector_changed.connect(func(vec: Vector2) -> void:
		if _player and _player.has_method("set_touch_move_vector"):
			_player.call("set_touch_move_vector", vec)
	)
	touch_controls.look_delta.connect(func(d: Vector2) -> void:
		if _player and _player.has_method("apply_touch_look"):
			_player.call("apply_touch_look", d)
	)
	touch_controls.inspect_toggled.connect(func(active: bool) -> void:
		if _player and _player.has_method("set_touch_focusing"):
			_player.call("set_touch_focusing", active)
	)
	touch_controls.shake_pressed.connect(func() -> void:
		if _player and _player.has_method("trigger_shake_action"):
			_player.call("trigger_shake_action")
	)
	touch_controls.cone_pressed.connect(func() -> void:
		if _player and _player.has_method("trigger_cone_action"):
			_player.call("trigger_cone_action")
	)
	touch_controls.interact_pressed.connect(func() -> void:
		if _player and _player.has_method("trigger_interact_action"):
			_player.call("trigger_interact_action")
	)


func set_player(player: Node) -> void:
	_player = player


func _process(delta: float) -> void:
	_anim_time += delta
	_update_round_header()
	_update_shake_ui()
	var cone_deployed := _update_cone_ui()
	if touch_controls and touch_controls.visible and _player:
		var p_prompt := ""
		if _player.has_method("get_current_prompt"):
			p_prompt = str(_player.call("get_current_prompt"))
		touch_controls.call("update_action_states", p_prompt, GameManager.shake_charges, GameManager.can_shake_box(), cone_deployed)

	UIStyler.apply_breathing(help_btn, _anim_time, 0.036, 2.8, 0.0)
	if toast_panel and toast_panel.visible:
		UIStyler.apply_breathing(toast_panel, _anim_time, 0.022, 3.2, 0.5)
	if pause_modal and pause_modal.visible and pause_resume_btn:
		UIStyler.apply_breathing(pause_resume_btn, _anim_time, 0.028, 2.8, 0.0)
	if result_panel and result_panel.visible:
		UIStyler.apply_breathing(next_level_button, _anim_time, 0.028, 2.8, 0.0)
		UIStyler.apply_breathing(restart_button, _anim_time, 0.022, 2.6, 0.9)
	if reticle_dot and not prompt_label.text.is_empty():
		UIStyler.apply_breathing(reticle_dot, _anim_time, 0.16, 4.2, 0.0)
	elif reticle_dot:
		reticle_dot.scale = Vector2.ONE

	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0:
			toast_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if help_dialog and help_dialog.visible:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_P and not GameManager.is_level_resolved:
			if pause_modal and pause_modal.visible:
				_close_pause_menu()
			else:
				_open_pause_menu()
			return
		if event.keycode == KEY_ESCAPE and pause_modal and pause_modal.visible:
			get_viewport().set_input_as_handled()
			_close_pause_menu()
			return
		if event.keycode == KEY_F1 or event.keycode == KEY_H:
			_on_help_pressed()
			return
		if event.keycode == KEY_V:
			MusicPlayer.toggle_mute()
			show_toast("Audio: OFF" if MusicPlayer.is_muted else "Audio: ON", Color(0.7, 0.95, 1.0))
			return

		if result_panel.visible:
			if event.keycode == KEY_R:
				_on_restart_pressed()
			elif event.keycode == KEY_N and next_level_button.visible:
				_on_next_level_pressed()
			elif event.keycode == KEY_M:
				_on_menu_pressed()
		elif event.keycode == KEY_M and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			_on_menu_pressed()


func set_interact_prompt(prompt: String) -> void:
	var display_prompt := prompt
	if GameManager.touch_controls_enabled and display_prompt.begins_with("[E] "):
		display_prompt = display_prompt.substr(4)
	prompt_label.text = display_prompt
	if reticle_dot:
		var active := not prompt.is_empty()
		reticle_dot.color = Color(0.45, 0.98, 1.0, 1.0) if active else Color(1.0, 1.0, 1.0, 0.92)
		reticle_dot.size = Vector2(10, 10) if active else Vector2(6, 6)
		reticle_dot.position = -reticle_dot.size * 0.5


func show_toast(message: String, color: Color = Color(1.0, 0.92, 0.45, 1.0)) -> void:
	toast_label.text = message
	toast_label.add_theme_color_override("font_color", color)
	if toast_panel:
		toast_panel.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.11, 0.17, 0.32, 0.94), color, 16, 3, 16, 8)
		)
	toast_panel.visible = true
	_toast_timer = 2.6


func _update_round_header() -> void:
	if not round_label:
		return
	if GameManager.game_mode == GameManager.GameMode.ENDLESS:
		round_label.text = "Endless #%d • Time: %.0fs • Score: %d" % [
			GameManager.cases_solved + 1,
			GameManager.endless_time_left,
			GameManager.score
		]
	else:
		round_label.text = "Round %d / %d • Score: %d" % [
			GameManager.current_round,
			GameManager.total_rounds,
			GameManager.score
		]


func _update_shake_ui() -> void:
	var cd := GameManager.shake_cooldown
	var rem := GameManager.shake_timer
	var charges := GameManager.shake_charges
	var max_c := GameManager.max_shake_charges

	if charges <= 0:
		shake_bar.value = 0.0
		shake_label.text = "Shake Box (0/%d) — Empty" % max_c
	elif rem <= 0.0:
		shake_bar.value = 100.0
		shake_label.text = "Shake Box (%d/%d) — Ready!" % [charges, max_c]
	else:
		shake_bar.value = clampf((1.0 - (rem / maxf(cd, 0.01))) * 100.0, 0.0, 100.0)
		shake_label.text = "Shake Box (%d/%d) — %.0fs" % [charges, max_c, ceil(rem)]


func _update_cone_ui() -> bool:
	if not cone_label or _player == null or not _player.has_method("get_cone_status"):
		return false
	var status: Dictionary = _player.call("get_cone_status")
	var deployed := bool(status["deployed"])
	if deployed:
		cone_label.text = "Stop Cone — Stopping Cars (%.0fs)" % ceil(float(status["remaining"]))
	else:
		cone_label.text = "Stop Cone — Ready"
	return deployed


func _refresh_touch_layout() -> void:
	var touch_on := GameManager.touch_controls_enabled
	var help_open := help_dialog != null and help_dialog.visible
	var pause_open := pause_modal != null and pause_modal.visible
	if touch_controls:
		touch_controls.visible = touch_on and not GameManager.is_level_resolved and not help_open and not pause_open
		if not touch_controls.visible and touch_controls.has_method("reset_state"):
			touch_controls.call("reset_state")

	if bottom_left_card:
		bottom_left_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if touch_on else Control.SIZE_SHRINK_BEGIN


func _on_touch_controls_changed(_enabled: bool) -> void:
	_refresh_touch_layout()


func _open_pause_menu() -> void:
	if GameManager.is_level_resolved or not pause_modal or pause_modal.visible:
		return
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pause_info:
		var mode_str := "Endless #%d" % (GameManager.cases_solved + 1) if GameManager.game_mode == GameManager.GameMode.ENDLESS else "Round %d / %d" % [GameManager.current_round, GameManager.total_rounds]
		pause_info.text = "%s  •  %s  •  Score: %d" % [
			GameManager.get_current_level_name(),
			mode_str,
			GameManager.score
		]
	pause_modal.visible = true
	_refresh_touch_layout()


func _close_pause_menu() -> void:
	if pause_modal:
		pause_modal.visible = false
	get_tree().paused = false
	_refresh_touch_layout()
	if not GameManager.touch_controls_enabled and not GameManager.is_level_resolved:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_pause_help_pressed() -> void:
	if not help_dialog or help_dialog.visible:
		return
	_opened_help_from_pause = true
	if pause_modal:
		pause_modal.visible = false
	help_dialog.call("open_dialog")
	_refresh_touch_layout()


func _on_help_pressed() -> void:
	if not help_dialog or help_dialog.visible:
		return
	_opened_help_from_pause = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	help_dialog.call("open_dialog")
	_refresh_touch_layout()


func _on_help_closed() -> void:
	if _opened_help_from_pause:
		_opened_help_from_pause = false
		if pause_modal:
			pause_modal.visible = true
		_refresh_touch_layout()
		return
	get_tree().paused = false
	_refresh_touch_layout()
	if not GameManager.touch_controls_enabled and not GameManager.is_level_resolved:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_mute_changed(muted: bool) -> void:
	if not hud_sound_btn:
		return
	hud_sound_btn.text = "Audio: OFF" if muted else "Audio: ON"
	UIStyler.style_button(
		hud_sound_btn,
		Color(0.58, 0.28, 0.34) if muted else Color(0.18, 0.68, 0.56),
		Color(1.0, 0.9, 0.45),
		12,
		2
	)


func _on_strike_changed(current_strikes: int, max_strikes: int) -> void:
	var remaining := maxi(0, max_strikes - current_strikes)
	strikes_label.text = "Tries Left: %d / %d" % [remaining, max_strikes]
	if strike_pips:
		var pips := strike_pips.get_children()
		for i in pips.size():
			var pip := pips[i] as Panel
			if pip:
				pip.add_theme_stylebox_override("panel", _pip_used_style if i < current_strikes else _pip_ok_style)


func _on_car_flagged(_car: Node3D, is_correct: bool) -> void:
	if not is_correct:
		show_toast("Oops! Wrong car! (%d/%d tries used)" % [GameManager.strikes, GameManager.max_strikes], Color(1.0, 0.42, 0.42))


func _on_round_started(round_num: int, _total: int, modifier_text: String) -> void:
	if round_num > 1 and not modifier_text.is_empty():
		show_toast(modifier_text, Color(0.5, 0.94, 1.0))


func _on_round_solved(_round_num: int, points_earned: int) -> void:
	var extra := " (+40s!)" if GameManager.game_mode == GameManager.GameMode.ENDLESS else ""
	show_toast("You Found It! +%d pts%s" % [points_earned, extra], Color(0.42, 1.0, 0.62))


func _on_target_swapped(_new_car: Node3D) -> void:
	show_toast("Whoa! The slipper hopped to a nearby car!", Color(1.0, 0.56, 0.96))


func _on_level_won(summary: Dictionary) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_touch_layout()
	var stars := int(summary["stars"])
	result_stars.text = "★".repeat(stars) + "☆".repeat(3 - stars)
	result_stars.visible = true
	result_title.text = "You Won! Slipper Found!" if GameManager.has_next_level() else "Amazing! All Levels Won!"

	var lines: Array[String] = [
		"Score: %d  |  Time: %.0fs  |  Mistakes: %d" % [
			int(summary["score"]),
			float(summary["elapsed"]),
			int(summary["strikes"])
		]
	]
	if int(summary["zero_strike_bonus"]) > 0:
		lines.append("+300 No-Mistakes Bonus!")
	if int(summary["no_shake_bonus"]) > 0:
		lines.append("+400 No-Shake Master Bonus!")
	result_subtitle.text = "\n".join(lines)

	next_level_button.text = "Next Level ▶" if GameManager.has_next_level() else "Play From Level 1"
	next_level_button.visible = true
	_refresh_result_lives_ui()
	result_panel.visible = true


func _on_level_lost(summary: Dictionary) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_touch_layout()
	result_stars.visible = false
	if int(summary["mode"]) == GameManager.GameMode.ENDLESS:
		result_title.text = "Time's Up!"
		result_subtitle.text = "Cars Found: %d  |  Score: %d" % [
			int(summary["cases_solved"]),
			int(summary["score"])
		]
	else:
		result_title.text = "Out of Tries!"
		result_subtitle.text = "Cars Found: %d / 3  |  Score: %d" % [
			int(summary["cases_solved"]),
			int(summary["score"])
		]
	next_level_button.visible = false
	_refresh_result_lives_ui()
	result_panel.visible = true


func _on_next_level_pressed() -> void:
	if not GameManager.can_start_game():
		_refresh_result_lives_ui()
		show_toast("Out of lives! Watch an ad (+3) or wait for timer.", Color(1.0, 0.55, 0.42))
		return
	get_tree().paused = false
	GameManager.advance_to_next_level()


func _on_restart_pressed() -> void:
	if not GameManager.can_start_game():
		_refresh_result_lives_ui()
		show_toast("Out of lives! Watch an ad (+3) or wait for timer.", Color(1.0, 0.55, 0.42))
		return
	if pause_modal:
		pause_modal.visible = false
	get_tree().paused = false
	GameManager.reset_level()


func _on_watch_ad_pressed() -> void:
	AdManager.show_rewarded_ad()
	_refresh_result_lives_ui()


func _on_lives_changed(_current: int, _max_lives: int) -> void:
	_refresh_result_lives_ui()


func _on_life_timer_updated(_seconds_remaining: float) -> void:
	if pause_modal and pause_modal.visible and pause_resume_btn:
		UIStyler.apply_breathing(pause_resume_btn, _anim_time, 0.028, 2.8, 0.0)
	if result_panel and result_panel.visible:
		_refresh_result_lives_ui()


func _on_ad_reward_granted(amount: int, item_name: String) -> void:
	_refresh_result_lives_ui()
	show_toast("+%d %s restored!" % [amount, item_name], Color(0.42, 1.0, 0.62))


func _on_ad_failed(reason: String) -> void:
	_refresh_result_lives_ui()
	show_toast(reason, Color(1.0, 0.55, 0.42))


func _refresh_result_lives_ui() -> void:
	var cur := GameManager.lives
	var max_l := GameManager.max_lives
	var hearts: PackedStringArray = []
	for i in max_l:
		hearts.append("♥" if i < cur else "♡")
	if lives_info_label:
		if cur >= max_l:
			lives_info_label.text = "Lives: %s (%d/%d)" % [" ".join(hearts), cur, max_l]
		else:
			var timer_str := GameManager.format_life_timer(GameManager.get_next_life_remaining_seconds())
			lives_info_label.text = "Lives: %s (%d/%d)  •  Next life in %s" % [" ".join(hearts), cur, max_l, timer_str]
	if watch_ad_button:
		watch_ad_button.visible = cur < max_l
		watch_ad_button.disabled = (not AdManager.is_sdk_supported()) or AdManager.is_showing
		watch_ad_button.text = "Watching Ad..." if AdManager.is_showing else "Watch Ad (+3 Lives)"


func _on_session_resumed() -> void:
	_on_mute_changed(MusicPlayer.is_muted)
	_refresh_touch_layout()
	if touch_controls and touch_controls.has_method("reset_inputs"):
		touch_controls.call("reset_inputs")


func _on_menu_pressed() -> void:
	if pause_modal:
		pause_modal.visible = false
	get_tree().paused = false
	if GameManager.is_in_gameplay and not GameManager.is_level_resolved:
		GameManager.suspend_to_menu()
	else:
		GameManager.return_to_menu()
