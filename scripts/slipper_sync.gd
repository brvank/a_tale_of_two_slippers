extends Node3D
## Synchronizes the left slipper inside the player's cardboard box with the bonded target car.
## Mirrors world yaw, acceleration/braking pitch & slide, speed bump hops, surface jitter + procedural audio, and tunnel glow.

const SlipperMeshBuilder := preload("res://scripts/slipper_mesh_builder.gd")

@export var yaw_lerp_speed: float = 10.0
@export var pitch_lerp_speed: float = 8.0
@export var slide_lerp_speed: float = 7.0
@export var pitch_per_accel: float = 0.045
@export var max_pitch_rad: float = 0.38
@export var slide_per_accel: float = 0.008
@export var max_slide_z: float = 0.055

@onready var yaw_pivot: Node3D = $YawPivot
@onready var tilt_pivot: Node3D = $YawPivot/TiltPivot
@onready var hop_visual: Node3D = $YawPivot/TiltPivot/HopVisual
@onready var sole_mesh: MeshInstance3D = $YawPivot/TiltPivot/HopVisual/SoleMesh
@onready var upper_mesh: MeshInstance3D = $YawPivot/TiltPivot/HopVisual/UpperMesh
@onready var cuff_mesh: MeshInstance3D = $YawPivot/TiltPivot/HopVisual/CuffMesh
@onready var lining_mesh: MeshInstance3D = $YawPivot/TiltPivot/HopVisual/LiningMesh
@onready var glow_light: OmniLight3D = $YawPivot/TiltPivot/HopVisual/GlowLight
@onready var splash_particles: CPUParticles3D = $YawPivot/TiltPivot/HopVisual/SplashParticles

var _hop_timer: float = 0.0
var _hop_duration: float = 0.42
var _hop_amplitude: float = 0.0
var _last_bump_impulse: float = 0.0
var _last_puddle_impulse: float = 0.0
var _jitter_time: float = 0.0
var _turn_pulse_time: float = 0.0
var _swap_flash_timer: float = 0.0
var _base_light_energy: float = 0.45
var _base_emission_energy: float = 0.35
var _upper_mat: StandardMaterial3D

var _audio_player: AudioStreamPlayer
var _audio_playback: AudioStreamGeneratorPlayback
var _audio_phase: float = 0.0
var _audio_phase_b: float = 0.0
var _active_surface: int = 0
var _active_speed_factor: float = 0.0
var _bump_audio_env: float = 0.0
var _noise_seed: int = 1337


func _ready() -> void:
	SlipperMeshBuilder.apply_to_slipper(sole_mesh, upper_mesh, cuff_mesh, lining_mesh, true)
	if glow_light:
		_base_light_energy = glow_light.light_energy
	if upper_mesh:
		var mat := upper_mesh.material_override
		if mat == null:
			mat = upper_mesh.get_active_material(0)
		if mat is StandardMaterial3D:
			_upper_mat = (mat as StandardMaterial3D).duplicate()
			_base_emission_energy = _upper_mat.emission_energy_multiplier
			upper_mesh.material_override = _upper_mat

	_setup_surface_audio()
	GameManager.box_shaken.connect(_on_box_shaken)
	GameManager.target_swapped.connect(_on_target_swapped)


func _process(delta: float) -> void:
	if _bump_audio_env > 0.0:
		_bump_audio_env = maxf(0.0, _bump_audio_env - delta * 4.0)
	_fill_surface_audio()


func _physics_process(delta: float) -> void:
	var target_car: Node3D = GameManager.target_car
	if target_car == null or not is_instance_valid(target_car):
		_active_speed_factor = 0.0
		return

	_sync_yaw(target_car, delta)
	_sync_pitch_and_slide(target_car, delta)
	_sync_bump_and_surface(target_car, delta)
	_sync_tunnel_glow(target_car, delta)


func _sync_yaw(target_car: Node3D, delta: float) -> void:
	# Project target car's forward vector (-Z) onto the box floor plane so the slipper
	# stays compass-aligned with the car regardless of camera pitch or player yaw.
	var world_fwd: Vector3 = -target_car.global_basis.z
	var local_fwd: Vector3 = global_basis.inverse() * world_fwd
	var flat_fwd := Vector2(local_fwd.x, local_fwd.z)
	if flat_fwd.length_squared() < 0.0001:
		return
	var relative_yaw: float = atan2(-flat_fwd.x, -flat_fwd.y)
	yaw_pivot.rotation.y = lerp_angle(yaw_pivot.rotation.y, relative_yaw, minf(1.0, delta * yaw_lerp_speed))


func _sync_pitch_and_slide(target_car: Node3D, delta: float) -> void:
	var accel: float = float(target_car.get("acceleration"))
	var roll: float = float(target_car.get("roll_tilt"))
	var turn: int = int(target_car.get("upcoming_turn"))
	var target_pitch: float = clampf(accel * pitch_per_accel, -max_pitch_rad, max_pitch_rad)
	var target_slide_z: float = clampf(accel * slide_per_accel, -max_slide_z, max_slide_z)

	var turn_nudge := 0.0
	if turn != 0:
		_turn_pulse_time += delta * 10.0
		turn_nudge = float(turn) * maxf(0.0, sin(_turn_pulse_time)) * 0.08
	else:
		_turn_pulse_time = 0.0

	tilt_pivot.rotation.x = lerpf(tilt_pivot.rotation.x, target_pitch, minf(1.0, delta * pitch_lerp_speed))
	tilt_pivot.rotation.z = lerpf(tilt_pivot.rotation.z, roll + turn_nudge, minf(1.0, delta * pitch_lerp_speed))
	tilt_pivot.position.z = lerpf(tilt_pivot.position.z, target_slide_z, minf(1.0, delta * slide_lerp_speed))


func _sync_bump_and_surface(target_car: Node3D, delta: float) -> void:
	var bump: float = float(target_car.get("bump_impulse"))
	if bump > 0.01 and _last_bump_impulse <= 0.01:
		_hop_timer = _hop_duration
		_hop_amplitude = clampf(bump * 0.04, 0.025, 0.065)
		_bump_audio_env = 1.0
	_last_bump_impulse = bump

	var puddle: float = float(target_car.get("puddle_impulse"))
	if puddle > 0.01 and _last_puddle_impulse <= 0.01 and splash_particles:
		splash_particles.restart()
		splash_particles.emitting = true
	_last_puddle_impulse = puddle

	var hop_y: float = 0.0
	if _hop_timer > 0.0:
		_hop_timer = maxf(0.0, _hop_timer - delta)
		var t: float = 1.0 - (_hop_timer / _hop_duration)
		hop_y = absf(sin(t * PI * 2.0)) * (1.0 - t) * _hop_amplitude

	var speed: float = float(target_car.get("current_speed"))
	var surface: int = int(target_car.get("current_surface"))
	var speed_factor: float = clampf(speed / 8.0, 0.0, 1.5)
	_active_surface = surface
	_active_speed_factor = speed_factor

	var jitter_pos := Vector3.ZERO
	var jitter_rot := Vector3.ZERO
	if speed_factor > 0.05:
		_jitter_time += delta * (18.0 + speed_factor * 14.0)
		match surface:
			0: # ASPHALT - smooth faint hum
				jitter_pos.y = sin(_jitter_time * 1.4) * 0.0008 * speed_factor
			1: # COBBLESTONE - rhythmic clattering jitter
				jitter_pos.y = absf(sin(_jitter_time * 1.8)) * 0.0045 * speed_factor
				jitter_rot.z = sin(_jitter_time * 2.1) * 0.055 * speed_factor
			2: # METAL_BRIDGE - high-pitched metallic rattle
				jitter_pos.x = sin(_jitter_time * 3.8) * 0.0025 * speed_factor
				jitter_pos.y = cos(_jitter_time * 4.2) * 0.0025 * speed_factor
				jitter_rot.z = cos(_jitter_time * 3.5) * 0.04 * speed_factor
			3: # GRAVEL - irregular crunchy micro-shakes
				jitter_pos.x = sin(_jitter_time * 2.7) * cos(_jitter_time * 1.3) * 0.004 * speed_factor
				jitter_pos.y = absf(sin(_jitter_time * 3.1)) * 0.0035 * speed_factor
				jitter_rot.x = sin(_jitter_time * 2.3) * 0.045 * speed_factor

	hop_visual.position = Vector3(jitter_pos.x, hop_y + jitter_pos.y, jitter_pos.z)
	hop_visual.rotation = jitter_rot


func _sync_tunnel_glow(target_car: Node3D, delta: float) -> void:
	var in_tunnel: bool = bool(target_car.get("in_tunnel"))
	if _swap_flash_timer > 0.0:
		_swap_flash_timer = maxf(0.0, _swap_flash_timer - delta)
		if glow_light:
			glow_light.light_color = Color(1.0, 0.35, 0.95)
			glow_light.light_energy = 1.4
		if _upper_mat:
			_upper_mat.emission = Color(1.0, 0.35, 0.95)
			_upper_mat.emission_energy_multiplier = 1.6
		return

	if glow_light:
		glow_light.light_color = Color(0.45, 0.88, 1.0)
		var desired_energy: float = 0.03 if in_tunnel else _base_light_energy
		glow_light.light_energy = lerpf(glow_light.light_energy, desired_energy, minf(1.0, delta * 6.0))
	if _upper_mat:
		_upper_mat.emission = Color(0.16, 0.58, 0.68)
		var desired_emit: float = 0.04 if in_tunnel else _base_emission_energy
		_upper_mat.emission_energy_multiplier = lerpf(_upper_mat.emission_energy_multiplier, desired_emit, minf(1.0, delta * 6.0))


func _on_box_shaken(in_range: bool, _allow_horn: bool) -> void:
	_hop_timer = _hop_duration
	_hop_amplitude = 0.06 if in_range else 0.02
	_bump_audio_env = 0.85 if in_range else 0.3


func _on_target_swapped(_new_car: Node3D) -> void:
	_hop_timer = _hop_duration
	_hop_amplitude = 0.07
	_swap_flash_timer = 1.4
	_bump_audio_env = 1.0


func _setup_surface_audio() -> void:
	_audio_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.08
	_audio_player.stream = gen
	_audio_player.volume_db = -14.0
	add_child(_audio_player)
	_audio_player.play()
	_audio_playback = _audio_player.get_stream_playback() as AudioStreamGeneratorPlayback


func _fill_surface_audio() -> void:
	if _audio_playback == null:
		return
	var frames := _audio_playback.get_frames_available()
	if frames <= 0:
		return

	var mix_rate := 22050.0
	var amp := _active_speed_factor
	if GameManager.is_level_resolved:
		amp = 0.0

	for i in frames:
		var sample := 0.0
		if amp > 0.04:
			match _active_surface:
				0: # Asphalt faint hum
					_audio_phase = fmod(_audio_phase + 92.0 / mix_rate, 1.0)
					sample += sin(_audio_phase * TAU) * 0.045 * amp
				1: # Cobblestone rhythmic clatter
					_audio_phase = fmod(_audio_phase + (11.0 + amp * 5.0) / mix_rate, 1.0)
					_audio_phase_b = fmod(_audio_phase_b + 175.0 / mix_rate, 1.0)
					var pulse := 1.0 if _audio_phase < 0.25 else 0.15
					sample += (sin(_audio_phase_b * TAU) * 0.12 + _next_noise() * 0.09) * pulse * amp
				2: # Metal bridge metallic rattle
					_audio_phase = fmod(_audio_phase + 520.0 / mix_rate, 1.0)
					_audio_phase_b = fmod(_audio_phase_b + 815.0 / mix_rate, 1.0)
					sample += (sin(_audio_phase * TAU) * 0.09 + sin(_audio_phase_b * TAU) * 0.07) * amp
				3: # Gravel irregular crunch
					_audio_phase = fmod(_audio_phase + 22.0 / mix_rate, 1.0)
					var grit := 1.0 if absf(sin(_audio_phase * TAU)) > 0.65 else 0.2
					sample += _next_noise() * 0.16 * grit * amp

		if _bump_audio_env > 0.01:
			_audio_phase_b = fmod(_audio_phase_b + (95.0 + _bump_audio_env * 85.0) / mix_rate, 1.0)
			sample += sin(_audio_phase_b * TAU) * 0.25 * _bump_audio_env

		sample = clampf(sample, -0.6, 0.6)
		_audio_playback.push_frame(Vector2(sample, sample))


func _next_noise() -> float:
	_noise_seed = (_noise_seed * 1664525 + 1013904223) & 0x7fffffff
	return (float(_noise_seed) / 1073741823.5) - 1.0
