extends Node
## Procedural cozy background music (marimba/kalimba pentatonic tones)
## plus subtle city traffic ambience during gameplay.

signal mute_changed(is_muted: bool)

var is_muted: bool = false
var _ad_paused: bool = false
var _focus_paused: bool = false

var _music_player: AudioStreamPlayer
var _music_playback: AudioStreamGeneratorPlayback
var _ambience_player: AudioStreamPlayer
var _ambience_playback: AudioStreamGeneratorPlayback

const MIX_RATE := 22050.0
# Cozy C-major pentatonic melody (Hz): C5, D5, E5, G5, A5, C6
const MELODY_NOTES: Array[float] = [
	523.25, 659.25, 783.99, 659.25,
	587.33, 659.25, 880.00, 783.99,
	523.25, 783.99, 1046.50, 880.00,
	659.25, 587.33, 523.25, 0.0
]
# Warm bass roots: C3, G2, A2, F2
const BASS_NOTES: Array[float] = [
	130.81, 130.81, 130.81, 130.81,
	98.00, 98.00, 98.00, 98.00,
	110.00, 110.00, 110.00, 110.00,
	87.31, 87.31, 98.00, 98.00
]

var _step_index: int = 0
var _step_timer: float = 0.0
var _note_env: float = 0.0
var _bass_env: float = 0.0
var _melody_freq: float = 523.25
var _bass_freq: float = 130.81
var _phase_melody: float = 0.0
var _phase_overtone: float = 0.0
var _phase_bass: float = 0.0
var _noise_seed: int = 9001
var _ambience_lp: float = 0.0
var _ambience_swell_phase: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music_player = AudioStreamPlayer.new()
	var m_gen := AudioStreamGenerator.new()
	m_gen.mix_rate = MIX_RATE
	m_gen.buffer_length = 0.1
	_music_player.stream = m_gen
	_music_player.volume_db = -17.0
	add_child(_music_player)
	_music_player.play()
	_music_playback = _music_player.get_stream_playback() as AudioStreamGeneratorPlayback

	_ambience_player = AudioStreamPlayer.new()
	var a_gen := AudioStreamGenerator.new()
	a_gen.mix_rate = MIX_RATE
	a_gen.buffer_length = 0.1
	_ambience_player.stream = a_gen
	_ambience_player.volume_db = -25.0
	add_child(_ambience_player)
	_ambience_player.play()
	_ambience_playback = _ambience_player.get_stream_playback() as AudioStreamGeneratorPlayback

	_trigger_step(0)


func toggle_mute() -> void:
	is_muted = not is_muted
	mute_changed.emit(is_muted)


func set_ad_paused(paused: bool) -> void:
	if _ad_paused == paused:
		return
	_ad_paused = paused
	_sync_pause_state()


func _notification(what: int) -> void:
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return
	match what:
		MainLoop.NOTIFICATION_APPLICATION_PAUSED, MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT:
			_focus_paused = true
			_sync_pause_state()
		MainLoop.NOTIFICATION_APPLICATION_RESUMED, MainLoop.NOTIFICATION_APPLICATION_FOCUS_IN:
			_focus_paused = false
			_sync_pause_state()


func _sync_pause_state() -> void:
	var should_pause := _ad_paused or _focus_paused
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, should_pause)
	if _music_player:
		_music_player.stream_paused = should_pause
	if _ambience_player:
		_ambience_player.stream_paused = should_pause


func set_narration_ducking(active: bool) -> void:
	if _music_player:
		_music_player.volume_db = -25.0 if active else -17.0


func _process(delta: float) -> void:
	if _ad_paused or _focus_paused:
		return
	if is_muted:
		_drain_silence(_music_playback)
		_drain_silence(_ambience_playback)
		return

	var step_duration := 0.34 if GameManager.is_in_gameplay else 0.42
	if GameManager.is_in_gameplay and GameManager.difficulty == GameManager.Difficulty.RUSH_HOUR:
		step_duration = 0.28

	_step_timer += delta
	if _step_timer >= step_duration:
		_step_timer -= step_duration
		_step_index = (_step_index + 1) % MELODY_NOTES.size()
		_trigger_step(_step_index)

	_fill_music()
	_fill_ambience()


func _trigger_step(idx: int) -> void:
	var note := MELODY_NOTES[idx]
	if note > 0.0:
		_melody_freq = note
		_note_env = 1.0
	if idx % 2 == 0:
		_bass_freq = BASS_NOTES[idx]
		_bass_env = 1.0


func _fill_music() -> void:
	if _music_playback == null:
		return
	var frames := _music_playback.get_frames_available()
	if frames <= 0:
		return

	var decay_m := exp(-6.5 / MIX_RATE)
	var decay_b := exp(-3.5 / MIX_RATE)

	for i in frames:
		_note_env *= decay_m
		_bass_env *= decay_b

		_phase_melody = fmod(_phase_melody + _melody_freq / MIX_RATE, 1.0)
		_phase_overtone = fmod(_phase_overtone + (_melody_freq * 2.0) / MIX_RATE, 1.0)
		_phase_bass = fmod(_phase_bass + _bass_freq / MIX_RATE, 1.0)

		var melody_sig := (sin(_phase_melody * TAU) * 0.78 + sin(_phase_overtone * TAU) * 0.16) * _note_env
		var bass_sig := sin(_phase_bass * TAU) * 0.45 * _bass_env
		var sample := clampf((melody_sig + bass_sig) * 0.38, -0.6, 0.6)
		_music_playback.push_frame(Vector2(sample, sample))


func _fill_ambience() -> void:
	if _ambience_playback == null:
		return
	var frames := _ambience_playback.get_frames_available()
	if frames <= 0:
		return

	var active := GameManager.is_in_gameplay and not GameManager.is_level_resolved
	for i in frames:
		if not active:
			_ambience_playback.push_frame(Vector2.ZERO)
			continue
		_ambience_swell_phase = fmod(_ambience_swell_phase + 0.18 / MIX_RATE, 1.0)
		var swell := 0.65 + 0.35 * sin(_ambience_swell_phase * TAU)
		var raw := _next_noise()
		# Soft low-pass filtered distant tire/city hum
		_ambience_lp = lerpf(_ambience_lp, raw, 0.045)
		var sample := clampf(_ambience_lp * 0.38 * swell, -0.4, 0.4)
		_ambience_playback.push_frame(Vector2(sample, sample))


func _drain_silence(playback: AudioStreamGeneratorPlayback) -> void:
	if playback == null:
		return
	var frames := playback.get_frames_available()
	for i in frames:
		playback.push_frame(Vector2.ZERO)


func _next_noise() -> float:
	_noise_seed = (_noise_seed * 1664525 + 1013904223) & 0x7fffffff
	return (float(_noise_seed) / 1073741823.5) - 1.0
