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
		"[color=#FFE66B][b]1. WHAT TO DO[/b][/color]",
		"Your two cozy slippers are magic twins! One morning, your [b]Right Slipper[/b] got stuck inside a moving car out on the street.",
		"Watch your [b]Left Slipper[/b] inside your cardboard box, match its clues to the cars driving by, and [b]pick the right car[/b] before you run out of your 3 tries (or time in Endless mode)!",
		"",
		"[color=#7CF5FF][b]2. SLIPPER CLUES (WATCH & LISTEN!)[/b][/color]",
		"Whatever happens to your missing slipper inside the car happens to the slipper in your box right away:",
		"  • [b]Points the Way:[/b] Your Left Slipper always faces the exact same direction the car is driving!",
		"  • [b]Tilts & Slides:[/b] When the car speeds up, slows down, or turns, your slipper leans and slides.",
		"  • [b]Big Hops:[/b] When the car drives over a yellow [b]speed bump[/b], your slipper hops up in the air!",
		"  • [b]Shakes & Buzzes (Road Type):[/b]",
		"      - [i]Normal Road:[/i] Smooth with a soft hum.",
		"      - [i]Cobblestone Bricks:[/i] Steady bumpy rattle.",
		"      - [i]Metal Bridge:[/i] Fast metallic buzz.",
		"      - [i]Gravel Strip:[/i] Crunchy shakes and crackle.",
		"  • [b]Blue Splash Drops:[/b] The car just splashed through a [b]water puddle[/b]!",
		"  • [b]Dark Cyan Glow:[/b] The car is driving inside a dark [b]tunnel[/b]!",
		"  • [b]Bright Pink Flash:[/b] Watch out! In harder levels, your slipper just [b]hopped to a nearby car[/b]!",
		"",
		"[color=#8CFFAE][b]3. HOW TO PLAY[/b][/color]",
		"1. Walk around the sidewalks and bridges to watch the cars.",
		"2. Tap [b]ZOOM IN[/b] (or hold Right-Click) to look closely at your slipper in the box.",
		"3. Find the car driving over the same bumps, bridges, puddles, or tunnels.",
		"4. Aim the white dot at that car and tap [b]PICK CAR![/b] (or press [b]E[/b]).",
		"",
		"[color=#FFD180][b]4. BUTTONS & TOOLS[/b][/color]",
		"  • [b]Walk:[/b] [i]Left Joystick[/i] (Touch) or [i]WASD[/i] (Keyboard)",
		"  • [b]Look Around:[/b] [i]Drag Screen[/i] (Touch) or [i]Mouse[/i]",
		"  • [b]ZOOM IN:[/b] [i]ZOOM IN[/i] button (Touch) or [i]Right Mouse Button[/i] — zooms in on your box.",
		"  • [b]SHAKE:[/b] [i]SHAKE[/i] button (Touch) or [i]SPACE[/i] — if the right car is close by, its hazard lights blink and it wiggles (and honks in Easy mode!).",
		"  • [b]STOP CONE:[/b] [i]STOP CONE[/i] button (Touch) or [i]Q[/i] — puts a cone on the road to stop cars for 10 seconds!",
		"  • [b]PICK CAR! / RED LIGHT!:[/b] [i]PICK CAR![/i] button (Touch) or [i]E[/i] — picks the car you are aiming at, or presses a crosswalk button to turn a light red.",
		"",
		"[color=#FF8FA3][b]5. HEARTS (LIVES)[/b][/color]",
		"  • You have [b]3 Hearts[/b]. Each new game uses [b]1 Heart[/b].",
		"  • A free Heart comes back automatically every [b]5 minutes[/b].",
		"  • Need Hearts right now? Tap [b]Watch Ad (+3 Lives)[/b] on the Main Menu or Results screen!",
	])
