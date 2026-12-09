extends Control
## Multi-touch Android HUD controls with native GUI fallback:
## virtual movement joystick (left), camera look drag (open screen),
## and action buttons (Flag, Inspect, Shake, Cone).

signal move_vector_changed(vec: Vector2)
signal look_delta(delta: Vector2)
signal inspect_toggled(active: bool)
signal shake_pressed
signal cone_pressed
signal interact_pressed

@onready var look_pad: Control = $LookPad
@onready var left_zone: Control = $LeftZone
@onready var stick_base: Panel = $LeftZone/StickBase
@onready var stick_knob: Panel = $LeftZone/StickBase/StickKnob
@onready var cone_btn: Button = $ActionCluster/TopRow/ConeBtn
@onready var shake_btn: Button = $ActionCluster/TopRow/ShakeBtn
@onready var inspect_btn: Button = $ActionCluster/BottomRow/InspectBtn
@onready var flag_btn: Button = $ActionCluster/BottomRow/FlagBtn

const STICK_MAX_RADIUS := 62.0

var _anim_time: float = 0.0
var _stick_touch_idx: int = -1
var _stick_touch_mode: int = 0 # 0 = direct canvas, 1 = screen_transform inv, 2 = win-to-vp scale
var _look_touch_idx: int = -1
var _move_vec: Vector2 = Vector2.ZERO
var _is_inspecting: bool = false
var _interact_active: bool = false
var _gui_stick_dragging: bool = false
var _gui_look_dragging: bool = false
var _last_touch_btn_ms: int = 0
var _blocked_rects: Array = []


func _ready() -> void:
	_apply_styles()
	call_deferred("_reset_stick")
	visibility_changed.connect(func() -> void:
		if visible:
			call_deferred("_reset_stick")
	)

	left_zone.gui_input.connect(_on_left_zone_gui_input)
	look_pad.gui_input.connect(_on_look_pad_gui_input)

	cone_btn.pressed.connect(func() -> void:
		if Time.get_ticks_msec() - _last_touch_btn_ms < 250:
			return
		cone_pressed.emit()
	)
	shake_btn.pressed.connect(func() -> void:
		if Time.get_ticks_msec() - _last_touch_btn_ms < 250:
			return
		shake_pressed.emit()
	)
	flag_btn.pressed.connect(func() -> void:
		if Time.get_ticks_msec() - _last_touch_btn_ms < 250:
			return
		interact_pressed.emit()
	)
	inspect_btn.pressed.connect(func() -> void:
		if Time.get_ticks_msec() - _last_touch_btn_ms < 250:
			return
		set_inspecting(not _is_inspecting)
	)


func _process(delta: float) -> void:
	if not visible:
		return
	_anim_time += delta
	if stick_knob:
		if _stick_touch_idx == -1 and not _gui_stick_dragging:
			UIStyler.apply_breathing(stick_knob, _anim_time, 0.04, 2.4, 0.0)
		else:
			stick_knob.pivot_offset = stick_knob.size * 0.5
			stick_knob.scale = Vector2(1.06, 1.06)

	if flag_btn:
		if _interact_active:
			UIStyler.apply_breathing(flag_btn, _anim_time, 0.05, 3.6, 0.0)
		else:
			flag_btn.scale = Vector2.ONE

	if shake_btn and not shake_btn.disabled:
		UIStyler.apply_breathing(shake_btn, _anim_time, 0.022, 2.5, 1.1)
	elif shake_btn:
		shake_btn.scale = Vector2.ONE


func set_blocked_controls(controls: Array) -> void:
	_blocked_rects = controls


func reset_state() -> void:
	_stick_touch_idx = -1
	_look_touch_idx = -1
	_gui_stick_dragging = false
	_gui_look_dragging = false
	_reset_stick()
	set_inspecting(false)


func set_inspecting(active: bool) -> void:
	_is_inspecting = active
	_style_inspect_btn()
	inspect_toggled.emit(active)


func update_action_states(prompt: String, shake_charges: int, shake_ready: bool, cone_deployed: bool) -> void:
	if flag_btn:
		var has_target := not prompt.is_empty()
		if has_target != _interact_active:
			_interact_active = has_target
			_style_flag_btn()
		if has_target:
			flag_btn.text = "RED LIGHT!" if prompt.to_lower().contains("crosswalk") else "PICK CAR!"
		else:
			flag_btn.text = "AIM CAR"
		flag_btn.disabled = not has_target

	if shake_btn:
		shake_btn.text = "SHAKE (%d)" % shake_charges
		shake_btn.disabled = (shake_charges <= 0 or not shake_ready)

	if cone_btn:
		cone_btn.text = "PICK UP" if cone_deployed else "STOP CONE"


func _on_left_zone_gui_input(event: InputEvent) -> void:
	if _stick_touch_idx != -1:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_gui_stick_dragging = true
				_style_knob(true)
				_update_stick_from_local(mb.position)
			else:
				_gui_stick_dragging = false
				_reset_stick()
	elif event is InputEventMouseMotion and _gui_stick_dragging:
		var mm := event as InputEventMouseMotion
		_update_stick_from_local(mm.position)


func _on_look_pad_gui_input(event: InputEvent) -> void:
	if _look_touch_idx != -1:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_gui_look_dragging = mb.pressed
	elif event is InputEventMouseMotion and _gui_look_dragging:
		var mm := event as InputEventMouseMotion
		look_delta.emit(mm.relative)


func _input(event: InputEvent) -> void:
	if not visible:
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_handle_touch_down(st.index, st.position)
		else:
			_handle_touch_up(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _stick_touch_idx:
			_update_stick_from_screen_pos(sd.position)
		elif sd.index == _look_touch_idx:
			look_delta.emit(sd.relative)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			if _gui_stick_dragging:
				_gui_stick_dragging = false
				_reset_stick()
			_gui_look_dragging = false


func _convert_pos_with_mode(raw_pos: Vector2, mode: int) -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return raw_pos
	match mode:
		1:
			return vp.get_screen_transform().affine_inverse() * raw_pos
		2:
			var win_sz := Vector2(DisplayServer.window_get_size())
			var vp_sz := vp.get_visible_rect().size
			if win_sz.x > 1.0 and win_sz.y > 1.0:
				return Vector2(raw_pos.x * (vp_sz.x / win_sz.x), raw_pos.y * (vp_sz.y / win_sz.y))
	return raw_pos


func _match_control_mode(ctrl: Control, raw_pos: Vector2) -> int:
	if ctrl == null or not ctrl.visible:
		return -1
	var rect := ctrl.get_global_rect()
	for mode in [0, 1, 2]:
		var p := _convert_pos_with_mode(raw_pos, mode)
		if rect.has_point(p):
			return mode
	return -1


func _handle_touch_down(idx: int, raw_pos: Vector2) -> void:
	for item in _blocked_rects:
		if _match_control_mode(item as Control, raw_pos) != -1:
			return

	if _match_control_mode(cone_btn, raw_pos) != -1:
		_last_touch_btn_ms = Time.get_ticks_msec()
		cone_pressed.emit()
		return
	if _match_control_mode(shake_btn, raw_pos) != -1:
		_last_touch_btn_ms = Time.get_ticks_msec()
		if not shake_btn.disabled:
			shake_pressed.emit()
		return
	if _match_control_mode(inspect_btn, raw_pos) != -1:
		_last_touch_btn_ms = Time.get_ticks_msec()
		set_inspecting(not _is_inspecting)
		return
	if _match_control_mode(flag_btn, raw_pos) != -1:
		_last_touch_btn_ms = Time.get_ticks_msec()
		if not flag_btn.disabled:
			interact_pressed.emit()
		return

	if _stick_touch_idx == -1:
		var mode := _match_control_mode(left_zone, raw_pos)
		if mode != -1:
			_stick_touch_idx = idx
			_stick_touch_mode = mode
			_gui_stick_dragging = false
			_style_knob(true)
			_update_stick_from_screen_pos(raw_pos)
			return

	if _look_touch_idx == -1:
		_look_touch_idx = idx
		_gui_look_dragging = false


func _handle_touch_up(idx: int) -> void:
	if idx == _stick_touch_idx:
		_stick_touch_idx = -1
		_reset_stick()
	elif idx == _look_touch_idx:
		_look_touch_idx = -1


func _update_stick_from_local(local_in_left_zone: Vector2) -> void:
	if not stick_base or not stick_knob:
		return
	var base_center_local := stick_base.position + (stick_base.size * 0.5)
	_apply_stick_offset(local_in_left_zone - base_center_local)


func _update_stick_from_screen_pos(raw_pos: Vector2) -> void:
	if not stick_base or not stick_knob:
		return
	var base_rect := stick_base.get_global_rect()
	var pos := _convert_pos_with_mode(raw_pos, _stick_touch_mode)
	_apply_stick_offset(pos - base_rect.get_center())


func _apply_stick_offset(offset: Vector2) -> void:
	if not stick_base or not stick_knob:
		return
	var clamped := offset
	var dist := clamped.length()
	if dist > STICK_MAX_RADIUS:
		clamped = clamped * (STICK_MAX_RADIUS / dist)

	var knob_half := stick_knob.size * 0.5
	stick_knob.position = (stick_base.size * 0.5) + clamped - knob_half

	var norm := clamped / STICK_MAX_RADIUS
	if norm.length() < 0.12:
		norm = Vector2.ZERO
	_move_vec = norm
	move_vector_changed.emit(_move_vec)


func reset_inputs() -> void:
	_stick_touch_idx = -1
	_look_touch_idx = -1
	_gui_stick_dragging = false
	_gui_look_dragging = false
	_reset_stick()


func _reset_stick() -> void:
	if stick_base and stick_knob:
		stick_knob.position = (stick_base.size - stick_knob.size) * 0.5
	_style_knob(false)
	_move_vec = Vector2.ZERO
	move_vector_changed.emit(_move_vec)


func _apply_styles() -> void:
	if stick_base:
		stick_base.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.08, 0.14, 0.27, 0.48), Color(0.45, 0.90, 1.0, 0.78), 88, 3, 0, 0)
		)
	_style_knob(false)

	UIStyler.style_button(cone_btn, Color(0.86, 0.54, 0.14, 0.88), Color(1.0, 0.88, 0.45), 18, 3)
	UIStyler.style_button(shake_btn, Color(0.18, 0.62, 0.84, 0.88), Color(0.75, 0.95, 1.0), 18, 3)
	_style_inspect_btn()
	_style_flag_btn()


func _style_knob(active: bool) -> void:
	if not stick_knob:
		return
	var bg := Color(0.74, 0.98, 1.0, 0.96) if active else Color(0.42, 0.92, 1.0, 0.85)
	var border := Color(1.0, 0.92, 0.45, 1.0) if active else Color(1.0, 1.0, 1.0, 0.95)
	stick_knob.add_theme_stylebox_override(
		"panel",
		UIStyler.make_panel_style(bg, border, 41, 3, 0, 0)
	)


func _style_inspect_btn() -> void:
	if not inspect_btn:
		return
	if _is_inspecting:
		inspect_btn.text = "ZOOM OUT"
		UIStyler.style_button(inspect_btn, Color(0.16, 0.74, 0.68, 0.94), Color(0.82, 1.0, 0.96), 16, 3)
	else:
		inspect_btn.text = "ZOOM IN"
		UIStyler.style_button(inspect_btn, Color(0.20, 0.30, 0.48, 0.86), Color(0.68, 0.82, 0.98), 16, 2)


func _style_flag_btn() -> void:
	if not flag_btn:
		return
	if _interact_active:
		UIStyler.style_button(flag_btn, Color(0.18, 0.76, 0.44, 0.96), Color(1.0, 0.92, 0.42), 18, 3)
	else:
		UIStyler.style_button(flag_btn, Color(0.18, 0.24, 0.38, 0.72), Color(0.50, 0.60, 0.76, 0.7), 18, 2)
