extends Control
## Kid-friendly Main Menu with vibrant colors, high-contrast cards, difficulty presets,
## 3-level Shift Select, Endless Arcade launch, and music mute toggle.

@onready var main_panel: PanelContainer = $SafeMargin/Scroll/Center/Panel
@onready var title_label: Label = $SafeMargin/Scroll/Center/Panel/VBox/HeaderRow/TitleBox/Title
@onready var cozy_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/DiffSection/DiffRow/CozyButton
@onready var detective_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/DiffSection/DiffRow/DetectiveButton
@onready var rush_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/DiffSection/DiffRow/RushButton
@onready var diff_desc: Label = $SafeMargin/Scroll/Center/Panel/VBox/DiffSection/DiffDesc

@onready var levels_card: PanelContainer = $SafeMargin/Scroll/Center/Panel/VBox/ModesRow/LevelsCard
@onready var endless_card: PanelContainer = $SafeMargin/Scroll/Center/Panel/VBox/ModesRow/EndlessCard
@onready var lives_card: PanelContainer = $SafeMargin/Scroll/Center/Panel/VBox/LivesCard
@onready var resume_card: PanelContainer = $SafeMargin/Scroll/Center/Panel/VBox/ResumeCard
@onready var resume_info: Label = $SafeMargin/Scroll/Center/Panel/VBox/ResumeCard/ResumeRow/ResumeInfo

@onready var lvl1_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/ModesRow/LevelsCard/LevelsVBox/LevelsBox/Level1Btn
@onready var lvl2_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/ModesRow/LevelsCard/LevelsVBox/LevelsBox/Level2Btn
@onready var lvl3_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/ModesRow/LevelsCard/LevelsVBox/LevelsBox/Level3Btn
@onready var endless_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/ModesRow/EndlessCard/EndlessVBox/EndlessBtn
@onready var endless_map_opt: OptionButton = $SafeMargin/Scroll/Center/Panel/VBox/ModesRow/EndlessCard/EndlessVBox/MapSelect
@onready var endless_best: Label = $SafeMargin/Scroll/Center/Panel/VBox/ModesRow/EndlessCard/EndlessVBox/EndlessBestLabel
@onready var story_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/HeaderRow/StoryButton
@onready var help_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/HeaderRow/HelpButton
@onready var story_launch_check: CheckBox = $SafeMargin/Scroll/Center/Panel/VBox/StoryRow/StoryLaunchCheck
@onready var sound_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/HeaderRow/SoundButton
@onready var exit_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/HeaderRow/ExitButton
@onready var lives_label: Label = $SafeMargin/Scroll/Center/Panel/VBox/LivesCard/LivesRow/LivesLabel
@onready var lives_timer_label: Label = $SafeMargin/Scroll/Center/Panel/VBox/LivesCard/LivesRow/LivesTimerLabel
@onready var watch_ad_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/LivesCard/LivesRow/WatchAdBtn
@onready var resume_btn: Button = $SafeMargin/Scroll/Center/Panel/VBox/ResumeCard/ResumeRow/ResumeBtn
@onready var no_lives_modal: Control = $NoLivesModal
@onready var no_lives_panel: PanelContainer = $NoLivesModal/Center/Panel
@onready var no_lives_body: Label = $NoLivesModal/Center/Panel/VBox/Body
@onready var no_lives_status: Label = $NoLivesModal/Center/Panel/VBox/StatusLabel
@onready var no_lives_watch_btn: Button = $NoLivesModal/Center/Panel/VBox/ButtonsRow/WatchAdBtn
@onready var no_lives_close_btn: Button = $NoLivesModal/Center/Panel/VBox/ButtonsRow/CloseBtn
@onready var help_dialog: Control = $HelpDialog

var _selected_diff: int = GameManager.Difficulty.DETECTIVE
var _anim_time: float = 0.0
var _ad_feedback_override: String = ""


func _process(delta: float) -> void:
	_anim_time += delta
	if resume_card and resume_card.visible and resume_btn:
		UIStyler.apply_breathing(resume_btn, _anim_time, 0.025, 2.6, 0.2)
	if watch_ad_btn and not watch_ad_btn.disabled:
		UIStyler.apply_breathing(watch_ad_btn, _anim_time, 0.022, 2.4, 0.7)
	elif watch_ad_btn:
		watch_ad_btn.scale = Vector2.ONE
	if no_lives_modal and no_lives_modal.visible and no_lives_watch_btn and not no_lives_watch_btn.disabled:
		UIStyler.apply_breathing(no_lives_watch_btn, _anim_time, 0.028, 2.8, 0.3)


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_selected_diff = GameManager.difficulty

	_apply_kid_friendly_theme()

	cozy_btn.pressed.connect(func() -> void: _set_difficulty(GameManager.Difficulty.COZY))
	detective_btn.pressed.connect(func() -> void: _set_difficulty(GameManager.Difficulty.DETECTIVE))
	rush_btn.pressed.connect(func() -> void: _set_difficulty(GameManager.Difficulty.RUSH_HOUR))

	lvl1_btn.pressed.connect(func() -> void: _try_start_level(0))
	lvl2_btn.pressed.connect(func() -> void: _try_start_level(1))
	lvl3_btn.pressed.connect(func() -> void: _try_start_level(2))
	endless_btn.pressed.connect(_on_endless_pressed)
	story_btn.pressed.connect(_on_story_pressed)
	if help_btn:
		help_btn.pressed.connect(_on_help_pressed)
	sound_btn.pressed.connect(_on_sound_pressed)
	if exit_btn:
		exit_btn.pressed.connect(_on_exit_pressed)
	if watch_ad_btn:
		watch_ad_btn.pressed.connect(_on_watch_ad_pressed)
	if resume_btn:
		resume_btn.pressed.connect(_on_resume_pressed)
	if no_lives_watch_btn:
		no_lives_watch_btn.pressed.connect(_on_watch_ad_pressed)
	if no_lives_close_btn:
		no_lives_close_btn.pressed.connect(_close_no_lives_modal)
	if story_launch_check:
		story_launch_check.button_pressed = GameManager.show_story_on_launch
		story_launch_check.toggled.connect(func(pressed: bool) -> void:
			GameManager.set_show_story_on_launch(pressed)
		)
	MusicPlayer.mute_changed.connect(_on_mute_changed)
	GameManager.lives_changed.connect(_on_lives_changed)
	GameManager.life_timer_updated.connect(_on_life_timer_updated)
	AdManager.ad_state_changed.connect(_refresh_lives_ui)
	AdManager.reward_granted.connect(_on_ad_reward_granted)
	AdManager.ad_failed.connect(_on_ad_failed)

	_on_mute_changed(MusicPlayer.is_muted)
	_refresh_ui()
	_refresh_lives_ui()
	_refresh_resume_ui()


func _apply_kid_friendly_theme() -> void:
	if main_panel:
		main_panel.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.08, 0.13, 0.27, 0.96), Color(1.0, 0.84, 0.22, 1.0), 24, 4, 24, 18)
		)
	if lives_card:
		lives_card.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.06, 0.10, 0.21, 0.95), Color(0.32, 0.74, 0.96, 0.65), 14, 2, 14, 8)
		)
	if resume_card:
		resume_card.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.07, 0.22, 0.18, 0.96), Color(0.32, 0.95, 0.62, 1.0), 16, 3, 14, 10)
		)
	if levels_card:
		levels_card.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.06, 0.11, 0.22, 0.92), Color(0.36, 0.88, 0.72, 0.7), 18, 2, 16, 14)
		)
	if endless_card:
		endless_card.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.08, 0.10, 0.24, 0.92), Color(0.74, 0.54, 1.0, 0.75), 18, 2, 16, 14)
		)
	UIStyler.style_button(lvl1_btn, Color(0.16, 0.56, 0.82), Color(0.75, 0.94, 1.0), 14, 2)
	UIStyler.style_button(lvl2_btn, Color(0.18, 0.64, 0.54), Color(0.75, 1.0, 0.88), 14, 2)
	UIStyler.style_button(lvl3_btn, Color(0.36, 0.44, 0.86), Color(0.82, 0.86, 1.0), 14, 2)
	UIStyler.style_button(endless_btn, Color(0.56, 0.3, 0.86), Color(0.95, 0.78, 1.0), 14, 2)
	if story_btn:
		UIStyler.style_button(story_btn, Color(0.86, 0.56, 0.16), Color(1.0, 0.92, 0.52), 12, 2)
	if help_btn:
		UIStyler.style_button(help_btn, Color(0.16, 0.58, 0.86), Color(1.0, 0.90, 0.42), 16, 2)
	if exit_btn:
		UIStyler.style_button(exit_btn, Color(0.82, 0.24, 0.32), Color(1.0, 0.82, 0.86), 14, 2)
	if resume_btn:
		UIStyler.style_button(resume_btn, Color(0.14, 0.72, 0.42), Color(1.0, 0.92, 0.38), 16, 3)
	if no_lives_panel:
		no_lives_panel.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.11, 0.16, 0.32, 0.98), Color(1.0, 0.56, 0.44, 1.0), 22, 4, 24, 20)
		)
	if no_lives_close_btn:
		UIStyler.style_button(no_lives_close_btn, Color(0.28, 0.36, 0.56), Color(0.8, 0.9, 1.0), 14, 2)
	if endless_map_opt:
		UIStyler.style_button(endless_map_opt, Color(0.2, 0.32, 0.52), Color(0.72, 0.86, 1.0), 12, 2)


func _set_difficulty(diff: int) -> void:
	_selected_diff = diff
	_refresh_ui()


func _refresh_ui() -> void:
	cozy_btn.button_pressed = _selected_diff == GameManager.Difficulty.COZY
	detective_btn.button_pressed = _selected_diff == GameManager.Difficulty.DETECTIVE
	rush_btn.button_pressed = _selected_diff == GameManager.Difficulty.RUSH_HOUR

	UIStyler.style_button(
		cozy_btn,
		Color(0.16, 0.74, 0.46) if cozy_btn.button_pressed else Color(0.2, 0.28, 0.44),
		Color(1.0, 0.92, 0.38) if cozy_btn.button_pressed else Color(0.55, 0.66, 0.82),
		14,
		3 if cozy_btn.button_pressed else 2
	)
	UIStyler.style_button(
		detective_btn,
		Color(0.92, 0.56, 0.14) if detective_btn.button_pressed else Color(0.2, 0.28, 0.44),
		Color(1.0, 0.92, 0.38) if detective_btn.button_pressed else Color(0.55, 0.66, 0.82),
		14,
		3 if detective_btn.button_pressed else 2
	)
	UIStyler.style_button(
		rush_btn,
		Color(0.9, 0.28, 0.38) if rush_btn.button_pressed else Color(0.2, 0.28, 0.44),
		Color(1.0, 0.92, 0.38) if rush_btn.button_pressed else Color(0.55, 0.66, 0.82),
		14,
		3 if rush_btn.button_pressed else 2
	)

	match _selected_diff:
		GameManager.Difficulty.COZY:
			diff_desc.text = "Easy: 3 Box Shakes! Nearby cars honk & blink. Slow traffic."
		GameManager.Difficulty.DETECTIVE:
			diff_desc.text = "Normal: 2 Box Shakes. Nearby cars blink. Slipper hops in Round 3."
		GameManager.Difficulty.RUSH_HOUR:
			diff_desc.text = "Hard: 1 Box Shake. Fast cars & slipper hops in Round 2+!"

	var level_btns: Array[Button] = [lvl1_btn, lvl2_btn, lvl3_btn]
	for i in level_btns.size():
		var rec := GameManager.get_best_record(i, _selected_diff)
		var stars := int(rec["stars"])
		var best_score := int(rec["score"])
		var star_text := "★".repeat(stars) + "☆".repeat(3 - stars)
		var short_name := str(GameManager.LEVELS[i]["short"])
		if best_score > 0:
			level_btns[i].text = "%d. %s   •   %s (%d)" % [i + 1, short_name, star_text, best_score]
		else:
			level_btns[i].text = "%d. %s   •   ☆☆☆" % [i + 1, short_name]

	var e_rec := GameManager.get_best_endless(_selected_diff)
	endless_best.text = "Best (%s): %d Found  |  %d pts" % [
		GameManager.get_difficulty_name(_selected_diff),
		int(e_rec["cases"]),
		int(e_rec["score"])
	]


func _on_story_pressed() -> void:
	GameManager.open_story_cutscene()


func _on_help_pressed() -> void:
	if help_dialog and help_dialog.has_method("open_dialog"):
		help_dialog.call("open_dialog")


func _on_sound_pressed() -> void:
	MusicPlayer.toggle_mute()


func _on_exit_pressed() -> void:
	get_tree().quit()


func _on_mute_changed(muted: bool) -> void:
	if not sound_btn:
		return
	sound_btn.text = "Music: OFF" if muted else "Music: ON"
	UIStyler.style_button(
		sound_btn,
		Color(0.58, 0.28, 0.34) if muted else Color(0.18, 0.68, 0.56),
		Color(1.0, 0.9, 0.45),
		12,
		2
	)


func _on_resume_pressed() -> void:
	GameManager.resume_suspended_game()


func _refresh_resume_ui() -> void:
	var can_resume := GameManager.has_suspended_game()
	if resume_card:
		resume_card.visible = can_resume
	if resume_info and can_resume:
		resume_info.text = "Paused Game:  %s" % GameManager.get_suspended_summary()
	if resume_btn:
		resume_btn.visible = can_resume
		resume_btn.text = "▶  Resume Game"


func _on_endless_pressed() -> void:
	var idx := endless_map_opt.selected if endless_map_opt else 0
	if not GameManager.start_session(maxi(0, idx), GameManager.GameMode.ENDLESS, _selected_diff):
		_open_no_lives_modal()


func _try_start_level(level_idx: int) -> void:
	if not GameManager.start_session(level_idx, GameManager.GameMode.SHIFT, _selected_diff):
		_open_no_lives_modal()


func _open_no_lives_modal() -> void:
	_ad_feedback_override = ""
	_refresh_lives_ui()
	if no_lives_modal:
		no_lives_modal.visible = true


func _close_no_lives_modal() -> void:
	AdManager.cancel_pending_show()
	if no_lives_modal:
		no_lives_modal.visible = false


func _on_watch_ad_pressed() -> void:
	_ad_feedback_override = ""
	AdManager.show_rewarded_ad()
	_refresh_lives_ui()


func _on_lives_changed(_current: int, _max_lives: int) -> void:
	_refresh_lives_ui()
	if GameManager.lives > 0 and no_lives_modal and no_lives_modal.visible:
		no_lives_modal.visible = false


func _on_life_timer_updated(_seconds_remaining: float) -> void:
	_refresh_lives_ui()


func _on_ad_reward_granted(amount: int, item_name: String) -> void:
	_ad_feedback_override = "+%d %s restored!" % [amount, item_name]
	_refresh_lives_ui()


func _on_ad_failed(reason: String) -> void:
	_ad_feedback_override = reason
	_refresh_lives_ui()


func _refresh_lives_ui() -> void:
	var cur := GameManager.lives
	var max_l := GameManager.max_lives
	var hearts: PackedStringArray = []
	for i in max_l:
		hearts.append("♥" if i < cur else "♡")
	if lives_label:
		lives_label.text = "%s  %d/%d Lives" % [" ".join(hearts), cur, max_l]

	var rem := GameManager.get_next_life_remaining_seconds()
	var timer_str := GameManager.format_life_timer(rem)
	if lives_timer_label:
		if cur >= max_l:
			lives_timer_label.text = _ad_feedback_override if not _ad_feedback_override.is_empty() else "Full lives! (1 life per game start)"
		elif not _ad_feedback_override.is_empty():
			lives_timer_label.text = "Next life in %s  •  %s" % [timer_str, _ad_feedback_override]
		else:
			lives_timer_label.text = "Next life revives in %s" % timer_str

	var needs_lives := cur < max_l
	var sdk_ok := AdManager.is_sdk_supported()
	var can_click_ad := needs_lives and sdk_ok and not AdManager.is_showing
	if watch_ad_btn:
		watch_ad_btn.disabled = not can_click_ad
		if not needs_lives:
			watch_ad_btn.text = "Lives Full (3/3)"
		elif not sdk_ok:
			watch_ad_btn.text = "Watch Ad (Android)"
		elif AdManager.is_showing:
			watch_ad_btn.text = "Watching Ad..."
		elif AdManager.is_ad_ready():
			watch_ad_btn.text = "Watch Ad (+3 Lives)"
		else:
			watch_ad_btn.text = "Loading Ad (+3 Lives)"
		UIStyler.style_button(
			watch_ad_btn,
			Color(0.18, 0.74, 0.42) if can_click_ad else Color(0.22, 0.28, 0.42),
			Color(1.0, 0.92, 0.4) if can_click_ad else Color(0.55, 0.65, 0.8),
			14,
			3 if can_click_ad else 2
		)

	if no_lives_body:
		no_lives_body.text = "You have 0/%d lives left.\nWait %s for 1 free life to revive, or watch an ad for +3 Lives!" % [max_l, timer_str]
	if no_lives_status:
		no_lives_status.text = _ad_feedback_override if not _ad_feedback_override.is_empty() else AdManager.get_status_label()
	if no_lives_watch_btn:
		no_lives_watch_btn.disabled = not sdk_ok or AdManager.is_showing
		UIStyler.style_button(
			no_lives_watch_btn,
			Color(0.18, 0.74, 0.42) if not no_lives_watch_btn.disabled else Color(0.24, 0.3, 0.44),
			Color(1.0, 0.92, 0.4),
			14,
			3
		)
