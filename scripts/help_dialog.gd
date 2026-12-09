extends Control
## Scrollable Field Guide & Controls dialog explaining the game goal, how to play,
## button/action use cases (Desktop & Android), and why the left slipper shakes and vibrates.

signal closed

@onready var panel: PanelContainer = $SafeMargin/Center/Panel
@onready var title_label: Label = $SafeMargin/Center/Panel/VBox/HeaderRow/Title
@onready var scroll: ScrollContainer = $SafeMargin/Center/Panel/VBox/Scroll
@onready var content_text: RichTextLabel = $SafeMargin/Center/Panel/VBox/Scroll/ContentText
@onready var close_top_btn: Button = $SafeMargin/Center/Panel/VBox/HeaderRow/CloseTopBtn
@onready var close_btn: Button = $SafeMargin/Center/Panel/VBox/FooterRow/CloseBtn
@onready var touch_toggle: CheckBox = $SafeMargin/Center/Panel/VBox/FooterRow/TouchToggle

var _anim_time: float = 0.0
var _scroll_touch_idx: int = -1
var _scroll_mouse_dragging: bool = false
var _scroll_accum: float = 0.0
var _scroll_velocity: float = 0.0
var _last_touch_drag_ms: int = 0


func _ready() -> void:
	visible = false
	_apply_style()
	_populate_guide()

	close_top_btn.pressed.connect(close_dialog)
	close_btn.pressed.connect(close_dialog)
	if scroll:
		scroll.gui_input.connect(_on_scroll_gui_input)
	if touch_toggle:
		touch_toggle.button_pressed = GameManager.touch_controls_enabled
		touch_toggle.toggled.connect(func(pressed: bool) -> void:
			GameManager.set_touch_controls_enabled(pressed)
		)
	GameManager.touch_controls_changed.connect(_on_touch_setting_changed)
	get_viewport().size_changed.connect(_adapt_panel_size)
	_adapt_panel_size()


func _process(delta: float) -> void:
	if not visible:
		return
	_anim_time += delta
	UIStyler.apply_breathing(close_btn, _anim_time, 0.032, 2.8, 0.0)
	UIStyler.apply_breathing(title_label, _anim_time, 0.014, 2.0, 1.0)

	if scroll and _scroll_touch_idx == -1 and not _scroll_mouse_dragging and absf(_scroll_velocity) > 5.0:
		_scroll_accum += _scroll_velocity * delta
		_apply_scroll_accum()
		_scroll_velocity = move_toward(_scroll_velocity, 0.0, 2400.0 * delta)


func open_dialog() -> void:
	if touch_toggle:
		touch_toggle.button_pressed = GameManager.touch_controls_enabled
	_adapt_panel_size()
	_scroll_touch_idx = -1
	_scroll_mouse_dragging = false
	_scroll_velocity = 0.0
	_scroll_accum = 0.0
	if scroll:
		scroll.scroll_vertical = 0
	visible = true


func close_dialog() -> void:
	if not visible:
		return
	_scroll_touch_idx = -1
	_scroll_mouse_dragging = false
	_scroll_velocity = 0.0
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible or not scroll:
		return
	if event is InputEventScreenTouch:
		_last_touch_drag_ms = Time.get_ticks_msec()
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _scroll_touch_idx == -1 and _hit_scroll(st.position):
				_scroll_touch_idx = st.index
				_scroll_velocity = 0.0
				_scroll_accum = float(scroll.scroll_vertical)
		elif st.index == _scroll_touch_idx:
			_scroll_touch_idx = -1
	elif event is InputEventScreenDrag:
		_last_touch_drag_ms = Time.get_ticks_msec()
		var sd := event as InputEventScreenDrag
		if sd.index == _scroll_touch_idx:
			_scroll_accum -= sd.relative.y
			_apply_scroll_accum()
			var dt := maxf(get_process_delta_time(), 0.008)
			_scroll_velocity = clampf(-sd.relative.y / dt, -2200.0, 2200.0)


func _on_scroll_gui_input(event: InputEvent) -> void:
	if Time.get_ticks_msec() - _last_touch_drag_ms < 250:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_scroll_mouse_dragging = true
				_scroll_velocity = 0.0
				_scroll_accum = float(scroll.scroll_vertical)
			else:
				_scroll_mouse_dragging = false
	elif event is InputEventMouseMotion and _scroll_mouse_dragging:
		var mm := event as InputEventMouseMotion
		_scroll_accum -= mm.relative.y
		_apply_scroll_accum()


func _apply_scroll_accum() -> void:
	if not scroll:
		return
	var v_bar := scroll.get_v_scroll_bar()
	var max_v := float(v_bar.max_value - v_bar.page) if v_bar else 2000.0
	_scroll_accum = clampf(_scroll_accum, 0.0, maxf(0.0, max_v))
	scroll.scroll_vertical = int(round(_scroll_accum))


func _hit_scroll(raw_pos: Vector2) -> bool:
	var rect := scroll.get_global_rect()
	if rect.has_point(raw_pos):
		return true
	var vp := get_viewport()
	if vp:
		var inv := vp.get_screen_transform().affine_inverse() * raw_pos
		if rect.has_point(inv):
			return true
		var win_sz := Vector2(DisplayServer.window_get_size())
		var vp_sz := vp.get_visible_rect().size
		if win_sz.x > 1.0 and win_sz.y > 1.0:
			var scaled := Vector2(raw_pos.x * (vp_sz.x / win_sz.x), raw_pos.y * (vp_sz.y / win_sz.y))
			if rect.has_point(scaled):
				return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_dialog()


func _on_touch_setting_changed(enabled: bool) -> void:
	if touch_toggle and touch_toggle.button_pressed != enabled:
		touch_toggle.button_pressed = enabled


func _adapt_panel_size() -> void:
	if not panel or not scroll:
		return
	var vp_size := get_viewport_rect().size
	var target_w := clampf(vp_size.x - 96.0, 480.0, 820.0)
	var target_h := clampf(vp_size.y - 80.0, 380.0, 560.0)
	panel.custom_minimum_size = Vector2(target_w, target_h)
	scroll.custom_minimum_size = Vector2(target_w - 56.0, maxf(220.0, target_h - 140.0))


func _apply_style() -> void:
	if panel:
		panel.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.09, 0.14, 0.28, 0.97), Color(0.42, 0.88, 1.0, 1.0), 22, 4, 24, 18)
		)
	UIStyler.style_button(close_top_btn, Color(0.74, 0.28, 0.36), Color(1.0, 0.82, 0.86), 12, 2)
	UIStyler.style_button(close_btn, Color(0.18, 0.74, 0.46), Color(0.84, 1.0, 0.9), 14, 2)


func _populate_guide() -> void:
	if not content_text:
		return
	content_text.text = "\n".join([
		"[color=#FFE66B][b]1. GOAL OF THE GAME[/b][/color]",
		"Your pair of cozy slippers are linked by [b]quantum entanglement[/b]. One morning, your [b]Right Slipper[/b] was lost outside and ended up inside a moving car on the city streets.",
		"Carry your [b]Left Slipper[/b] inside its cardboard box, read its live movements and vibrating sounds, and [b]flag the exact car[/b] carrying your missing twin before you run out of Traffic Permits (3 strikes) or time (in Endless mode)!",
		"",
		"[color=#7CF5FF][b]2. WHY THE SLIPPER IN YOUR HAND SHAKES & VIBRATES[/b][/color]",
		"Because both slippers are quantum-entangled, whatever happens to the missing Right Slipper inside the car happens to the Left Slipper in your box in real time:",
		"  • [b]Spinning / Turning (Compass Lock):[/b] The Left Slipper always points in the exact world direction the target car is driving—no matter which way you turn.",
		"  • [b]Tilting & Sliding:[/b] When the car speeds up, brakes at lights, or leans around a corner, the Left Slipper pitches, rolls, and slides inside the box.",
		"  • [b]Sudden Hops:[/b] When the car drives over a yellow [b]speed bump[/b], the Left Slipper hops into the air with a bump sound.",
		"  • [b]Shaking & Vibrating Sounds (Road Surfaces):[/b] Different road textures vibrate the car's tires—and your Left Slipper produces matching shakes and procedural humming/buzzing sounds:",
		"      - [i]Asphalt:[/i] Smooth, faint low hum.",
		"      - [i]Cobblestone:[/i] Rhythmic clattering jitter and bumpy vibration.",
		"      - [i]Metal Bridge:[/i] Rapid metallic rattle and high-pitched buzz.",
		"      - [i]Gravel:[/i] Irregular crunchy micro-shakes and gritty crackle.",
		"  • [b]Blue Splash Droplets:[/b] The target car just drove through a [b]water puddle[/b]!",
		"  • [b]Dimming Cyan Glow:[/b] The target car is currently inside a dark [b]tunnel[/b] or underpass.",
		"  • [b]Bright Pink Flash:[/b] In higher shifts/difficulties, the Right Slipper just [b]hopped to a nearby passing car[/b]—re-check traffic!",
		"",
		"[color=#8CFFAE][b]3. HOW TO PLAY[/b][/color]",
		"1. Walk along the sidewalks, bridges, and raised vantage decks to watch traffic from a good angle.",
		"2. [b]Inspect[/b] your box closely to see which direction the Left Slipper faces and notice when it hops, splashes, dims, or vibrates.",
		"3. Match those clues to the cars driving over speed bumps, cobblestone strips, bridges, puddles, or tunnels.",
		"4. Slow traffic down with [b]Crosswalk Buttons[/b] or your [b]Traffic Cone[/b], aim the center dot at the suspect car, and [b]Flag[/b] it!",
		"",
		"[color=#FFD180][b]4. ACTIONS & BUTTON USE CASES (DESKTOP & ANDROID)[/b][/color]",
		"  • [b]Move:[/b] [i]WASD[/i] (Desktop) / [i]Left Virtual Joystick[/i] (Android) — walk around the neighborhood.",
		"  • [b]Look / Aim:[/b] [i]Mouse[/i] (Desktop) / [i]Drag Right Side of Screen[/i] (Android) — aim the center reticle at cars or crosswalk buttons.",
		"  • [b]Inspect Box:[/b] [i]Hold Right Mouse Button[/i] (Desktop) / [i]Tap INSPECT Toggle[/i] (Android) — zooms in and brings the box closer for a clear view of subtle vibrations and turns.",
		"  • [b]Shake Box:[/b] [i]SPACE[/i] (Desktop) / [i]SHAKE Button[/i] (Android) — sends a pulse to the target car. If it is within range (32m Cozy / 20m Detective / 15m Rush Hour), its [b]hazard lights blink[/b] and it wiggles (plus honks in Cozy mode). Charges reset each round.",
		"  • [b]Traffic Cone:[/b] [i]Q[/i] (Desktop) / [i]CONE Button[/i] (Android) — places a cone ahead to stop a lane for 10 seconds so you can separate suspect cars (tap again to pick up early).",
		"  • [b]Flag Car / Crosswalk:[/b] [i]E[/i] (Desktop) / [i]FLAG / PRESS Button[/i] (Android) — flags the aimed car (wrong car = 1 strike!) or presses a crosswalk button to turn a traffic light red.",
		"  • [b]Help (?), Audio & Menu:[/b] Open this guide anytime, mute/unmute sound & narration, or return to the Main Menu.",
		"",
		"[color=#FF8FA3][b]5. LIVES & REWARDED ADS[/b][/color]",
		"  • You start with [b]3 Lives[/b]. Starting a Shift or Endless game consumes [b]1 Life[/b].",
		"  • Whenever you are below 3 Lives, a [b]5-minute cooldown timer[/b] automatically runs to revive +1 Life (and saves even if you close the game).",
		"  • Need lives right away? Tap [b]Watch Ad (+3 Lives)[/b] on the Main Menu or Results screen to watch a short rewarded ad and restore 3 Lives!",
	])
