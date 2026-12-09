extends Control
## Multi-touch Android HUD controls (with seamless mouse fallback for PC testing):
## virtual movement joystick (left), camera look drag (open right/center screen),
## and action buttons (Flag, Inspect, Shake, Cone).

signal move_vector_changed(vec: Vector2)
signal look_delta(delta: Vector2)
signal inspect_toggled(active: bool)
signal shake_pressed
signal cone_pressed
signal interact_pressed

@onready var left_zone: Control = $LeftZone
@onready var stick_base: Panel = $LeftZone/StickBase
@onready var stick_knob: Panel = $LeftZone/StickKnob
@onready var cone_btn: Button = $ActionCluster/TopRow/ConeBtn
@onready var shake_btn: Button = $ActionCluster/TopRow/ShakeBtn
@onready var inspect_btn: Button = $ActionCluster/BottomRow/InspectBtn
@onready var flag_btn: Button = $ActionCluster/BottomRow/FlagBtn

const STICK_MAX_RADIUS := 54.0

var _stick_touch_idx: int = -1
var _look_touch_idx: int = -1
var _move_vec: Vector2 = Vector2.ZERO
var _is_inspecting: bool = false
var _interact_active: bool = false
var _mouse_stick_dragging: bool = false
var _mouse_look_dragging: bool = false
var _suppress_mouse_until_ms: int = 0
var _blocked_rects: Array = []


func _ready() -> void:
	_apply_styles()
	_reset_stick()

	cone_btn.pressed.connect(func() -> void:
		if _is_mouse_suppressed():
			return
		cone_pressed.emit()
	)
	shake_btn.pressed.connect(func() -> void:
		if _is_mouse_suppressed():
			return
		shake_pressed.emit()
	)
	flag_btn.pressed.connect(func() -> void:
		if _is_mouse_suppressed():
			return
		interact_pressed.emit()
	)
	inspect_btn.pressed.connect(func() -> void:
		if _is_mouse_suppressed():
			return
		set_inspecting(not _is_inspecting)
	)


func _is_mouse_suppressed() -> bool:
	return Time.get_ticks_msec() < _suppress_mouse_until_ms


func set_blocked_controls(controls: Array) -> void:
	_blocked_rects = controls


func reset_state() -> void:
	_stick_touch_idx = -1
	_look_touch_idx = -1
	_mouse_stick_dragging = false
	_mouse_look_dragging = false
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
			flag_btn.text = "PRESS" if prompt.to_lower().contains("crosswalk") else "FLAG CAR"
		else:
			flag_btn.text = "AIM"
		flag_btn.disabled = not has_target

	if shake_btn:
		shake_btn.text = "SHAKE (%d)" % shake_charges
		shake_btn.disabled = (shake_charges <= 0 or not shake_ready)

	if cone_btn:
		cone_btn.text = "RECALL" if cone_deployed else "CONE"


func _input(event: InputEvent) -> void:
	if not visible:
		return

	if event is InputEventScreenTouch:
		_suppress_mouse_until_ms = Time.get_ticks_msec() + 500
		var st := event as InputEventScreenTouch
		var pos := _to_canvas_pos(st.position)
		if st.pressed:
			_handle_touch_down(st.index, pos)
		else:
			_handle_touch_up(st.index)
	elif event is InputEventScreenDrag:
		_suppress_mouse_until_ms = Time.get_ticks_msec() + 500
		var sd := event as InputEventScreenDrag
		var pos := _to_canvas_pos(sd.position)
		if sd.index == _stick_touch_idx:
			_update_stick_from_pos(pos)
		elif sd.index == _look_touch_idx:
			look_delta.emit(sd.relative)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == -1 or _is_mouse_suppressed():
			return
		var pos := _to_canvas_pos(mb.position)
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _is_point_on_ui_button(pos):
					return
				if left_zone and left_zone.get_global_rect().has_point(pos):
					_mouse_stick_dragging = true
					_update_stick_from_pos(pos)
				else:
					_mouse_look_dragging = true
			else:
				if _mouse_stick_dragging:
					_mouse_stick_dragging = false
					_reset_stick()
				_mouse_look_dragging = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == -1 or _is_mouse_suppressed():
			return
		if _mouse_stick_dragging:
			_update_stick_from_pos(_to_canvas_pos(mm.position))
		elif _mouse_look_dragging:
			look_delta.emit(mm.relative)


func _to_canvas_pos(pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * pos


func _is_point_on_ui_button(pos: Vector2) -> bool:
	for item in _blocked_rects:
		var ctrl := item as Control
		if ctrl and ctrl.visible and ctrl.get_global_rect().has_point(pos):
			return true
	for btn in [cone_btn, shake_btn, inspect_btn, flag_btn]:
		if btn and btn.visible and btn.get_global_rect().has_point(pos):
			return true
	return false


func _handle_touch_down(idx: int, pos: Vector2) -> void:
	for item in _blocked_rects:
		var ctrl := item as Control
		if ctrl and ctrl.visible and ctrl.get_global_rect().has_point(pos):
			return

	if cone_btn and cone_btn.get_global_rect().has_point(pos):
		cone_pressed.emit()
		return
	if shake_btn and shake_btn.get_global_rect().has_point(pos):
		if not shake_btn.disabled:
			shake_pressed.emit()
		return
	if inspect_btn and inspect_btn.get_global_rect().has_point(pos):
		set_inspecting(not _is_inspecting)
		return
	if flag_btn and flag_btn.get_global_rect().has_point(pos):
		if not flag_btn.disabled:
			interact_pressed.emit()
		return

	if _stick_touch_idx == -1 and left_zone and left_zone.get_global_rect().has_point(pos):
		_stick_touch_idx = idx
		_update_stick_from_pos(pos)
		return

	if _look_touch_idx == -1:
		_look_touch_idx = idx


func _handle_touch_up(idx: int) -> void:
	if idx == _stick_touch_idx:
		_stick_touch_idx = -1
		_reset_stick()
	elif idx == _look_touch_idx:
		_look_touch_idx = -1


func _update_stick_from_pos(pos: Vector2) -> void:
	if not stick_base or not stick_knob:
		return
	var base_rect := stick_base.get_global_rect()
	var center := base_rect.get_center()
	var offset := pos - center
	var dist := offset.length()
	if dist > STICK_MAX_RADIUS:
		offset = offset * (STICK_MAX_RADIUS / dist)

	var knob_half := stick_knob.size * 0.5
	stick_knob.position = (stick_base.size * 0.5) + offset - knob_half

	var norm := offset / STICK_MAX_RADIUS
	if norm.length() < 0.12:
		norm = Vector2.ZERO
	_move_vec = norm
	move_vector_changed.emit(_move_vec)


func _reset_stick() -> void:
	if stick_base and stick_knob:
		stick_knob.position = (stick_base.size - stick_knob.size) * 0.5
	_move_vec = Vector2.ZERO
	move_vector_changed.emit(_move_vec)


func _apply_styles() -> void:
	if stick_base:
		stick_base.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.08, 0.14, 0.27, 0.48), Color(0.45, 0.90, 1.0, 0.78), 78, 3, 0, 0)
		)
	if stick_knob:
		stick_knob.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.42, 0.92, 1.0, 0.85), Color(1.0, 1.0, 1.0, 0.95), 33, 3, 0, 0)
		)

	UIStyler.style_button(cone_btn, Color(0.86, 0.54, 0.14, 0.88), Color(1.0, 0.88, 0.45), 16, 2)
	UIStyler.style_button(shake_btn, Color(0.18, 0.62, 0.84, 0.88), Color(0.75, 0.95, 1.0), 16, 2)
	_style_inspect_btn()
	_style_flag_btn()


func _style_inspect_btn() -> void:
	if not inspect_btn:
		return
	if _is_inspecting:
		UIStyler.style_button(inspect_btn, Color(0.16, 0.74, 0.68, 0.94), Color(0.82, 1.0, 0.96), 16, 3)
	else:
		UIStyler.style_button(inspect_btn, Color(0.20, 0.30, 0.48, 0.86), Color(0.68, 0.82, 0.98), 16, 2)


func _style_flag_btn() -> void:
	if not flag_btn:
		return
	if _interact_active:
		UIStyler.style_button(flag_btn, Color(0.18, 0.76, 0.44, 0.96), Color(1.0, 0.92, 0.42), 18, 3)
	else:
		UIStyler.style_button(flag_btn, Color(0.18, 0.24, 0.38, 0.72), Color(0.50, 0.60, 0.76, 0.7), 18, 2)
