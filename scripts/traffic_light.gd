extends Node3D
## Traffic signal that toggles an invisible TrafficStop barrier on physics layer 4
## when red, halting approaching CarAgent instances smoothly.

signal state_changed(is_red: bool)

@export var start_red: bool = false
@export var auto_cycle: bool = false
@export var green_duration: float = 10.0
@export var red_duration: float = 6.0

@onready var stop_barrier: StaticBody3D = $StopBarrier
@onready var stop_shape: CollisionShape3D = $StopBarrier/CollisionShape3D
@onready var red_lamp: MeshInstance3D = $PoleRoot/Housing/RedLamp
@onready var green_lamp: MeshInstance3D = $PoleRoot/Housing/GreenLamp

var is_red: bool = false
var _override_timer: float = 0.0
var _cycle_timer: float = 0.0

var _red_on_mat: StandardMaterial3D
var _red_off_mat: StandardMaterial3D
var _green_on_mat: StandardMaterial3D
var _green_off_mat: StandardMaterial3D


func _ready() -> void:
	_setup_lamp_materials()
	_apply_state(start_red)
	_cycle_timer = red_duration if start_red else green_duration


func _physics_process(delta: float) -> void:
	if _override_timer > 0.0:
		_override_timer = maxf(0.0, _override_timer - delta)
		if _override_timer <= 0.0:
			_apply_state(false)
			_cycle_timer = green_duration
		return

	if auto_cycle:
		_cycle_timer -= delta
		if _cycle_timer <= 0.0:
			_apply_state(not is_red)
			_cycle_timer = red_duration if is_red else green_duration


func force_red(duration: float = 6.0) -> void:
	_override_timer = maxf(_override_timer, duration)
	_apply_state(true)


func _apply_state(red_active: bool) -> void:
	is_red = red_active
	if stop_barrier:
		stop_barrier.collision_layer = 8 if is_red else 0
	if stop_shape:
		stop_shape.disabled = not is_red

	if red_lamp:
		red_lamp.material_override = _red_on_mat if is_red else _red_off_mat
	if green_lamp:
		green_lamp.material_override = _green_off_mat if is_red else _green_on_mat

	state_changed.emit(is_red)


func _setup_lamp_materials() -> void:
	_red_on_mat = StandardMaterial3D.new()
	_red_on_mat.albedo_color = Color(1.0, 0.2, 0.16)
	_red_on_mat.emission_enabled = true
	_red_on_mat.emission = Color(1.0, 0.18, 0.14)
	_red_on_mat.emission_energy_multiplier = 2.6

	_red_off_mat = StandardMaterial3D.new()
	_red_off_mat.albedo_color = Color(0.28, 0.08, 0.08)

	_green_on_mat = StandardMaterial3D.new()
	_green_on_mat.albedo_color = Color(0.2, 0.95, 0.42)
	_green_on_mat.emission_enabled = true
	_green_on_mat.emission = Color(0.18, 0.9, 0.38)
	_green_on_mat.emission_energy_multiplier = 2.2

	_green_off_mat = StandardMaterial3D.new()
	_green_off_mat.albedo_color = Color(0.08, 0.26, 0.12)
