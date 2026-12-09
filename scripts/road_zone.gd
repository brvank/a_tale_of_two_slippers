extends Area3D
## Environmental road zone that notifies passing CarAgent instances of surface changes,
## speed bumps, or tunnel entry/exit.

enum ZoneType { COBBLESTONE, METAL_BRIDGE, GRAVEL, SPEED_BUMP, TUNNEL, PUDDLE }

@export var zone_type: ZoneType = ZoneType.COBBLESTONE
@export var bump_impulse: float = 1.0
@export var zone_size: Vector3 = Vector3(4.5, 2.5, 6.0)

@onready var collision_shape: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	if collision_shape:
		var box := BoxShape3D.new()
		box.size = zone_size
		collision_shape.shape = box
		collision_shape.position.y = zone_size.y * 0.5
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)


func _on_body_entered(body: Node3D) -> void:
	_handle_enter(_resolve_car_agent(body))


func _on_body_exited(body: Node3D) -> void:
	_handle_exit(_resolve_car_agent(body))


func _on_area_entered(area: Area3D) -> void:
	_handle_enter(_resolve_car_agent(area))


func _on_area_exited(area: Area3D) -> void:
	_handle_exit(_resolve_car_agent(area))


func _handle_enter(car: Node3D) -> void:
	if car == null:
		return

	match zone_type:
		ZoneType.COBBLESTONE:
			if car.has_method("enter_surface_zone"):
				car.call("enter_surface_zone", self, 1)
			else:
				car.set("current_surface", 1)
		ZoneType.METAL_BRIDGE:
			if car.has_method("enter_surface_zone"):
				car.call("enter_surface_zone", self, 2)
			else:
				car.set("current_surface", 2)
		ZoneType.GRAVEL:
			if car.has_method("enter_surface_zone"):
				car.call("enter_surface_zone", self, 3)
			else:
				car.set("current_surface", 3)
		ZoneType.SPEED_BUMP:
			if car.has_method("trigger_speed_bump"):
				car.call("trigger_speed_bump", bump_impulse)
		ZoneType.TUNNEL:
			if car.has_method("enter_tunnel_zone"):
				car.call("enter_tunnel_zone", self)
			else:
				car.set("in_tunnel", true)
		ZoneType.PUDDLE:
			if car.has_method("trigger_puddle_splash"):
				car.call("trigger_puddle_splash")


func _handle_exit(car: Node3D) -> void:
	if car == null:
		return

	match zone_type:
		ZoneType.COBBLESTONE, ZoneType.METAL_BRIDGE, ZoneType.GRAVEL:
			if car.has_method("exit_surface_zone"):
				car.call("exit_surface_zone", self)
			else:
				car.set("current_surface", 0)
		ZoneType.TUNNEL:
			if car.has_method("exit_tunnel_zone"):
				car.call("exit_tunnel_zone", self)
			else:
				car.set("in_tunnel", false)


func _resolve_car_agent(node: Node) -> Node3D:
	var current: Node = node
	while current != null:
		if current.is_in_group("cars"):
			return current as Node3D
		current = current.get_parent()
	return null
