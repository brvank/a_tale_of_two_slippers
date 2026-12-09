extends Node
## Global state coordinator for A Tale of Two Slippers.
## Manages GameMode (Shift vs Endless), Difficulty presets, multi-round shifts,
## proximity-limited Box Shake charges, Slipper Swap events, scoring, and save persistence.

signal target_assigned(car: Node3D)
signal target_swapped(new_car: Node3D)
signal strike_changed(current_strikes: int, max_strikes: int)
signal box_shaken(in_range: bool, allow_horn: bool)
signal round_started(round_num: int, total_rounds: int, modifier_text: String)
signal round_solved(round_num: int, points_earned: int)
signal level_won(summary: Dictionary)
signal level_lost(summary: Dictionary)
signal car_flagged(car: Node3D, is_correct: bool)
signal story_launch_setting_changed(enabled: bool)
signal touch_controls_changed(enabled: bool)
signal lives_changed(current_lives: int, max_lives: int)
signal life_timer_updated(seconds_remaining: float)
signal session_resumed

enum GameMode { SHIFT, ENDLESS }
enum Difficulty { COZY, DETECTIVE, RUSH_HOUR }

const SAVE_PATH := "user://save_data.cfg"
const MAX_LIVES := 3
const LIFE_REGEN_SECONDS := 300.0

const LEVELS: Array[Dictionary] = [
	{
		"name": "Level 1: Sunny Suburb Loop",
		"short": "Sunny Suburb",
		"path": "res://scenes/levels/level_01_suburb.tscn"
	},
	{
		"name": "Level 2: Cobblestone Market",
		"short": "Cobblestone Market",
		"path": "res://scenes/levels/level_02_market.tscn"
	},
	{
		"name": "Level 3: Rush Hour Downtown",
		"short": "Rush Hour Downtown",
		"path": "res://scenes/levels/level_03_downtown.tscn"
	}
]

var game_mode: int = GameMode.SHIFT
var difficulty: int = Difficulty.DETECTIVE
var current_level_index: int = 0

var target_car: Node3D = null
var strikes: int = 0
var max_strikes: int = 3
var is_level_resolved: bool = false
var is_in_gameplay: bool = false
var lives: int = MAX_LIVES
var max_lives: int = MAX_LIVES

# Shift & Endless progression
var current_round: int = 1
var total_rounds: int = 3
var cases_solved: int = 0
var score: int = 0
var round_elapsed: float = 0.0
var total_elapsed: float = 0.0
var endless_time_left: float = 90.0

# Box Shake charges & cooldown
var shake_cooldown: float = 12.0
var shake_timer: float = 0.0
var shake_charges: int = 2
var max_shake_charges: int = 2
var shakes_used_this_shift: int = 0

# Story cutscene state & settings
var show_story_on_launch: bool = true
var has_seen_story: bool = false
var story_revisit_requested: bool = false
var _startup_story_checked: bool = false
var touch_controls_enabled: bool = false

# Slipper Swap twist state
var _swap_timer: float = 16.0
var _all_cars: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()
var _save_cfg := ConfigFile.new()
var _next_life_timestamp: float = 0.0
var _life_sync_accum: float = 0.0
var _last_emitted_life_sec: int = -1
var _suspended_scene: Node = null


func _exit_tree() -> void:
	_discard_suspended_game()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_load_save()
	_adapt_window_to_screen()


func _adapt_window_to_screen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if OS.has_feature("android") or OS.has_feature("ios"):
		return
	var usable := DisplayServer.screen_get_usable_rect()
	if usable.size.x > 0 and usable.size.y > 0:
		DisplayServer.window_set_min_size(Vector2i(800, 560))
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)


func _process(delta: float) -> void:
	if lives < MAX_LIVES:
		_life_sync_accum += delta
		if _life_sync_accum >= 0.25:
			_life_sync_accum = 0.0
			_sync_lives_regen()
			_emit_life_timer()

	if not is_in_gameplay or is_level_resolved:
		return

	round_elapsed += delta
	total_elapsed += delta

	if shake_timer > 0.0:
		shake_timer = maxf(0.0, shake_timer - delta)

	if game_mode == GameMode.ENDLESS:
		endless_time_left = maxf(0.0, endless_time_left - delta)
		if endless_time_left <= 0.0:
			_finish_game(false)
			return

	if _is_swap_enabled() and target_car != null and is_instance_valid(target_car):
		_swap_timer -= delta
		if _swap_timer <= 0.0:
			_try_slipper_swap()


func get_difficulty_name(diff: int = -1) -> String:
	var d := difficulty if diff < 0 else diff
	match d:
		Difficulty.COZY:
			return "Cozy"
		Difficulty.DETECTIVE:
			return "Detective"
		Difficulty.RUSH_HOUR:
			return "Rush Hour"
	return "Detective"


func get_shake_range() -> float:
	match difficulty:
		Difficulty.COZY:
			return 32.0
		Difficulty.DETECTIVE:
			return 20.0
		Difficulty.RUSH_HOUR:
			return 15.0
	return 20.0


func get_speed_multiplier() -> float:
	var base_mult := 1.0
	match difficulty:
		Difficulty.COZY:
			base_mult = 0.95
		Difficulty.DETECTIVE:
			base_mult = 1.08
		Difficulty.RUSH_HOUR:
			base_mult = 1.2
	return base_mult + float(current_round - 1) * 0.06


func get_crosswalk_red_duration() -> float:
	return 4.5 if difficulty == Difficulty.RUSH_HOUR else 6.0


func allows_shake_horn() -> bool:
	return difficulty == Difficulty.COZY


func get_current_level_name() -> String:
	if current_level_index >= 0 and current_level_index < LEVELS.size():
		return str(LEVELS[current_level_index]["name"])
	return "Level 1"


func get_current_level_path() -> String:
	if current_level_index >= 0 and current_level_index < LEVELS.size():
		return str(LEVELS[current_level_index]["path"])
	return str(LEVELS[0]["path"])


func has_next_level() -> bool:
	return game_mode == GameMode.SHIFT and current_level_index + 1 < LEVELS.size()


func start_session(level_idx: int, mode: int, diff: int) -> bool:
	if not consume_life():
		return false
	_discard_suspended_game()
	current_level_index = clampi(level_idx, 0, LEVELS.size() - 1)
	game_mode = mode
	difficulty = diff
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	return true


func has_suspended_game() -> bool:
	return _suspended_scene != null and is_instance_valid(_suspended_scene)


func get_suspended_summary() -> String:
	if not has_suspended_game():
		return ""
	var lvl_name := get_current_level_name()
	if game_mode == GameMode.ENDLESS:
		return "%s • Endless (%ds left, Score %d)" % [lvl_name, int(ceil(endless_time_left)), score]
	return "%s • Shift %d/%d (Score %d)" % [lvl_name, current_round, total_rounds, score]


func suspend_to_menu() -> void:
	if not is_in_gameplay or is_level_resolved:
		return_to_menu()
		return
	var tree := get_tree()
	var scene := tree.current_scene
	if scene != null and is_instance_valid(scene) and scene.get_parent() != null:
		_discard_suspended_game()
		scene.get_parent().remove_child(scene)
		tree.current_scene = null
		_suspended_scene = scene
	is_in_gameplay = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	tree.change_scene_to_file("res://scenes/ui/main_menu.tscn")


func resume_suspended_game() -> bool:
	if not has_suspended_game():
		return false
	var tree := get_tree()
	var root := tree.root
	var old_scene := tree.current_scene
	if old_scene != null and is_instance_valid(old_scene):
		if old_scene.get_parent() != null:
			old_scene.get_parent().remove_child(old_scene)
		old_scene.queue_free()
	var scene := _suspended_scene
	_suspended_scene = null
	root.add_child(scene)
	tree.current_scene = scene
	is_in_gameplay = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if touch_controls_enabled else Input.MOUSE_MODE_CAPTURED
	session_resumed.emit()
	return true


func _discard_suspended_game() -> void:
	if _suspended_scene != null and is_instance_valid(_suspended_scene):
		_suspended_scene.queue_free()
	_suspended_scene = null


func return_to_menu() -> void:
	_discard_suspended_game()
	is_in_gameplay = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func advance_to_next_level() -> bool:
	if not consume_life():
		return false
	if has_next_level():
		current_level_index += 1
	else:
		current_level_index = 0
	_perform_level_reload()
	return true


func reset_level() -> bool:
	if not consume_life():
		return false
	_perform_level_reload()
	return true


func _perform_level_reload() -> void:
	strikes = 0
	shake_timer = 0.0
	is_level_resolved = false
	target_car = null
	get_tree().reload_current_scene()


func can_start_game() -> bool:
	_sync_lives_regen()
	return lives > 0


func consume_life() -> bool:
	_sync_lives_regen()
	if lives <= 0:
		return false
	var was_full := lives >= MAX_LIVES
	lives -= 1
	var now := Time.get_unix_time_from_system()
	if was_full or _next_life_timestamp <= 0.0:
		_next_life_timestamp = now + LIFE_REGEN_SECONDS
	_save_lives_state()
	lives_changed.emit(lives, MAX_LIVES)
	_emit_life_timer(true)
	return true


func grant_lives(amount: int) -> void:
	if amount <= 0:
		return
	_sync_lives_regen()
	lives = mini(MAX_LIVES, lives + amount)
	if lives >= MAX_LIVES:
		_next_life_timestamp = 0.0
	_save_lives_state()
	lives_changed.emit(lives, MAX_LIVES)
	_emit_life_timer(true)


func get_next_life_remaining_seconds() -> float:
	_sync_lives_regen()
	if lives >= MAX_LIVES or _next_life_timestamp <= 0.0:
		return 0.0
	return maxf(0.0, _next_life_timestamp - Time.get_unix_time_from_system())


func format_life_timer(seconds_left: float) -> String:
	var total_sec := maxi(0, int(ceil(seconds_left)))
	var mins := int(total_sec / 60.0)
	var secs := total_sec % 60
	return "%02d:%02d" % [mins, secs]


func _sync_lives_regen() -> void:
	if lives >= MAX_LIVES:
		if _next_life_timestamp != 0.0:
			_next_life_timestamp = 0.0
			_save_lives_state()
		return
	var now := Time.get_unix_time_from_system()
	if _next_life_timestamp <= 0.0 or _next_life_timestamp > now + LIFE_REGEN_SECONDS + 2.0:
		_next_life_timestamp = now + LIFE_REGEN_SECONDS
		_save_lives_state()
		return
	var changed := false
	while lives < MAX_LIVES and now >= _next_life_timestamp:
		lives += 1
		changed = true
		if lives < MAX_LIVES:
			_next_life_timestamp += LIFE_REGEN_SECONDS
		else:
			_next_life_timestamp = 0.0
	if changed:
		_save_lives_state()
		lives_changed.emit(lives, MAX_LIVES)
		_emit_life_timer(true)


func _emit_life_timer(force: bool = false) -> void:
	var rem := 0.0
	if lives < MAX_LIVES and _next_life_timestamp > 0.0:
		rem = maxf(0.0, _next_life_timestamp - Time.get_unix_time_from_system())
	var sec_int := int(ceil(rem))
	if force or sec_int != _last_emitted_life_sec:
		_last_emitted_life_sec = sec_int
		life_timer_updated.emit(rem)


func _save_lives_state() -> void:
	_save_cfg.set_value("lives", "count", lives)
	_save_cfg.set_value("lives", "next_life_timestamp", _next_life_timestamp)
	_save_cfg.save(SAVE_PATH)


func register_cars_and_start(cars: Array) -> void:
	is_in_gameplay = true
	is_level_resolved = false
	strikes = 0
	current_round = 1
	total_rounds = 3 if game_mode == GameMode.SHIFT else 999
	cases_solved = 0
	score = 0
	round_elapsed = 0.0
	total_elapsed = 0.0
	endless_time_left = 90.0
	shakes_used_this_shift = 0
	_configure_difficulty_params()

	_all_cars.clear()
	for item in cars:
		if item is Node3D and is_instance_valid(item):
			item.set("is_target", false)
			_all_cars.append(item)

	strike_changed.emit(strikes, max_strikes)
	_pick_new_target()
	round_started.emit(current_round, total_rounds, _get_round_modifier_text())


func can_shake_box() -> bool:
	return shake_timer <= 0.0 and shake_charges > 0 and not is_level_resolved


func trigger_box_shake(player_pos: Vector3 = Vector3.ZERO) -> Dictionary:
	if not can_shake_box():
		return { "triggered": false, "in_range": false }

	shake_timer = shake_cooldown
	shake_charges -= 1
	shakes_used_this_shift += 1

	var in_range := false
	if target_car != null and is_instance_valid(target_car):
		in_range = player_pos.distance_to(target_car.global_position) <= get_shake_range()

	box_shaken.emit(in_range, allows_shake_horn())
	return { "triggered": true, "in_range": in_range }


func evaluate_flagged_car(car: Node3D) -> bool:
	if is_level_resolved or car == null:
		return false

	if car == target_car:
		car_flagged.emit(car, true)
		_handle_correct_flag(car)
		return true

	strikes += 1
	car_flagged.emit(car, false)
	strike_changed.emit(strikes, max_strikes)
	if strikes >= max_strikes:
		_finish_game(false)
	return false


func _handle_correct_flag(solved_car: Node3D) -> void:
	cases_solved += 1
	var time_bonus := maxi(100, int(round(600.0 - round_elapsed * 6.0)))
	var round_points := 500 + time_bonus + (current_round - 1) * 150
	score += round_points
	round_solved.emit(current_round, round_points)

	if game_mode == GameMode.SHIFT and current_round >= total_rounds:
		_finish_game(true)
		return

	# Advance to next round in the live street!
	current_round += 1
	round_elapsed = 0.0
	_reset_round_shake_charges()
	_swap_timer = _rng.randf_range(13.0, 20.0)

	if game_mode == GameMode.ENDLESS:
		endless_time_left = minf(120.0, endless_time_left + 40.0)

	# Release the solved car after a short pause and pick a different car
	if solved_car.has_method("release_for_next_round"):
		solved_car.call("release_for_next_round")

	_pick_new_target(solved_car)
	round_started.emit(current_round, total_rounds, _get_round_modifier_text())


func _finish_game(won: bool) -> void:
	is_level_resolved = true
	var stars := 0
	var no_shake_bonus := 0
	var zero_strike_bonus := 0

	if won:
		no_shake_bonus = 400 if shakes_used_this_shift == 0 else 0
		zero_strike_bonus = 300 if strikes == 0 else 0
		score += no_shake_bonus + zero_strike_bonus
		stars = 1
		if strikes <= 1 and total_elapsed <= 180.0:
			stars = 2
		if strikes == 0 and (shakes_used_this_shift == 0 or total_elapsed <= 135.0):
			stars = 3

	_save_best_record(won, stars)

	var summary := {
		"won": won,
		"score": score,
		"stars": stars,
		"cases_solved": cases_solved,
		"strikes": strikes,
		"elapsed": total_elapsed,
		"no_shake_bonus": no_shake_bonus,
		"zero_strike_bonus": zero_strike_bonus,
		"mode": game_mode,
		"difficulty": difficulty
	}
	if won:
		level_won.emit(summary)
	else:
		level_lost.emit(summary)


func _pick_new_target(exclude_car: Node3D = null) -> void:
	var candidates: Array[Node3D] = []
	for c in _all_cars:
		if is_instance_valid(c):
			c.set("is_target", false)
			if c != exclude_car:
				candidates.append(c)

	if candidates.is_empty():
		candidates = _all_cars.duplicate()
	if candidates.is_empty():
		return

	var chosen := candidates[_rng.randi_range(0, candidates.size() - 1)]
	target_car = chosen
	target_car.set("is_target", true)
	target_assigned.emit(target_car)


func _try_slipper_swap() -> void:
	_swap_timer = _rng.randf_range(14.0, 22.0)
	if target_car == null or not is_instance_valid(target_car):
		return

	var nearest: Node3D = null
	var nearest_dist := 9.5
	for c in _all_cars:
		if c == target_car or not is_instance_valid(c):
			continue
		var d := target_car.global_position.distance_to(c.global_position)
		if d < nearest_dist:
			nearest_dist = d
			nearest = c

	if nearest != null:
		target_car.set("is_target", false)
		target_car = nearest
		target_car.set("is_target", true)
		target_swapped.emit(target_car)


func _is_swap_enabled() -> bool:
	if difficulty == Difficulty.COZY:
		return false
	if difficulty == Difficulty.DETECTIVE:
		return current_round >= 3
	return current_round >= 2


func _configure_difficulty_params() -> void:
	match difficulty:
		Difficulty.COZY:
			shake_cooldown = 10.0
			max_shake_charges = 3
		Difficulty.DETECTIVE:
			shake_cooldown = 12.0
			max_shake_charges = 2
		Difficulty.RUSH_HOUR:
			shake_cooldown = 15.0
			max_shake_charges = 1
	shake_charges = max_shake_charges
	shake_timer = 0.0
	_swap_timer = 16.0


func _reset_round_shake_charges() -> void:
	shake_charges = max_shake_charges
	shake_timer = 0.0


func _get_round_modifier_text() -> String:
	if game_mode == GameMode.ENDLESS:
		return "Round %d — Speed +%.0f%%" % [current_round, (get_speed_multiplier() - 1.0) * 100.0]
	match current_round:
		1:
			return "Shift 1/3 — Morning Traffic"
		2:
			return "Shift 2/3 — Lookalike Surge!"
		3:
			return "Shift 3/3 — Rush Hour" + (" + Slipper Hops!" if difficulty != Difficulty.COZY else "!")
	return ""


func get_best_record(level_idx: int, diff: int) -> Dictionary:
	var section := "shift_%d_%d" % [level_idx, diff]
	return {
		"stars": int(_save_cfg.get_value(section, "stars", 0)),
		"score": int(_save_cfg.get_value(section, "score", 0))
	}


func get_best_endless(diff: int) -> Dictionary:
	var section := "endless_%d" % diff
	return {
		"cases": int(_save_cfg.get_value(section, "cases", 0)),
		"score": int(_save_cfg.get_value(section, "score", 0))
	}


func should_play_cutscene() -> bool:
	if story_revisit_requested:
		return true
	if _startup_story_checked:
		return false
	return (not has_seen_story) or show_story_on_launch


func open_story_cutscene() -> void:
	story_revisit_requested = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/ui/intro_cutscene.tscn")


func finish_story_cutscene() -> void:
	_startup_story_checked = true
	story_revisit_requested = false
	if not has_seen_story:
		has_seen_story = true
		_save_cfg.set_value("settings", "has_seen_story", true)
		_save_cfg.save(SAVE_PATH)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func set_show_story_on_launch(enabled: bool) -> void:
	show_story_on_launch = enabled
	_save_cfg.set_value("settings", "show_story_on_launch", enabled)
	_save_cfg.save(SAVE_PATH)
	story_launch_setting_changed.emit(enabled)


func set_touch_controls_enabled(enabled: bool) -> void:
	touch_controls_enabled = enabled
	_save_cfg.set_value("settings", "touch_controls_enabled", enabled)
	_save_cfg.save(SAVE_PATH)
	touch_controls_changed.emit(enabled)


func is_mobile_platform() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios") or DisplayServer.is_touchscreen_available()


func _load_save() -> void:
	_save_cfg.load(SAVE_PATH)
	show_story_on_launch = bool(_save_cfg.get_value("settings", "show_story_on_launch", true))
	has_seen_story = bool(_save_cfg.get_value("settings", "has_seen_story", false))
	var default_touch := is_mobile_platform()
	touch_controls_enabled = bool(_save_cfg.get_value("settings", "touch_controls_enabled", default_touch))
	lives = clampi(int(_save_cfg.get_value("lives", "count", MAX_LIVES)), 0, MAX_LIVES)
	_next_life_timestamp = float(_save_cfg.get_value("lives", "next_life_timestamp", 0.0))
	_sync_lives_regen()
	_emit_life_timer(true)


func _save_best_record(won: bool, stars: int) -> void:
	if game_mode == GameMode.SHIFT and won:
		var section := "shift_%d_%d" % [current_level_index, difficulty]
		var prev_stars := int(_save_cfg.get_value(section, "stars", 0))
		var prev_score := int(_save_cfg.get_value(section, "score", 0))
		_save_cfg.set_value(section, "stars", maxi(prev_stars, stars))
		_save_cfg.set_value(section, "score", maxi(prev_score, score))
		_save_cfg.save(SAVE_PATH)
	elif game_mode == GameMode.ENDLESS:
		var section := "endless_%d" % difficulty
		var prev_cases := int(_save_cfg.get_value(section, "cases", 0))
		var prev_score := int(_save_cfg.get_value(section, "score", 0))
		_save_cfg.set_value(section, "cases", maxi(prev_cases, cases_solved))
		_save_cfg.set_value(section, "score", maxi(prev_score, score))
		_save_cfg.save(SAVE_PATH)
