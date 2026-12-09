extends CharacterBody3D
## First-person player controller holding the open cardboard box with the synced left slipper,
## plus portable Traffic Cone gadget ([Q]), Box Shake ([Space]), and flagging/crosswalk interaction ([E]).

signal interact_prompt_changed(prompt: String)
signal status_hint_requested(message: String)

@export var walk_speed: float = 5.8
@export var gravity: float = 18.0
@export var mouse_sensitivity: float = 0.0022
@export var touch_look_sensitivity: float = 0.0045
@export var car_flag_range: float = 14.5
@export var button_interact_range: float = 3.2

const TRAFFIC_CONE_SCENE := preload("res://scenes/world/traffic_cone.tscn")

@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D
@onready var interaction_ray: RayCast3D = $CameraPivot/Camera3D/InteractionRay
@onready var box_pivot: Node3D = $CameraPivot/Camera3D/BoxPivot

var _relaxed_box_pos := Vector3(0.24, -0.23, -0.56)
var _relaxed_box_rot := Vector3(0.24, -0.18, 0.0)
var _focused_box_pos := Vector3(0.0, -0.14, -0.37)
var _focused_box_rot := Vector3(0.36, 0.0, 0.0)

var _relaxed_fov: float = 72.0
var _focused_fov: float = 54.0
var _shake_anim_timer: float = 0.0
var _current_prompt: String = ""
var _current_interact_target: Node = null
var _cone_instance: Node3D = null
var _touch_move_vec: Vector2 = Vector2.ZERO
var _touch_focusing: bool = false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if GameManager.touch_controls_enabled else Input.MOUSE_MODE_CAPTURED
	GameManager.touch_controls_changed.connect(_on_touch_controls_changed)
	if box_pivot:
		box_pivot.position = _relaxed_box_pos
		box_pivot.rotation = _relaxed_box_rot
	call_deferred("_spawn_cone_gadget")


func _on_touch_controls_changed(enabled: bool) -> void:
	if enabled:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not GameManager.is_level_resolved and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func set_touch_move_vector(vec: Vector2) -> void:
	_touch_move_vec = vec


func apply_touch_look(delta_px: Vector2) -> void:
	if GameManager.is_level_resolved or get_tree().paused:
		return
	rotate_y(-delta_px.x * touch_look_sensitivity)
	camera_pivot.rotate_x(-delta_px.y * touch_look_sensitivity)
	camera_pivot.rotation.x = clampf(camera_pivot.rotation.x, deg_to_rad(-75.0), deg_to_rad(75.0))


func set_touch_focusing(active: bool) -> void:
	_touch_focusing = active


func get_current_prompt() -> String:
	return _current_prompt


func _spawn_cone_gadget() -> void:
	if _cone_instance == null and get_parent() != null:
		_cone_instance = TRAFFIC_CONE_SCENE.instantiate() as Node3D
		get_parent().add_child(_cone_instance)


func get_cone_status() -> Dictionary:
	if _cone_instance == null:
		return { "deployed": false, "remaining": 0.0 }
	return {
		"deployed": bool(_cone_instance.get("is_deployed")),
		"remaining": float(_cone_instance.get("time_remaining"))
	}


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera_pivot.rotate_x(-event.relative.y * mouse_sensitivity)
		camera_pivot.rotation.x = clampf(camera_pivot.rotation.x, deg_to_rad(-75.0), deg_to_rad(75.0))
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and not GameManager.touch_controls_enabled:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device != -1 and not GameManager.touch_controls_enabled:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not GameManager.is_level_resolved:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if GameManager.is_level_resolved:
		velocity = Vector3.ZERO
		_update_box_pose(delta)
		return

	_handle_movement(delta)
	_update_box_pose(delta)
	_update_interaction_ray()
	_handle_actions()


func _handle_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if _touch_move_vec.length_squared() > 0.001:
		input_dir = (input_dir + _touch_move_vec).limit_length(1.0)
	var move_dir := (global_basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	if move_dir != Vector3.ZERO:
		velocity.x = move_dir.x * walk_speed
		velocity.z = move_dir.z * walk_speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, walk_speed * delta * 10.0)
		velocity.z = move_toward(velocity.z, 0.0, walk_speed * delta * 10.0)

	move_and_slide()


func _update_box_pose(delta: float) -> void:
	var is_focusing := Input.is_action_pressed("focus_box") or _touch_focusing
	var target_pos := _focused_box_pos if is_focusing else _relaxed_box_pos
	var target_rot := _focused_box_rot if is_focusing else _relaxed_box_rot
	var target_fov := _focused_fov if is_focusing else _relaxed_fov

	camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 10.0))

	if _shake_anim_timer > 0.0:
		_shake_anim_timer = maxf(0.0, _shake_anim_timer - delta)
		var shake_t := _shake_anim_timer / 0.4
		target_pos += Vector3(
			sin(_shake_anim_timer * 48.0) * 0.025 * shake_t,
			absf(cos(_shake_anim_timer * 40.0)) * 0.03 * shake_t,
			0.0
		)
		target_rot.z += sin(_shake_anim_timer * 44.0) * 0.16 * shake_t

	box_pivot.position = box_pivot.position.lerp(target_pos, minf(1.0, delta * 12.0))
	box_pivot.rotation = box_pivot.rotation.lerp(target_rot, minf(1.0, delta * 12.0))


func _update_interaction_ray() -> void:
	var new_prompt := ""
	var new_target: Node = null

	if interaction_ray.is_colliding():
		var collider := interaction_ray.get_collider()
		var hit_dist := camera.global_position.distance_to(interaction_ray.get_collision_point())
		var car := _resolve_car_agent(collider)
		if car != null and hit_dist <= car_flag_range:
			new_target = car
			new_prompt = "[E] Flag Car"
		else:
			var interactable := _resolve_interactable(collider)
			if interactable != null and hit_dist <= button_interact_range:
				new_target = interactable
				if interactable.has_method("get_interact_prompt"):
					new_prompt = str(interactable.call("get_interact_prompt"))
				else:
					new_prompt = "[E] Interact"

	_current_interact_target = new_target
	if new_prompt != _current_prompt:
		_current_prompt = new_prompt
		interact_prompt_changed.emit(_current_prompt)


func _handle_actions() -> void:
	if Input.is_action_just_pressed("box_shake"):
		trigger_shake_action()

	if Input.is_action_just_pressed("place_cone"):
		trigger_cone_action()

	if Input.is_action_just_pressed("interact"):
		trigger_interact_action()


func trigger_shake_action() -> void:
	var res := GameManager.trigger_box_shake(global_position)
	if bool(res["triggered"]):
		_shake_anim_timer = 0.4
		if not bool(res["in_range"]):
			status_hint_requested.emit("Too faint! Target car is beyond %.0fm." % GameManager.get_shake_range())
	elif GameManager.shake_charges <= 0:
		status_hint_requested.emit("No Box Shakes left this round!")


func trigger_cone_action() -> void:
	if _cone_instance == null:
		return
	if bool(_cone_instance.get("is_deployed")):
		_cone_instance.call("recall")
		status_hint_requested.emit("Traffic Cone picked up.")
	else:
		_deploy_cone_ahead()


func trigger_interact_action() -> void:
	if _current_interact_target == null:
		return
	if _current_interact_target.has_method("flag_car"):
		_current_interact_target.call("flag_car")
	elif _current_interact_target.has_method("press"):
		_current_interact_target.call("press")


func _deploy_cone_ahead() -> void:
	var forward := -global_basis.z
	var drop_origin := global_position + forward * 2.2 + Vector3(0, 1.2, 0)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(drop_origin, drop_origin + Vector3(0, -3.5, 0), 1)
	var hit := space.intersect_ray(query)
	var target_pos := Vector3(drop_origin.x, 0.0, drop_origin.z)
	if not hit.is_empty():
		target_pos = hit["position"] as Vector3
	_cone_instance.call("deploy", target_pos, global_rotation.y)
	status_hint_requested.emit("Traffic Cone placed! Lane halted for 10s.")


func _resolve_car_agent(node: Object) -> Node:
	if node == null or not (node is Node):
		return null
	var current: Node = node as Node
	while current != null:
		if current.has_method("flag_car"):
			return current
		current = current.get_parent()
	return null


func _resolve_interactable(node: Object) -> Node:
	if node == null or not (node is Node):
		return null
	var current: Node = node as Node
	while current != null:
		if current.has_method("press"):
			return current
		current = current.get_parent()
	return null
