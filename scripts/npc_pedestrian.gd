extends PathFollow3D
## Lightweight sidewalk pedestrian NPC that strolls along a Path3D with a simple limb walk cycle.

@export var walk_speed: float = 1.75
@export var shirt_color: Color = Color(0.26, 0.56, 0.86, 1.0)
@export var pants_color: Color = Color(0.22, 0.24, 0.3, 1.0)
@export var hair_color: Color = Color(0.25, 0.16, 0.1, 1.0)

@onready var body_pivot: Node3D = $BodyPivot
@onready var torso_mesh: MeshInstance3D = $BodyPivot/Torso
@onready var hair_mesh: MeshInstance3D = $BodyPivot/Head/Hair
@onready var leg_l: MeshInstance3D = $BodyPivot/LegL
@onready var leg_r: MeshInstance3D = $BodyPivot/LegR
@onready var arm_l: MeshInstance3D = $BodyPivot/ArmL
@onready var arm_r: MeshInstance3D = $BodyPivot/ArmR

var _walk_phase: float = 0.0


func _ready() -> void:
	_walk_phase = randf() * TAU
	_apply_colors()


func _process(delta: float) -> void:
	progress += walk_speed * delta
	_walk_phase += delta * walk_speed * 4.8

	var swing := sin(_walk_phase) * 0.45
	if leg_l:
		leg_l.rotation.x = swing
	if leg_r:
		leg_r.rotation.x = -swing
	if arm_l:
		arm_l.rotation.x = -swing * 0.75
	if arm_r:
		arm_r.rotation.x = swing * 0.75
	if body_pivot:
		body_pivot.position.y = absf(sin(_walk_phase)) * 0.045


func _apply_colors() -> void:
	if torso_mesh:
		var m := StandardMaterial3D.new()
		m.albedo_color = shirt_color
		torso_mesh.material_override = m
	if leg_l and leg_r:
		var pm := StandardMaterial3D.new()
		pm.albedo_color = pants_color
		leg_l.material_override = pm
		leg_r.material_override = pm
	if hair_mesh:
		var hm := StandardMaterial3D.new()
		hm.albedo_color = hair_color
		hair_mesh.material_override = hm
