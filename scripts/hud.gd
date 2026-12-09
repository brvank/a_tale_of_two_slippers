extends CanvasLayer
## Kid-friendly high-contrast HUD displaying active level/difficulty, shift or endless round status,
## Traffic Permit badges, Box Shake charges + range, Traffic Cone timer, and storybook result popup.

@onready var top_left_card: PanelContainer = $MarginContainer/TopLeftCard
@onready var top_right_card: PanelContainer = $MarginContainer/TopRightCard
@onready var bottom_left_card: PanelContainer = $MarginContainer/BottomLeftCard
@onready var level_label: Label = $MarginContainer/TopLeftCard/TopLeft/LevelLabel
@onready var round_label: Label = $MarginContainer/TopLeftCard/TopLeft/RoundLabel
@onready var strikes_label: Label = $MarginContainer/TopLeftCard/TopLeft/StrikesLabel
@onready var strike_pips: HBoxContainer = $MarginContainer/TopLeftCard/TopLeft/StrikePips
@onready var shake_bar: ProgressBar = $MarginContainer/BottomLeftCard/BottomLeft/ShakeBar
@onready var shake_label: Label = $MarginContainer/BottomLeftCard/BottomLeft/ShakeLabel
@onready var cone_label: Label = $MarginContainer/BottomLeftCard/BottomLeft/ConeLabel
@onready var reticle_dot: ColorRect = $CenterReticle/Dot
@onready var prompt_label: Label = $CenterReticle/PromptLabel
@onready var toast_panel: PanelContainer = $ToastPanel
@onready var toast_label: Label = $ToastPanel/ToastLabel
@onready var result_panel: PanelContainer = $ResultPanel
@onready var result_title: Label = $ResultPanel/VBox/ResultTitle
@onready var result_stars: Label = $ResultPanel/VBox/ResultStars
@onready var result_subtitle: Label = $ResultPanel/VBox/ResultSubtitle
@onready var next_level_button: Button = $ResultPanel/VBox/NextLevelButton
@onready var restart_button: Button = $ResultPanel/VBox/RestartButton
@onready var menu_button: Button = $ResultPanel/VBox/MenuButton

var _toast_timer: float = 0.0
var _player: Node = null
var _pip_ok_style: StyleBoxFlat
var _pip_used_style: StyleBoxFlat


func _ready() -> void:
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

	next_level_button.pressed.connect(_on_next_level_pressed)
	restart_button.pressed.connect(_on_restart_pressed)
	menu_button.pressed.connect(_on_menu_pressed)

	_on_strike_changed(GameManager.strikes, GameManager.max_strikes)


func _apply_hud_theme() -> void:
	if top_left_card:
		top_left_card.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.09, 0.14, 0.27, 0.86), Color(0.4, 0.88, 1.0, 0.95), 16, 3, 14, 10)
		)
	if top_right_card:
		top_right_card.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.09, 0.14, 0.27, 0.82), Color(0.55, 0.78, 1.0, 0.85), 14, 2, 12, 8)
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

	UIStyler.style_button(next_level_button, Color(0.18, 0.74, 0.46), Color(0.85, 1.0, 0.9), 14, 2)
	UIStyler.style_button(restart_button, Color(0.2, 0.56, 0.88), Color(0.82, 0.94, 1.0), 14, 2)
	UIStyler.style_button(menu_button, Color(0.86, 0.36, 0.42), Color(1.0, 0.84, 0.86), 14, 2)


func set_player(player: Node) -> void:
	_player = player


func _process(delta: float) -> void:
	_update_round_header()
	_update_shake_ui()
	_update_cone_ui()
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0:
			toast_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_V:
			MusicPlayer.toggle_mute()
			show_toast("Music: OFF" if MusicPlayer.is_muted else "Music: ON", Color(0.7, 0.95, 1.0))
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
	prompt_label.text = prompt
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
		round_label.text = "Endless Case #%d • Time: %.1fs • Score: %d" % [
			GameManager.cases_solved + 1,
			GameManager.endless_time_left,
			GameManager.score
		]
	else:
		round_label.text = "Shift %d / %d • Score: %d" % [
			GameManager.current_round,
			GameManager.total_rounds,
			GameManager.score
		]


func _update_shake_ui() -> void:
	var cd := GameManager.shake_cooldown
	var rem := GameManager.shake_timer
	var charges := GameManager.shake_charges
	var max_c := GameManager.max_shake_charges
	var range_m := GameManager.get_shake_range()

	if charges <= 0:
		shake_bar.value = 0.0
		shake_label.text = "[SPACE] Shake Box (0/%d) — Empty" % max_c
	elif rem <= 0.0:
		shake_bar.value = 100.0
		shake_label.text = "[SPACE] Shake Box (%d/%d) — Ready (<=%.0fm)" % [charges, max_c, range_m]
	else:
		shake_bar.value = clampf((1.0 - (rem / maxf(cd, 0.01))) * 100.0, 0.0, 100.0)
		shake_label.text = "[SPACE] Shake Box (%d/%d) — %.1fs" % [charges, max_c, rem]


func _update_cone_ui() -> void:
	if not cone_label or _player == null or not _player.has_method("get_cone_status"):
		return
	var status: Dictionary = _player.call("get_cone_status")
	if bool(status["deployed"]):
		cone_label.text = "[Q] Recall Cone — Active (%.1fs)" % float(status["remaining"])
	else:
		cone_label.text = "[Q] Traffic Cone — Ready"


func _on_strike_changed(current_strikes: int, max_strikes: int) -> void:
	var remaining := maxi(0, max_strikes - current_strikes)
	strikes_label.text = "Traffic Permits Left: %d / %d" % [remaining, max_strikes]
	if strike_pips:
		var pips := strike_pips.get_children()
		for i in pips.size():
			var pip := pips[i] as Panel
			if pip:
				pip.add_theme_stylebox_override("panel", _pip_used_style if i < current_strikes else _pip_ok_style)


func _on_car_flagged(_car: Node3D, is_correct: bool) -> void:
	if not is_correct:
		show_toast("Wrong car! Strike %d/%d" % [GameManager.strikes, GameManager.max_strikes], Color(1.0, 0.42, 0.42))


func _on_round_started(round_num: int, _total: int, modifier_text: String) -> void:
	if round_num > 1 and not modifier_text.is_empty():
		show_toast(modifier_text, Color(0.5, 0.94, 1.0))


func _on_round_solved(_round_num: int, points_earned: int) -> void:
	var extra := " (+40s!)" if GameManager.game_mode == GameManager.GameMode.ENDLESS else ""
	show_toast("Case Solved! +%d pts%s" % [points_earned, extra], Color(0.42, 1.0, 0.62))


func _on_target_swapped(_new_car: Node3D) -> void:
	show_toast("Magical Shift! Right slipper hopped to a nearby car!", Color(1.0, 0.56, 0.96))


func _on_level_won(summary: Dictionary) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var stars := int(summary["stars"])
	result_stars.text = "★".repeat(stars) + "☆".repeat(3 - stars)
	result_stars.visible = true
	result_title.text = "Shift Complete!" if GameManager.has_next_level() else "All Shifts Mastered!"

	var lines: Array[String] = [
		"Score: %d  |  Time: %.1fs  |  Strikes: %d" % [
			int(summary["score"]),
			float(summary["elapsed"]),
			int(summary["strikes"])
		]
	]
	if int(summary["zero_strike_bonus"]) > 0:
		lines.append("+300 Zero-Strike Bonus")
	if int(summary["no_shake_bonus"]) > 0:
		lines.append("+400 Pure Intuition (No Shake) Bonus")
	result_subtitle.text = "\n".join(lines)

	next_level_button.text = "Next Neighborhood [N]" if GameManager.has_next_level() else "Play From Level 1 [N]"
	next_level_button.visible = true
	result_panel.visible = true


func _on_level_lost(summary: Dictionary) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	result_stars.visible = false
	if int(summary["mode"]) == GameManager.GameMode.ENDLESS:
		result_title.text = "Endless Shift Over!"
		result_subtitle.text = "Cases Solved: %d  |  Final Score: %d" % [
			int(summary["cases_solved"]),
			int(summary["score"])
		]
	else:
		result_title.text = "Permit Revoked!"
		result_subtitle.text = "Cases Solved: %d / 3  |  Score: %d" % [
			int(summary["cases_solved"]),
			int(summary["score"])
		]
	next_level_button.visible = false
	result_panel.visible = true


func _on_next_level_pressed() -> void:
	GameManager.advance_to_next_level()


func _on_restart_pressed() -> void:
	GameManager.reset_level()


func _on_menu_pressed() -> void:
	GameManager.return_to_menu()
