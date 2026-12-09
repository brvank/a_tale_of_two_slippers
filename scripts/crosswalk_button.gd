extends StaticBody3D
## Player-interactable crosswalk button that forces a linked TrafficLight red for 6 seconds
## with a 10-second cooldown.

@export var traffic_light: Node3D
@export var red_duration: float = 6.0
@export var cooldown_duration: float = 10.0

@onready var status_led: MeshInstance3D = $StatusLED

var _cooldown_timer: float = 0.0
var _beep_player: AudioStreamPlayer3D
var _ready_mat: StandardMaterial3D
var _cooldown_mat: StandardMaterial3D


func _ready() -> void:
	_setup_materials()
	_setup_beep_audio()
	_update_led()


func _process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)
		if _cooldown_timer <= 0.0:
			_update_led()


func get_interact_prompt() -> String:
	if _cooldown_timer > 0.0:
		return "Crosswalk Wait (%.0fs)" % ceil(_cooldown_timer)
	return "[E] Turn Light Red (Crosswalk)"


func press() -> void:
	if _cooldown_timer > 0.0:
		return

	_cooldown_timer = cooldown_duration
	_update_led()
	if _beep_player:
		_beep_player.play()
	if traffic_light and traffic_light.has_method("force_red"):
		traffic_light.call("force_red", GameManager.get_crosswalk_red_duration())


func _update_led() -> void:
	if status_led:
		status_led.material_override = _ready_mat if _cooldown_timer <= 0.0 else _cooldown_mat


func _setup_materials() -> void:
	_ready_mat = StandardMaterial3D.new()
	_ready_mat.albedo_color = Color(0.25, 0.95, 0.45)
	_ready_mat.emission_enabled = true
	_ready_mat.emission = Color(0.2, 0.9, 0.4)
	_ready_mat.emission_energy_multiplier = 2.0

	_cooldown_mat = StandardMaterial3D.new()
	_cooldown_mat.albedo_color = Color(0.95, 0.45, 0.15)
	_cooldown_mat.emission_enabled = true
	_cooldown_mat.emission = Color(0.95, 0.4, 0.1)
	_cooldown_mat.emission_energy_multiplier = 1.6


func _setup_beep_audio() -> void:
	_beep_player = AudioStreamPlayer3D.new()
	_beep_player.unit_size = 4.0
	_beep_player.max_distance = 22.0
	_beep_player.volume_db = -8.0
	_beep_player.stream = _create_beep_wav()
	add_child(_beep_player)


func _create_beep_wav() -> AudioStreamWAV:
	var mix_rate := 22050
	var duration := 0.22
	var sample_count := int(mix_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)

	for i in sample_count:
		var t := float(i) / float(mix_rate)
		var freq := 880.0 if t < 0.1 else 1175.0
		var env := 1.0 - (t / duration)
		var val := sin(t * TAU * freq) * 0.45 * env
		var pcm := clampi(int(val * 32767.0), -32768, 32767)
		bytes[i * 2] = pcm & 0xFF
		bytes[i * 2 + 1] = (pcm >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = bytes
	return wav
