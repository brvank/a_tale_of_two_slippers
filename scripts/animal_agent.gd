extends PathFollow3D
## Lightweight ambient animal (Dog, Cat, or Bird) moving along a Path3D.

@export_enum("Dog", "Cat", "Bird") var animal_type: int = 0
@export var fur_color: Color = Color(0.76, 0.56, 0.34, 1.0)
@export var move_speed: float = 2.6

@onready var quad_root: Node3D = $QuadRoot
@onready var quad_body: MeshInstance3D = $QuadRoot/Body
@onready var quad_head: MeshInstance3D = $QuadRoot/Head
@onready var quad_tail: MeshInstance3D = $QuadRoot/Tail
@onready var bird_root: Node3D = $BirdRoot
@onready var bird_body: MeshInstance3D = $BirdRoot/Body
@onready var wing_l: MeshInstance3D = $BirdRoot/WingL
@onready var wing_r: MeshInstance3D = $BirdRoot/WingR

var _anim_phase: float = 0.0


func _ready() -> void:
	_anim_phase = randf() * TAU
	_setup_appearance()


func _process(delta: float) -> void:
	progress += move_speed * delta
	_anim_phase += delta * (12.0 if animal_type == 2 else 9.0)

	if animal_type == 2:
		if bird_root:
			bird_root.position.y = 6.2 + sin(_anim_phase * 0.35) * 0.45
		var flap := sin(_anim_phase) * 0.65
		if wing_l:
			wing_l.rotation.z = flap
		if wing_r:
			wing_r.rotation.z = -flap
	else:
		if quad_root:
			quad_root.position.y = absf(sin(_anim_phase)) * 0.05
		if quad_tail:
			quad_tail.rotation.y = sin(_anim_phase * 1.4) * 0.45


func _setup_appearance() -> void:
	var is_bird := animal_type == 2
	if quad_root:
		quad_root.visible = not is_bird
		if animal_type == 1: # Cat - slightly smaller & sleeker
			quad_root.scale = Vector3(0.75, 0.78, 0.8)
		else:
			quad_root.scale = Vector3.ONE
	if bird_root:
		bird_root.visible = is_bird

	var mat := StandardMaterial3D.new()
	mat.albedo_color = fur_color
	if quad_body:
		quad_body.material_override = mat
	if quad_head:
		quad_head.material_override = mat
	if quad_tail:
		quad_tail.material_override = mat
	if bird_body:
		bird_body.material_override = mat
