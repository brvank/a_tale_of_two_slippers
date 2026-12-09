extends Node3D
## Reusable portable traffic cone gadget placed by the player ([Q]) to temporarily
## halt a lane of traffic on physics layer 4 (TrafficStop) for testing suspects.

@export var max_deploy_time: float = 10.0

@onready var stop_barrier: StaticBody3D = $StopBarrier
@onready var stop_shape: CollisionShape3D = $StopBarrier/CollisionShape3D
@onready var interact_body: StaticBody3D = $InteractBody
@onready var interact_shape: CollisionShape3D = $InteractBody/CollisionShape3D

var is_deployed: bool = false
var time_remaining: float = 0.0


func _ready() -> void:
	recall()


func _process(delta: float) -> void:
	if not is_deployed:
		return
	time_remaining = maxf(0.0, time_remaining - delta)
	if time_remaining <= 0.0:
		recall()


func deploy(world_pos: Vector3, yaw: float) -> void:
	global_position = world_pos
	global_rotation = Vector3(0.0, yaw, 0.0)
	is_deployed = true
	time_remaining = max_deploy_time
	visible = true
	if stop_barrier:
		stop_barrier.collision_layer = 8
	if stop_shape:
		stop_shape.disabled = false
	if interact_body:
		interact_body.collision_layer = 16
	if interact_shape:
		interact_shape.disabled = false


func recall() -> void:
	is_deployed = false
	time_remaining = 0.0
	visible = false
	if stop_barrier:
		stop_barrier.collision_layer = 0
	if stop_shape:
		stop_shape.disabled = true
	if interact_body:
		interact_body.collision_layer = 0
	if interact_shape:
		interact_shape.disabled = true


func get_interact_prompt() -> String:
	return "[E] Pick Up Cone"


func press() -> void:
	recall()
