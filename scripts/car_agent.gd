extends PathFollow3D
## Traffic car moving smoothly along a Path3D loop while exposing live telemetry
## (speed, acceleration, road surface, tunnel state, bump impulse) for SlipperSync.

const CarMeshBuilder := preload("res://scripts/car_mesh_builder.gd")
const SlipperMeshBuilder := preload("res://scripts/slipper_mesh_builder.gd")

enum SurfaceType { ASPHALT, COBBLESTONE, METAL_BRIDGE, GRAVEL }

@export var base_speed: float = 8.0
@export var car_color: Color = Color(0.86, 0.25, 0.22, 1.0)
@export_enum("Sedan", "Taxi", "Van") var body_style: int = 0
@export var is_target: bool = false
@export var acceleration_rate: float = 5.5
@export var braking_rate: float = 24.0
@export var emergency_braking_rate: float = 38.0
@export var corner_slowdown_factor: float = 0.5
@export var intersection_priority: int = 0

# Runtime telemetry read by SlipperSync
var current_speed: float = 0.0
var acceleration: float = 0.0
var current_surface: int = SurfaceType.ASPHALT
var in_tunnel: bool = false
var bump_impulse: float = 0.0
var puddle_impulse: float = 0.0
var roll_tilt: float = 0.0
var upcoming_turn: int = 0

@onready var visual_root: Node3D = $VisualRoot
@onready var chassis_mesh: MeshInstance3D = $VisualRoot/ChassisMesh
@onready var bumper_front: MeshInstance3D = $VisualRoot/BumperFront
@onready var bumper_rear: MeshInstance3D = $VisualRoot/BumperRear
@onready var grille_mesh: MeshInstance3D = $VisualRoot/GrilleMesh
@onready var cabin_mesh: MeshInstance3D = $VisualRoot/CabinMesh
@onready var van_body_mesh: MeshInstance3D = $VisualRoot/VanBodyMesh
@onready var taxi_sign: MeshInstance3D = $VisualRoot/TaxiSign
@onready var wheel_fl: MeshInstance3D = $VisualRoot/WheelFL
@onready var wheel_fr: MeshInstance3D = $VisualRoot/WheelFR
@onready var wheel_rl: MeshInstance3D = $VisualRoot/WheelRL
@onready var wheel_rr: MeshInstance3D = $VisualRoot/WheelRR
@onready var mirror_left: MeshInstance3D = $VisualRoot/MirrorLeft
@onready var mirror_right: MeshInstance3D = $VisualRoot/MirrorRight
@onready var headlight_left: MeshInstance3D = $VisualRoot/HeadlightLeft
@onready var headlight_right: MeshInstance3D = $VisualRoot/HeadlightRight
@onready var taillight_left: MeshInstance3D = $VisualRoot/TaillightLeft
@onready var taillight_right: MeshInstance3D = $VisualRoot/TaillightRight
@onready var car_body: AnimatableBody3D = $CarBody
@onready var front_ray: RayCast3D = $FrontRayCast
@onready var front_ray_left: RayCast3D = $FrontRayLeft
@onready var front_ray_right: RayCast3D = $FrontRayRight
@onready var hazard_left: MeshInstance3D = $VisualRoot/HazardLeft
@onready var hazard_right: MeshInstance3D = $VisualRoot/HazardRight
@onready var right_slipper_reveal: Node3D = $VisualRoot/RightSlipperReveal
@onready var slipper_sole: MeshInstance3D = $VisualRoot/RightSlipperReveal/SoleMesh
@onready var slipper_upper: MeshInstance3D = $VisualRoot/RightSlipperReveal/UpperMesh
@onready var slipper_cuff: MeshInstance3D = $VisualRoot/RightSlipperReveal/CuffMesh
@onready var slipper_lining: MeshInstance3D = $VisualRoot/RightSlipperReveal/LiningMesh
@onready var alert_label: Label3D = $VisualRoot/AlertLabel

var _hazard_timer: float = 0.0
var _wiggle_timer: float = 0.0
var _bump_visual_timer: float = 0.0
var _flagged_pause_timer: float = 0.0
var _blocked_by_car_timer: float = 0.0
var _yield_override_timer: float = 0.0
var _is_permanently_stopped: bool = false
var _release_timer: float = 0.0
var _prev_yaw: float = 0.0
var _ambient_honk_cooldown: float = 8.0
var _stationary_timer: float = 0.0

var _active_surface_zones: Array[Dictionary] = []
var _active_tunnel_zones: Array[Node] = []

var _hazard_mat_on: StandardMaterial3D
var _hazard_mat_off: StandardMaterial3D
var _sfx_player: AudioStreamPlayer3D
var _same_path_siblings: Array[PathFollow3D] = []
var _cached_curve_len: float = 0.0
var _ray_tick: int = 0
var _cached_obstacle: Dictionary = {}
var _slipper_reveal_base_y: float = 1.45
var _slipper_bob_time: float = 0.0

static var _shared_honk_wav: AudioStreamWAV
static var _shared_ambient_honk_wav: AudioStreamWAV
static var _shared_ambient_toot_wav: AudioStreamWAV
static var _shared_angry_wav: AudioStreamWAV
static var _shared_win_wav: AudioStreamWAV


func _ready() -> void:
	add_to_group("cars")
	var rays: Array[RayCast3D] = [front_ray, front_ray_left, front_ray_right]
	for ray in rays:
		if ray and car_body:
			ray.add_exception(car_body)
			ray.enabled = false

	_ray_tick = get_instance_id() % 2
	_ambient_honk_cooldown = randf_range(5.0, 14.0)
	_apply_detailed_meshes()
	_apply_car_color()
	_setup_hazard_materials()
	_setup_sfx_player()
	call_deferred("_cache_path_siblings")
	if right_slipper_reveal:
		right_slipper_reveal.visible = false
	if alert_label:
		alert_label.visible = false

	GameManager.box_shaken.connect(_on_box_shaken)
	current_speed = base_speed * 0.5
	_prev_yaw = global_rotation.y


func _physics_process(delta: float) -> void:
	if bump_impulse > 0.0:
		bump_impulse = move_toward(bump_impulse, 0.0, delta * 5.0)
	if puddle_impulse > 0.0:
		puddle_impulse = move_toward(puddle_impulse, 0.0, delta * 5.0)
	if _yield_override_timer > 0.0:
		_yield_override_timer = maxf(0.0, _yield_override_timer - delta)

	if _release_timer > 0.0:
		_release_timer = maxf(0.0, _release_timer - delta)
		if _release_timer <= 0.0:
			_is_permanently_stopped = false
			if right_slipper_reveal:
				right_slipper_reveal.visible = false
			if alert_label:
				alert_label.visible = false

	_update_visual_effects(delta)

	var desired_speed := _compute_desired_speed(delta)
	var rate := acceleration_rate
	if desired_speed < current_speed:
		rate = emergency_braking_rate if desired_speed <= 0.05 else braking_rate
	var prev_speed := current_speed
	current_speed = move_toward(current_speed, desired_speed, rate * delta)
	acceleration = (current_speed - prev_speed) / maxf(delta, 0.0001)

	progress += current_speed * delta

	var yaw_rate := wrapf(global_rotation.y - _prev_yaw, -PI, PI) / maxf(delta, 0.0001)
	_prev_yaw = global_rotation.y
	var style_roll_mult := 1.35 if body_style == 2 else 1.0
	roll_tilt = clampf(yaw_rate * current_speed * 0.018 * style_roll_mult, -0.28, 0.28)

	_update_ambient_honk(delta)


func _cache_path_siblings() -> void:
	_same_path_siblings.clear()
	var path := get_parent() as Path3D
	if path == null:
		return
	if path.curve:
		_cached_curve_len = path.curve.get_baked_length()
	for child in path.get_children():
		if child != self and child is PathFollow3D and child.is_in_group("cars"):
			_same_path_siblings.append(child as PathFollow3D)


func _compute_desired_speed(delta: float) -> float:
	if _is_permanently_stopped:
		return 0.0

	if _flagged_pause_timer > 0.0:
		_flagged_pause_timer = maxf(0.0, _flagged_pause_timer - delta)
		if _flagged_pause_timer <= 0.0 and alert_label:
			alert_label.visible = false
		return 0.0

	var effective_base := base_speed * GameManager.get_speed_multiplier()
	var desired := effective_base
	upcoming_turn = 0
	var path := get_parent() as Path3D
	if path and path.curve and _cached_curve_len > 1.0:
		var p0 := path.curve.sample_baked(fposmod(progress, _cached_curve_len))
		var p1 := path.curve.sample_baked(fposmod(progress + 2.5, _cached_curve_len))
		var p2 := path.curve.sample_baked(fposmod(progress + 5.5, _cached_curve_len))
		var d1 := (p1 - p0).normalized()
		var d2 := (p2 - p1).normalized()
		var alignment := clampf(d1.dot(d2), 0.0, 1.0)
		var turn_factor := clampf((1.0 - alignment) * 6.5, 0.0, 1.0)
		desired *= lerpf(1.0, corner_slowdown_factor, turn_factor)
		var cross_y := d1.cross(d2).y
		if absf(cross_y) > 0.14:
			upcoming_turn = 1 if cross_y < 0.0 else -1

		# Curve-aware spacing so cars on the same loop never rear-end each other around tight corners.
		var same_path_gap := _scan_same_path_gap(_cached_curve_len)
		if same_path_gap < 6.5:
			if same_path_gap <= 2.1:
				return 0.0
			desired = minf(desired, effective_base * clampf((same_path_gap - 2.1) / 4.4, 0.0, 1.0))

	_ray_tick = (_ray_tick + 1) % 2
	if _ray_tick == 0 or current_speed > 2.5:
		_cached_obstacle = _scan_front_obstacle()
	var obstacle := _cached_obstacle
	if not obstacle.is_empty():
		var dist: float = obstacle["distance"]
		var collider: Object = obstacle["collider"]
		var is_traffic_stop: bool = _is_traffic_stop_collider(collider)
		var crossing_car := _get_crossing_car(collider) if not is_traffic_stop else null
		var ignore_crossing_yield: bool = _yield_override_timer > 0.0 and crossing_car != null

		if not ignore_crossing_yield:
			var stop_dist := 1.8 if is_traffic_stop else 2.5
			if crossing_car != null and _has_lower_priority_than(crossing_car):
				# Lower-priority car yields well outside the crossing box so priority traffic clears cleanly.
				stop_dist = 4.2
			var slow_span := 4.0
			if dist <= stop_dist:
				if crossing_car != null:
					_blocked_by_car_timer += delta
					if _blocked_by_car_timer > 0.45 and _should_break_deadlock(crossing_car):
						_yield_override_timer = 1.6
						_blocked_by_car_timer = 0.0
				return 0.0
			_blocked_by_car_timer = 0.0
			desired = minf(desired, base_speed * clampf((dist - stop_dist) / slow_span, 0.0, 1.0))
	else:
		_blocked_by_car_timer = 0.0

	return desired


func _scan_same_path_gap(curve_len: float) -> float:
	var min_gap := INF
	var my_prog := fposmod(progress, curve_len)
	for other in _same_path_siblings:
		if not is_instance_valid(other):
			continue
		var other_prog := fposmod(other.progress, curve_len)
		var center_dist := fposmod(other_prog - my_prog, curve_len)
		if center_dist > 0.01:
			var bumper_gap := center_dist - 3.9
			if bumper_gap < min_gap:
				min_gap = bumper_gap
	return min_gap


func _scan_front_obstacle() -> Dictionary:
	var closest_dist := INF
	var closest_collider: Object = null

	var rays: Array[RayCast3D] = [front_ray, front_ray_left, front_ray_right]
	for ray in rays:
		if ray:
			ray.force_raycast_update()
			if ray.is_colliding():
				var d: float = ray.global_position.distance_to(ray.get_collision_point())
				if d < closest_dist:
					closest_dist = d
					closest_collider = ray.get_collider()

	if closest_collider == null:
		return {}
	return { "distance": closest_dist, "collider": closest_collider }


func _is_traffic_stop_collider(collider: Object) -> bool:
	if collider is CollisionObject3D:
		return (collider.collision_layer & 8) != 0
	return false


func _get_crossing_car(collider: Object) -> Node3D:
	if not (collider is Node):
		return null
	var other_car := _resolve_car_from_node(collider as Node) as Node3D
	if other_car == null or other_car.get_parent() == get_parent():
		return null
	if absf(global_basis.z.dot(other_car.global_basis.z)) < 0.65:
		return other_car
	return null


func _has_lower_priority_than(other_car: Node3D) -> bool:
	var other_prio: int = int(other_car.get("intersection_priority"))
	if intersection_priority != other_prio:
		return intersection_priority < other_prio
	return get_instance_id() > other_car.get_instance_id()


func _should_break_deadlock(other_car: Node3D) -> bool:
	if other_car == null:
		return false
	var other_speed: float = float(other_car.get("current_speed"))
	if other_speed >= 1.0:
		return false
	return not _has_lower_priority_than(other_car)


func _resolve_car_from_node(node: Node) -> Node:
	var cur: Node = node
	while cur != null:
		if cur.is_in_group("cars"):
			return cur
		cur = cur.get_parent()
	return null


func enter_surface_zone(zone: Node, surface_type: int) -> void:
	for entry in _active_surface_zones:
		if entry["zone"] == zone:
			return
	_active_surface_zones.append({ "zone": zone, "surface": surface_type })
	current_surface = surface_type


func exit_surface_zone(zone: Node) -> void:
	for i in range(_active_surface_zones.size() - 1, -1, -1):
		if _active_surface_zones[i]["zone"] == zone or not is_instance_valid(_active_surface_zones[i]["zone"]):
			_active_surface_zones.remove_at(i)
	if _active_surface_zones.is_empty():
		current_surface = SurfaceType.ASPHALT
	else:
		current_surface = int(_active_surface_zones.back()["surface"])


func enter_tunnel_zone(zone: Node) -> void:
	if not _active_tunnel_zones.has(zone):
		_active_tunnel_zones.append(zone)
	in_tunnel = true


func exit_tunnel_zone(zone: Node) -> void:
	_active_tunnel_zones.erase(zone)
	in_tunnel = not _active_tunnel_zones.is_empty()


func trigger_speed_bump(impulse: float = 1.0) -> void:
	bump_impulse = maxf(bump_impulse, impulse)
	_bump_visual_timer = 0.28


func trigger_puddle_splash() -> void:
	puddle_impulse = 1.0


func flag_car() -> void:
	if _is_permanently_stopped or GameManager.is_level_resolved:
		return

	var is_correct := GameManager.evaluate_flagged_car(self)
	if is_correct:
		_is_permanently_stopped = true
		if _sfx_player and _shared_win_wav:
			_sfx_player.pitch_scale = 1.0
			_sfx_player.volume_db = -4.0
			_sfx_player.stream = _shared_win_wav
			_sfx_player.play()
		if right_slipper_reveal:
			right_slipper_reveal.visible = true
		if alert_label:
			alert_label.text = "Found it!"
			alert_label.modulate = Color(0.35, 1.0, 0.55)
			alert_label.visible = true
	else:
		_flagged_pause_timer = 1.5
		_hazard_timer = 1.2
		if _sfx_player and _shared_angry_wav:
			_sfx_player.pitch_scale = 1.0
			_sfx_player.volume_db = -4.5
			_sfx_player.stream = _shared_angry_wav
			_sfx_player.play()
		if alert_label:
			alert_label.text = "HEY! Wrong car!"
			alert_label.modulate = Color(1.0, 0.35, 0.3)
			alert_label.visible = true


func release_for_next_round() -> void:
	_release_timer = 1.6


func set_appearance(new_color: Color, new_style: int) -> void:
	car_color = new_color
	body_style = new_style
	_apply_car_color()


func _on_box_shaken(in_range: bool, allow_horn: bool) -> void:
	if not is_target or _is_permanently_stopped or not in_range:
		return
	_hazard_timer = 2.0
	_wiggle_timer = 0.65
	if allow_horn and _sfx_player and _shared_honk_wav:
		_sfx_player.pitch_scale = 1.0
		_sfx_player.volume_db = -4.5
		_sfx_player.stream = _shared_honk_wav
		_sfx_player.play()


func _update_ambient_honk(delta: float) -> void:
	if is_target or _is_permanently_stopped or GameManager.is_level_resolved:
		return
	_ambient_honk_cooldown = maxf(0.0, _ambient_honk_cooldown - delta)
	if _ambient_honk_cooldown > 0.0:
		if current_speed >= 0.4:
			_stationary_timer = 0.0
		return

	# Occasional playful honk when braking hard behind traffic or waiting in a queue.
	if acceleration < -7.5 and current_speed > 1.0:
		_ambient_honk_cooldown = randf_range(7.0, 15.0)
		if randf() < 0.35:
			_play_ambient_horn()
		return

	if current_speed < 0.4:
		_stationary_timer += delta
		if _stationary_timer > 2.2:
			_ambient_honk_cooldown = randf_range(7.0, 14.0)
			_stationary_timer = 0.0
			if randf() < 0.6:
				_play_ambient_horn()
	else:
		_stationary_timer = 0.0


func _play_ambient_horn() -> void:
	if _sfx_player == null:
		return
	_sfx_player.pitch_scale = randf_range(0.92, 1.12)
	_sfx_player.volume_db = -8.0
	_sfx_player.stream = _shared_ambient_toot_wav if randf() < 0.45 else _shared_ambient_honk_wav
	_sfx_player.play()


func _update_visual_effects(delta: float) -> void:
	if _hazard_timer > 0.0:
		_hazard_timer = maxf(0.0, _hazard_timer - delta)
		var blink_on := int(floor(_hazard_timer * 6.0)) % 2 == 0
		_set_hazards(blink_on)
		if _hazard_timer <= 0.0:
			_set_hazards(false)

	if _wiggle_timer > 0.0:
		_wiggle_timer = maxf(0.0, _wiggle_timer - delta)
		var w := _wiggle_timer / 0.65
		visual_root.position.x = sin(_wiggle_timer * 24.0) * 0.22 * w
		visual_root.rotation.z = sin(_wiggle_timer * 24.0) * 0.06 * w
	else:
		visual_root.position.x = move_toward(visual_root.position.x, 0.0, delta * 3.0)
		var target_roll := clampf(-roll_tilt * 0.25, -0.055, 0.055)
		visual_root.rotation.z = lerpf(visual_root.rotation.z, target_roll, minf(1.0, delta * 6.0))

	var target_pitch := clampf(acceleration * 0.0035, -0.032, 0.032)
	visual_root.rotation.x = lerpf(visual_root.rotation.x, target_pitch, minf(1.0, delta * 7.0))

	if absf(current_speed) > 0.02:
		var wheel_spin := -(current_speed * delta) / 0.34
		for w_node in [wheel_fl, wheel_fr, wheel_rl, wheel_rr]:
			if w_node:
				w_node.rotation.x = wrapf(w_node.rotation.x + wheel_spin, -PI, PI)

	var target_steer := clampf(roll_tilt * 1.4, -0.26, 0.26)
	for fw in [wheel_fl, wheel_fr]:
		if fw:
			fw.rotation.y = lerpf(fw.rotation.y, target_steer, minf(1.0, delta * 8.0))

	if right_slipper_reveal and right_slipper_reveal.visible:
		_slipper_bob_time += delta
		right_slipper_reveal.rotation.y = wrapf(right_slipper_reveal.rotation.y + delta * 1.6, -PI, PI)
		right_slipper_reveal.position.y = _slipper_reveal_base_y + sin(_slipper_bob_time * 3.5) * 0.05

	if _bump_visual_timer > 0.0:
		_bump_visual_timer = maxf(0.0, _bump_visual_timer - delta)
		var bt := 1.0 - (_bump_visual_timer / 0.28)
		visual_root.position.y = sin(bt * PI) * 0.16
	else:
		visual_root.position.y = 0.0


func _apply_detailed_meshes() -> void:
	var m := CarMeshBuilder.get_meshes()
	if chassis_mesh:
		chassis_mesh.mesh = m["chassis"]
	if bumper_front:
		bumper_front.mesh = m["bumper_front"]
	if bumper_rear:
		bumper_rear.mesh = m["bumper_rear"]
	if grille_mesh:
		grille_mesh.mesh = m["grille"]
	if cabin_mesh:
		cabin_mesh.mesh = m["cabin"]
	if van_body_mesh:
		van_body_mesh.mesh = m["van_body"]
	if taxi_sign:
		taxi_sign.mesh = m["taxi_sign"]
	for w_node in [wheel_fl, wheel_fr, wheel_rl, wheel_rr]:
		if w_node:
			w_node.mesh = m["wheel"]
	if mirror_left:
		mirror_left.mesh = m["mirror_l"]
	if mirror_right:
		mirror_right.mesh = m["mirror_r"]
	if headlight_left:
		headlight_left.mesh = m["headlight_l"]
	if headlight_right:
		headlight_right.mesh = m["headlight_r"]
	if taillight_left:
		taillight_left.mesh = m["taillight"]
	if taillight_right:
		taillight_right.mesh = m["taillight"]
	if hazard_left:
		hazard_left.mesh = m["taillight"]
	if hazard_right:
		hazard_right.mesh = m["taillight"]

	SlipperMeshBuilder.apply_to_slipper(slipper_sole, slipper_upper, slipper_cuff, slipper_lining, false)


func _apply_car_color() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = car_color
	mat.metallic = 0.22
	mat.roughness = 0.30
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.45
	mat.clearcoat_roughness = 0.18
	if chassis_mesh:
		chassis_mesh.set_surface_override_material(0, mat)
	if cabin_mesh:
		cabin_mesh.set_surface_override_material(0, mat)
		cabin_mesh.visible = body_style != 2
	if mirror_left:
		mirror_left.material_override = mat
	if mirror_right:
		mirror_right.material_override = mat
	if van_body_mesh:
		var van_mat := StandardMaterial3D.new()
		van_mat.albedo_color = car_color.lightened(0.08)
		van_mat.metallic = 0.18
		van_mat.roughness = 0.36
		van_mat.clearcoat_enabled = true
		van_mat.clearcoat = 0.35
		van_mat.clearcoat_roughness = 0.22
		van_body_mesh.set_surface_override_material(0, van_mat)
		van_body_mesh.visible = body_style == 2

	if taxi_sign:
		taxi_sign.visible = body_style == 1

	_slipper_reveal_base_y = 1.72 if body_style == 2 else (1.62 if body_style == 1 else 1.45)
	if right_slipper_reveal:
		right_slipper_reveal.position.y = _slipper_reveal_base_y


func _setup_hazard_materials() -> void:
	_hazard_mat_off = StandardMaterial3D.new()
	_hazard_mat_off.albedo_color = Color(0.45, 0.16, 0.06)

	_hazard_mat_on = StandardMaterial3D.new()
	_hazard_mat_on.albedo_color = Color(1.0, 0.62, 0.1)
	_hazard_mat_on.emission_enabled = true
	_hazard_mat_on.emission = Color(1.0, 0.55, 0.05)
	_hazard_mat_on.emission_energy_multiplier = 2.5

	_set_hazards(false)


func _set_hazards(active: bool) -> void:
	var mat := _hazard_mat_on if active else _hazard_mat_off
	if hazard_left:
		hazard_left.material_override = mat
	if hazard_right:
		hazard_right.material_override = mat


func _setup_sfx_player() -> void:
	_sfx_player = AudioStreamPlayer3D.new()
	_sfx_player.unit_size = 7.0
	_sfx_player.max_distance = 55.0
	_sfx_player.volume_db = -6.0
	add_child(_sfx_player)

	if _shared_honk_wav == null:
		_shared_honk_wav = _build_honk_wav()
	if _shared_ambient_honk_wav == null:
		_shared_ambient_honk_wav = _build_ambient_honk_wav()
	if _shared_ambient_toot_wav == null:
		_shared_ambient_toot_wav = _build_ambient_toot_wav()
	if _shared_angry_wav == null:
		_shared_angry_wav = _build_angry_wav()
	if _shared_win_wav == null:
		_shared_win_wav = _build_win_wav()


func _build_ambient_toot_wav() -> AudioStreamWAV:
	var mix_rate := 22050
	var duration := 0.28
	var sample_count := int(mix_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)

	for i in sample_count:
		var t := float(i) / float(mix_rate)
		var env := 0.0
		if t < 0.09:
			env = sin((t / 0.09) * PI)
		elif t >= 0.14 and t < 0.26:
			env = sin(((t - 0.14) / 0.12) * PI)
		var wave := (sin(t * TAU * 415.0) + sin(t * TAU * 523.0)) * 0.24
		var pcm := clampi(int(clampf(wave * env, -0.8, 0.8) * 32767.0), -32768, 32767)
		bytes[i * 2] = pcm & 0xFF
		bytes[i * 2 + 1] = (pcm >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = bytes
	return wav


func _build_ambient_honk_wav() -> AudioStreamWAV:
	var mix_rate := 22050
	var duration := 0.16
	var sample_count := int(mix_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)

	for i in sample_count:
		var t := float(i) / float(mix_rate)
		var env := sin((t / duration) * PI)
		var wave := (sin(t * TAU * 349.0) + sin(t * TAU * 440.0)) * 0.22
		var pcm := clampi(int(clampf(wave * env, -0.8, 0.8) * 32767.0), -32768, 32767)
		bytes[i * 2] = pcm & 0xFF
		bytes[i * 2 + 1] = (pcm >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = bytes
	return wav


func _build_honk_wav() -> AudioStreamWAV:
	# Startled double "BEEP-BEEP!" car horn
	var mix_rate := 22050
	var duration := 0.42
	var sample_count := int(mix_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)

	for i in sample_count:
		var t := float(i) / float(mix_rate)
		var env := 0.0
		if t < 0.14:
			env = sin((t / 0.14) * PI)
		elif t >= 0.20 and t < 0.40:
			env = sin(((t - 0.20) / 0.20) * PI)
		var wave := (sin(t * TAU * 392.0) + sin(t * TAU * 494.0)) * 0.32
		var val := clampf(wave * env, -0.9, 0.9)
		var pcm := clampi(int(val * 32767.0), -32768, 32767)
		bytes[i * 2] = pcm & 0xFF
		bytes[i * 2 + 1] = (pcm >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = bytes
	return wav


func _build_angry_wav() -> AudioStreamWAV:
	# Low angry horn blast + comedic gibberish warble
	var mix_rate := 22050
	var duration := 0.72
	var sample_count := int(mix_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)

	for i in sample_count:
		var t := float(i) / float(mix_rate)
		var val := 0.0
		if t < 0.28:
			var env := sin((t / 0.28) * PI)
			val = (sin(t * TAU * 220.0) + sin(t * TAU * 277.0)) * 0.35 * env
		else:
			var gt := t - 0.28
			var env := (1.0 - (gt / 0.44)) * absf(sin(gt * TAU * 9.0))
			var gibber_freq := 320.0 + sin(gt * TAU * 14.0) * 110.0
			val = sin(t * TAU * gibber_freq) * 0.45 * env
		var pcm := clampi(int(clampf(val, -0.9, 0.9) * 32767.0), -32768, 32767)
		bytes[i * 2] = pcm & 0xFF
		bytes[i * 2 + 1] = (pcm >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = bytes
	return wav


func _build_win_wav() -> AudioStreamWAV:
	# Celebratory C5-E5-G5 arpeggio chime
	var mix_rate := 22050
	var duration := 0.55
	var sample_count := int(mix_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)

	for i in sample_count:
		var t := float(i) / float(mix_rate)
		var freq := 523.25
		if t >= 0.30:
			freq = 783.99
		elif t >= 0.15:
			freq = 659.25
		var env := 1.0 - (t / duration)
		var val := sin(t * TAU * freq) * 0.48 * env
		var pcm := clampi(int(val * 32767.0), -32768, 32767)
		bytes[i * 2] = pcm & 0xFF
		bytes[i * 2 + 1] = (pcm >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.data = bytes
	return wav
