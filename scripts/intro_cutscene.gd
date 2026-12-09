extends Node
## Animated 3D opening story cutscene with spoken narration (Godot TTS),
## typewriter subtitles, per-beat audio cues, and "show on every launch" setting.

const SlipperMeshBuilder := preload("res://scripts/slipper_mesh_builder.gd")
const CarMeshBuilder := preload("res://scripts/car_mesh_builder.gd")

const STORY_BEATS: Array[Dictionary] = [
	{
		"title": "Two Cozy Slippers",
		"subtitle": "You once had a matching pair of cozy slippers—Left and Right, always side by side.",
		"min_duration": 4.8,
	},
	{
		"title": "Lost on the Streets",
		"subtitle": "One busy morning, your right slipper vanished out the door and was lost somewhere on the streets!",
		"min_duration": 5.4,
	},
	{
		"title": "Quantum Entanglement!",
		"subtitle": "Then you discovered an astonishing secret: the two slippers are connected via quantum entanglement!",
		"min_duration": 5.8,
	},
	{
		"title": "Inside a Car Outside",
		"subtitle": "Watching your left slipper wiggle, turn, and hop, you realized the missing slipper is inside a car out on the streets.",
		"min_duration": 6.4,
	},
	{
		"title": "Find the Missing Slipper!",
		"subtitle": "Carry your cardboard box outside, read every clue in traffic, and find the car holding your missing slipper!",
		"min_duration": 5.8,
	},
]

@onready var camera: Camera3D = $Stage/Camera3D
@onready var cardboard_box: Node3D = $Stage/RoomStage/CardboardBox
@onready var left_slipper: Node3D = $Stage/RoomStage/LeftSlipper
@onready var right_slipper: Node3D = $Stage/RoomStage/RightSlipper
@onready var quantum_fx: Node3D = $Stage/RoomStage/QuantumFX
@onready var link_light: OmniLight3D = $Stage/RoomStage/QuantumFX/LinkLight
@onready var cars_container: Node3D = $Stage/StreetStage/CarsContainer
@onready var cloud_1: Node3D = $Stage/StreetStage/Clouds/Cloud1
@onready var cloud_2: Node3D = $Stage/StreetStage/Clouds/Cloud2

@onready var chapter_panel: PanelContainer = $Overlay/Margin/Layout/TopBar/ChapterPanel
@onready var chapter_label: Label = $Overlay/Margin/Layout/TopBar/ChapterPanel/ChapterRow/ChapterLabel
@onready var sound_btn: Button = $Overlay/Margin/Layout/TopBar/SoundButton
@onready var skip_btn: Button = $Overlay/Margin/Layout/TopBar/SkipButton
@onready var title_banner: Label = $Overlay/Margin/Layout/TitleBanner
@onready var subtitle_panel: PanelContainer = $Overlay/Margin/Layout/SubtitlePanel
@onready var progress_dots: HBoxContainer = $Overlay/Margin/Layout/SubtitlePanel/SubVBox/ProgressDots
@onready var subtitle_label: Label = $Overlay/Margin/Layout/SubtitlePanel/SubVBox/SubtitleLabel
@onready var launch_check: CheckBox = $Overlay/Margin/Layout/SubtitlePanel/SubVBox/ControlsRow/LaunchCheck
@onready var back_btn: Button = $Overlay/Margin/Layout/SubtitlePanel/SubVBox/ControlsRow/BackButton
@onready var replay_btn: Button = $Overlay/Margin/Layout/SubtitlePanel/SubVBox/ControlsRow/ReplayButton
@onready var next_btn: Button = $Overlay/Margin/Layout/SubtitlePanel/SubVBox/ControlsRow/NextButton

var _beat_index: int = 0
var _beat_time: float = 0.0
var _total_time: float = 0.0
var _post_tts_wait: float = 0.0
var _is_finishing: bool = false
var _tts_voice_id: String = ""
var _utterance_id: int = 0
var _tts_started_for_beat: bool = false

var _sfx_player: AudioStreamPlayer
var _cue_streams: Array[AudioStreamWAV] = []
var _dot_panels: Array[Panel] = []
var _dot_active_style: StyleBoxFlat
var _dot_idle_style: StyleBoxFlat
var _street_cars: Array[Dictionary] = []
var _orbs: Array[Node3D] = []
var _cam_target_pos: Vector3 = Vector3(0.0, 1.05, 1.85)
var _cam_look_target: Vector3 = Vector3(0.0, 0.12, 0.05)
var _cam_look_current: Vector3 = Vector3(0.0, 0.12, 0.05)


func _ready() -> void:
	if not GameManager.should_play_cutscene():
		_is_finishing = true
		GameManager.finish_story_cutscene.call_deferred()
		return

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	MusicPlayer.set_narration_ducking(true)

	_setup_slippers()
	_setup_street_cars()
	_setup_quantum_orbs()
	_setup_audio()
	_setup_ui()
	_init_tts()

	_enter_beat(0)


func _exit_tree() -> void:
	DisplayServer.tts_stop()
	MusicPlayer.set_narration_ducking(false)


func _unhandled_input(event: InputEvent) -> void:
	if _is_finishing:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_finish_cutscene()
		elif event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_RIGHT:
			_on_next_pressed()
		elif event.keycode == KEY_LEFT and _beat_index > 0:
			_enter_beat(_beat_index - 1)


func _process(delta: float) -> void:
	if _is_finishing:
		return

	_beat_time += delta
	_total_time += delta

	_animate_stage(delta)
	_animate_cars_and_clouds(delta)
	_update_subtitle_and_advance(delta)
	UIStyler.apply_breathing(next_btn, _total_time, 0.032, 2.8, 0.0)
	UIStyler.apply_breathing(title_banner, _total_time, 0.024, 2.2, 0.8)


func _setup_slippers() -> void:
	if left_slipper:
		SlipperMeshBuilder.apply_to_slipper(
			left_slipper.get_node_or_null("SoleMesh") as MeshInstance3D,
			left_slipper.get_node_or_null("UpperMesh") as MeshInstance3D,
			left_slipper.get_node_or_null("CuffMesh") as MeshInstance3D,
			left_slipper.get_node_or_null("LiningMesh") as MeshInstance3D,
			true
		)
	if right_slipper:
		SlipperMeshBuilder.apply_to_slipper(
			right_slipper.get_node_or_null("SoleMesh") as MeshInstance3D,
			right_slipper.get_node_or_null("UpperMesh") as MeshInstance3D,
			right_slipper.get_node_or_null("CuffMesh") as MeshInstance3D,
			right_slipper.get_node_or_null("LiningMesh") as MeshInstance3D,
			false
		)


func _setup_street_cars() -> void:
	if not cars_container:
		return
	var m := CarMeshBuilder.get_meshes()
	var specs := [
		{ "x": -9.0, "z": -1.1, "dir": 1.0, "speed": 4.8, "color": Color(0.90, 0.24, 0.22), "taxi": false, "has_slipper": false },
		{ "x": 4.5, "z": 1.1, "dir": -1.0, "speed": 4.4, "color": Color(0.96, 0.78, 0.14), "taxi": true, "has_slipper": true },
		{ "x": 11.0, "z": -1.1, "dir": 1.0, "speed": 5.2, "color": Color(0.22, 0.50, 0.90), "taxi": false, "has_slipper": false },
	]

	for spec in specs:
		var root := Node3D.new()
		root.position = Vector3(float(spec["x"]), 0.04, float(spec["z"]))
		root.rotation.y = -PI * 0.5 if float(spec["dir"]) > 0.0 else PI * 0.5
		cars_container.add_child(root)

		var paint_mat := StandardMaterial3D.new()
		paint_mat.albedo_color = spec["color"] as Color
		paint_mat.metallic = 0.22
		paint_mat.roughness = 0.34

		var chassis := MeshInstance3D.new()
		chassis.mesh = m["chassis"]
		chassis.set_surface_override_material(0, paint_mat)
		root.add_child(chassis)

		var cabin := MeshInstance3D.new()
		cabin.mesh = m["cabin"]
		cabin.set_surface_override_material(0, paint_mat)
		root.add_child(cabin)

		var bumper_f := MeshInstance3D.new()
		bumper_f.mesh = m["bumper_front"]
		bumper_f.position = Vector3(0, 0, -1.86)
		root.add_child(bumper_f)

		var bumper_r := MeshInstance3D.new()
		bumper_r.mesh = m["bumper_rear"]
		bumper_r.position = Vector3(0, 0, 1.86)
		root.add_child(bumper_r)

		var grille := MeshInstance3D.new()
		grille.mesh = m["grille"]
		root.add_child(grille)

		if bool(spec["taxi"]):
			var sign_mesh := MeshInstance3D.new()
			sign_mesh.mesh = m["taxi_sign"]
			sign_mesh.position = Vector3(0, 1.44, 0.25)
			root.add_child(sign_mesh)

		var wheels: Array[MeshInstance3D] = []
		var w_offsets: Array[Vector3] = [
			Vector3(-0.88, 0.34, -1.15),
			Vector3(0.88, 0.34, -1.15),
			Vector3(-0.88, 0.34, 1.15),
			Vector3(0.88, 0.34, 1.15),
		]
		for wo in w_offsets:
			var w := MeshInstance3D.new()
			w.mesh = m["wheel"]
			w.position = wo
			root.add_child(w)
			wheels.append(w)

		var roof_slipper: Node3D = null
		if bool(spec["has_slipper"]):
			roof_slipper = Node3D.new()
			roof_slipper.position = Vector3(0, 1.62, 0.25)
			roof_slipper.scale = Vector3(2.8, 2.8, 2.8)
			root.add_child(roof_slipper)

			var s_sole := MeshInstance3D.new()
			var s_upper := MeshInstance3D.new()
			var s_cuff := MeshInstance3D.new()
			var s_lining := MeshInstance3D.new()
			var mat_s := StandardMaterial3D.new()
			mat_s.albedo_color = Color(0.16, 0.18, 0.22)
			var mat_u := StandardMaterial3D.new()
			mat_u.albedo_color = Color(0.22, 0.66, 0.72)
			mat_u.emission_enabled = true
			mat_u.emission = Color(0.28, 0.88, 0.98)
			mat_u.emission_energy_multiplier = 1.4
			var mat_c := StandardMaterial3D.new()
			mat_c.albedo_color = Color(0.96, 0.94, 0.89)
			s_sole.material_override = mat_s
			s_upper.material_override = mat_u
			s_cuff.material_override = mat_c
			s_lining.material_override = mat_c
			roof_slipper.add_child(s_sole)
			roof_slipper.add_child(s_upper)
			roof_slipper.add_child(s_cuff)
			roof_slipper.add_child(s_lining)
			SlipperMeshBuilder.apply_to_slipper(s_sole, s_upper, s_cuff, s_lining, false)

		_street_cars.append({
			"node": root,
			"dir": float(spec["dir"]),
			"speed": float(spec["speed"]),
			"wheels": wheels,
			"slipper": roof_slipper,
		})


func _setup_quantum_orbs() -> void:
	if not quantum_fx:
		return
	for child in quantum_fx.get_children():
		if child is MeshInstance3D:
			_orbs.append(child as Node3D)


func _setup_ui() -> void:
	if chapter_panel:
		chapter_panel.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.09, 0.14, 0.27, 0.88), Color(0.4, 0.88, 1.0, 0.95), 14, 3, 14, 8)
		)
	if subtitle_panel:
		subtitle_panel.add_theme_stylebox_override(
			"panel",
			UIStyler.make_panel_style(Color(0.08, 0.13, 0.25, 0.93), Color(1.0, 0.84, 0.28, 1.0), 20, 3, 22, 16)
		)

	UIStyler.style_button(skip_btn, Color(0.76, 0.30, 0.36), Color(1.0, 0.84, 0.86), 12, 2)
	UIStyler.style_button(back_btn, Color(0.24, 0.34, 0.54), Color(0.76, 0.88, 1.0), 12, 2)
	UIStyler.style_button(replay_btn, Color(0.22, 0.52, 0.78), Color(0.78, 0.94, 1.0), 12, 2)
	UIStyler.style_button(next_btn, Color(0.18, 0.74, 0.46), Color(0.84, 1.0, 0.9), 12, 2)

	_dot_active_style = UIStyler.make_panel_style(Color(0.32, 0.92, 1.0, 1.0), Color.WHITE, 6, 2, 0, 0)
	_dot_idle_style = UIStyler.make_panel_style(Color(0.26, 0.35, 0.52, 0.9), Color(0.55, 0.68, 0.86, 0.7), 6, 1, 0, 0)

	for i in STORY_BEATS.size():
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(28, 10)
		progress_dots.add_child(dot)
		_dot_panels.append(dot)

	if launch_check:
		launch_check.button_pressed = GameManager.show_story_on_launch
		launch_check.toggled.connect(func(pressed: bool) -> void:
			GameManager.set_show_story_on_launch(pressed)
		)

	sound_btn.pressed.connect(_on_sound_pressed)
	skip_btn.pressed.connect(_finish_cutscene)
	back_btn.pressed.connect(_on_back_pressed)
	replay_btn.pressed.connect(_on_replay_pressed)
	next_btn.pressed.connect(_on_next_pressed)
	MusicPlayer.mute_changed.connect(_on_mute_changed)
	_on_mute_changed(MusicPlayer.is_muted)


func _setup_audio() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.volume_db = -10.0
	add_child(_sfx_player)

	_cue_streams = [
		_build_chime_wav([523.25, 659.25, 783.99], 0.45),
		_build_slide_wav(620.0, 260.0, 0.55),
		_build_chime_wav([587.33, 880.0, 1174.66, 1318.51], 0.55),
		_build_horn_wav(),
		_build_chime_wav([523.25, 659.25, 783.99, 1046.5], 0.65),
	]


func _init_tts() -> void:
	var en_voices := DisplayServer.tts_get_voices_for_language("en")
	if not en_voices.is_empty():
		_tts_voice_id = en_voices[0]
		for v in en_voices:
			var low := v.to_lower()
			if low.contains("aria") or low.contains("zira") or low.contains("natural") or low.contains("jenny"):
				_tts_voice_id = v
				break
		return

	var all_voices := DisplayServer.tts_get_voices()
	if not all_voices.is_empty():
		var first_v: Dictionary = all_voices[0]
		_tts_voice_id = str(first_v.get("id", ""))


func _enter_beat(idx: int) -> void:
	_beat_index = clampi(idx, 0, STORY_BEATS.size() - 1)
	_beat_time = 0.0
	_post_tts_wait = 0.0
	_tts_started_for_beat = false

	var beat := STORY_BEATS[_beat_index]
	chapter_label.text = "Chapter %d / %d • %s" % [_beat_index + 1, STORY_BEATS.size(), str(beat["title"])]
	subtitle_label.text = str(beat["subtitle"])
	subtitle_label.visible_characters = 0

	back_btn.visible = _beat_index > 0
	next_btn.text = "Play Game! [SPACE]" if _beat_index == STORY_BEATS.size() - 1 else "Next [SPACE]"
	title_banner.visible = _beat_index == STORY_BEATS.size() - 1

	for i in _dot_panels.size():
		_dot_panels[i].add_theme_stylebox_override("panel", _dot_active_style if i == _beat_index else _dot_idle_style)

	if not MusicPlayer.is_muted and _beat_index < _cue_streams.size() and _sfx_player:
		_sfx_player.stream = _cue_streams[_beat_index]
		_sfx_player.play()

	_speak_current_line()


func _speak_current_line() -> void:
	DisplayServer.tts_stop()
	if MusicPlayer.is_muted or _tts_voice_id.is_empty():
		return
	var text := str(STORY_BEATS[_beat_index]["subtitle"])
	_utterance_id += 1
	DisplayServer.tts_speak(text, _tts_voice_id, 88, 1.03, 0.96, _utterance_id, true)
	_tts_started_for_beat = true


func _update_subtitle_and_advance(delta: float) -> void:
	var full_len := subtitle_label.get_total_character_count()
	var chars := int(floor(_beat_time * 34.0))
	subtitle_label.visible_characters = mini(full_len, chars)

	var min_dur := float(STORY_BEATS[_beat_index]["min_duration"])
	var tts_busy := _tts_started_for_beat and DisplayServer.tts_is_speaking()
	if _beat_time > min_dur + 6.5:
		tts_busy = false

	if _beat_time >= min_dur and subtitle_label.visible_characters >= full_len and not tts_busy:
		_post_tts_wait += delta
		var pause_needed := 1.8 if _beat_index == STORY_BEATS.size() - 1 else 0.85
		if _post_tts_wait >= pause_needed:
			if _beat_index < STORY_BEATS.size() - 1:
				_enter_beat(_beat_index + 1)
			else:
				_finish_cutscene()


func _animate_stage(delta: float) -> void:
	var t := _total_time
	match _beat_index:
		0:
			# Two cozy slippers sitting side-by-side on the morning rug
			_cam_target_pos = Vector3(sin(t * 0.45) * 0.25, 0.62, 1.32)
			_cam_look_target = Vector3(0.0, 0.10, 0.05)
			cardboard_box.visible = false
			quantum_fx.visible = false
			left_slipper.visible = true
			right_slipper.visible = true
			left_slipper.position = Vector3(-0.20, 0.035 + absf(sin(t * 2.4)) * 0.025, 0.06)
			left_slipper.rotation = Vector3(0.0, 0.12, sin(t * 2.4) * 0.05)
			right_slipper.position = Vector3(0.20, 0.035 + absf(sin(t * 2.4 + 0.5)) * 0.025, 0.06)
			right_slipper.rotation = Vector3(0.0, -0.12, -sin(t * 2.4 + 0.5) * 0.05)
		1:
			# One morning, the right slipper vanishes out the door toward the street
			_cam_target_pos = Vector3(0.28, 0.98, 1.85)
			_cam_look_target = Vector3(0.0, 0.02, -1.8)
			cardboard_box.visible = true
			cardboard_box.position = Vector3(-0.24, 0.05, 0.06)
			quantum_fx.visible = false
			left_slipper.visible = true
			left_slipper.position = Vector3(-0.24, 0.065, 0.06)
			left_slipper.rotation = Vector3(0.0, sin(t * 1.8) * 0.12, 0.0)

			var vanish_t := clampf(_beat_time / 3.4, 0.0, 1.0)
			right_slipper.visible = vanish_t < 0.96
			right_slipper.position = Vector3(
				lerpf(0.20, 0.65, vanish_t),
				0.04 + absf(sin(vanish_t * PI * 4.0)) * 0.18,
				lerpf(0.06, -5.8, vanish_t * vanish_t)
			)
			right_slipper.rotation = Vector3(vanish_t * 1.4, vanish_t * 5.0, vanish_t * 0.8)
		2:
			# Quantum entanglement links Left and Right slippers!
			_cam_target_pos = Vector3(0.05, 0.86, 1.65)
			_cam_look_target = Vector3(0.05, 0.18, -0.10)
			cardboard_box.visible = true
			cardboard_box.position = Vector3(-0.28, 0.05, 0.08)
			quantum_fx.visible = true
			left_slipper.visible = true
			right_slipper.visible = true

			var sync_hop := absf(sin(t * 3.8)) * 0.08
			var sync_yaw := sin(t * 2.1) * 0.55
			var sync_tilt := cos(t * 3.2) * 0.22
			left_slipper.position = Vector3(-0.28, 0.065 + sync_hop, 0.08)
			left_slipper.rotation = Vector3(sync_tilt, sync_yaw, 0.0)
			right_slipper.position = Vector3(0.36, 0.24 + sync_hop, -0.24)
			right_slipper.rotation = Vector3(sync_tilt, sync_yaw, 0.0)

			for idx in _orbs.size():
				var frac := float(idx) / float(maxi(1, _orbs.size()))
				var phase := t * 2.8 + frac * TAU
				var mix_t := 0.5 + 0.5 * sin(phase)
				var p := left_slipper.position.lerp(right_slipper.position, mix_t)
				p.y += 0.08 + cos(phase * 2.0) * 0.09
				p.z += sin(phase * 2.0) * 0.12
				_orbs[idx].position = p
			if link_light:
				link_light.light_energy = 1.6 + 0.7 * sin(t * 6.0)
		3:
			# Missing slipper is inside a car out on the streets!
			_cam_target_pos = Vector3(0.0, 1.95, -2.1)
			_cam_look_target = Vector3(0.0, 0.45, -8.5)
			quantum_fx.visible = true
			cardboard_box.visible = true
			left_slipper.visible = true
			right_slipper.visible = false

			var box_anchor := Vector3(-1.05, 1.15, -4.1)
			cardboard_box.position = box_anchor
			cardboard_box.rotation = Vector3(0.18, 0.28, 0.0)
			left_slipper.position = box_anchor + Vector3(0.0, 0.03 + absf(sin(t * 4.5)) * 0.035, 0.0)
			left_slipper.rotation = Vector3(sin(t * 3.0) * 0.15, -PI * 0.5 + sin(t * 1.4) * 0.2, 0.0)

			for idx in _orbs.size():
				var ang := t * 3.5 + float(idx) * (TAU / float(maxi(1, _orbs.size())))
				_orbs[idx].position = left_slipper.position + Vector3(cos(ang) * 0.24, 0.10 + sin(ang * 2.0) * 0.06, sin(ang) * 0.24)
		4:
			# Heroic view of the street + title banner
			_cam_target_pos = Vector3(sin(t * 0.35) * 0.6, 2.55, -1.4)
			_cam_look_target = Vector3(0.0, 0.95, -8.5)
			cardboard_box.visible = true
			left_slipper.visible = true
			right_slipper.visible = false
			quantum_fx.visible = false
			var box_pos := Vector3(0.85, 1.38, -3.5)
			cardboard_box.position = box_pos
			cardboard_box.rotation = Vector3(0.22, -0.32, 0.0)
			left_slipper.position = box_pos + Vector3(0.0, 0.03 + absf(sin(t * 3.5)) * 0.03, 0.0)
			left_slipper.rotation = Vector3(0.0, t * 1.4, 0.0)

	if camera:
		camera.position = camera.position.lerp(_cam_target_pos, minf(1.0, delta * 3.2))
		_cam_look_current = _cam_look_current.lerp(_cam_look_target, minf(1.0, delta * 3.6))
		camera.look_at(_cam_look_current, Vector3.UP)


func _animate_cars_and_clouds(delta: float) -> void:
	for entry in _street_cars:
		var node := entry["node"] as Node3D
		var dir := float(entry["dir"])
		var speed := float(entry["speed"])
		node.position.x += dir * speed * delta
		if dir > 0.0 and node.position.x > 16.0:
			node.position.x = -16.0
		elif dir < 0.0 and node.position.x < -16.0:
			node.position.x = 16.0

		var wheels: Array = entry["wheels"]
		for w in wheels:
			var wm := w as MeshInstance3D
			if wm:
				wm.rotation.x = wrapf(wm.rotation.x - (speed * delta) / 0.34, -PI, PI)

		var rs := entry["slipper"] as Node3D
		if rs:
			rs.visible = _beat_index >= 3
			if rs.visible:
				rs.rotation.y = wrapf(rs.rotation.y + delta * 1.8, -PI, PI)
				rs.position.y = 1.62 + sin(_total_time * 3.8) * 0.06

	if cloud_1:
		cloud_1.position.x += 0.65 * delta
		if cloud_1.position.x > 18.0:
			cloud_1.position.x = -18.0
	if cloud_2:
		cloud_2.position.x += 0.50 * delta
		if cloud_2.position.x > 18.0:
			cloud_2.position.x = -18.0


func _on_next_pressed() -> void:
	if _beat_index < STORY_BEATS.size() - 1:
		_enter_beat(_beat_index + 1)
	else:
		_finish_cutscene()


func _on_back_pressed() -> void:
	if _beat_index > 0:
		_enter_beat(_beat_index - 1)


func _on_replay_pressed() -> void:
	_enter_beat(_beat_index)


func _on_sound_pressed() -> void:
	MusicPlayer.toggle_mute()
	if MusicPlayer.is_muted:
		DisplayServer.tts_stop()
	else:
		_speak_current_line()


func _on_mute_changed(muted: bool) -> void:
	if not sound_btn:
		return
	sound_btn.text = "Audio: OFF" if muted else "Audio: ON"
	UIStyler.style_button(
		sound_btn,
		Color(0.58, 0.28, 0.34) if muted else Color(0.18, 0.68, 0.56),
		Color(1.0, 0.9, 0.45),
		12,
		2
	)


func _finish_cutscene() -> void:
	if _is_finishing:
		return
	_is_finishing = true
	DisplayServer.tts_stop()
	MusicPlayer.set_narration_ducking(false)
	GameManager.finish_story_cutscene()


func _build_chime_wav(freqs: Array, duration: float) -> AudioStreamWAV:
	var mix_rate := 22050
	var count := int(mix_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var step := duration / float(maxi(1, freqs.size()))

	for i in count:
		var t := float(i) / float(mix_rate)
		var val := 0.0
		for n_idx in freqs.size():
			var start_t := float(n_idx) * step * 0.65
			if t >= start_t:
				var lt := t - start_t
				var env := exp(-lt * 6.5) * minf(1.0, lt * 60.0)
				val += sin(lt * TAU * float(freqs[n_idx])) * 0.22 * env
		var pcm := clampi(int(clampf(val, -0.8, 0.8) * 32767.0), -32768, 32767)
		bytes[i * 2] = pcm & 0xFF
		bytes[i * 2 + 1] = (pcm >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = bytes
	return wav


func _build_slide_wav(f_start: float, f_end: float, duration: float) -> AudioStreamWAV:
	var mix_rate := 22050
	var count := int(mix_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0

	for i in count:
		var t := float(i) / float(mix_rate)
		var u := t / duration
		var freq := lerpf(f_start, f_end, u)
		phase = fmod(phase + freq / float(mix_rate), 1.0)
		var env := sin(u * PI)
		var val := sin(phase * TAU) * 0.28 * env
		var pcm := clampi(int(clampf(val, -0.8, 0.8) * 32767.0), -32768, 32767)
		bytes[i * 2] = pcm & 0xFF
		bytes[i * 2 + 1] = (pcm >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = bytes
	return wav


func _build_horn_wav() -> AudioStreamWAV:
	var mix_rate := 22050
	var duration := 0.42
	var count := int(mix_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)

	for i in count:
		var t := float(i) / float(mix_rate)
		var env := 0.0
		if t < 0.14:
			env = sin((t / 0.14) * PI)
		elif t >= 0.20 and t < 0.40:
			env = sin(((t - 0.20) / 0.20) * PI)
		var val := (sin(t * TAU * 392.0) + sin(t * TAU * 494.0)) * 0.24 * env
		var pcm := clampi(int(clampf(val, -0.8, 0.8) * 32767.0), -32768, 32767)
		bytes[i * 2] = pcm & 0xFF
		bytes[i * 2 + 1] = (pcm >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = bytes
	return wav
