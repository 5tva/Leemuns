@tool
class_name Lemur
extends Node3D
## The Leemuns lemur with joints. Pick the two player colours here; white never changes.

@export var fur_color := Color("8d8580"):
	set(value):
		fur_color = value
		_apply_colors()
@export var marking_color := Color("2b2830"):
	set(value):
		marking_color = value
		_apply_colors()

const SHADER := preload("res://lemur/lemur.gdshader")
const FUR := preload("res://lemur/fur.png")

var skeleton: Skeleton3D
var _material: ShaderMaterial
var _bind := {}


func _ready() -> void:
	skeleton = find_children("*", "Skeleton3D", true, false)[0]
	var mesh: MeshInstance3D = find_children("*", "MeshInstance3D", true, false)[0]
	_read_bind(mesh)
	for side: String in ["Left", "Right"]:
		settle(side)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("fur_tex", FUR)
	mesh.material_override = _material
	# The box Godot uses to decide if he is on screen has to cover raised arms and a swinging tail.
	mesh.custom_aabb = AABB(Vector3(-1.2, -0.6, -1.4), Vector3(2.4, 2.6, 2.4))
	_apply_colors()


func _apply_colors() -> void:
	if _material:
		_material.set_shader_parameter("fur_color", fur_color)
		_material.set_shader_parameter("marking_color", marking_color)


## Turn a joint by an angle (radians) around one of its own axes, measured from his resting pose.
## X bends: elbows and fingers curl, the head nods, the tail lifts.
func turn(joint: String, euler: Vector3) -> void:
	var i := skeleton.find_bone(joint)
	skeleton.set_bone_pose_rotation(i, skeleton.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion.from_euler(euler))


## Where a joint sits in his resting pose, in the skeleton's space.
func rest(joint: String) -> Transform3D:
	return skeleton.get_bone_global_rest(skeleton.find_bone(joint))


## Put a hand ("Left" or "Right") at a spot in the skeleton's space. The shoulder, elbow and wrist follow.
## His arms never get longer: past full reach the hand stops at the end of the arm.
## The elbow finds its own comfortable place. Pass elbow_hint only to force a direction.
func reach(side: String, hand: Transform3D, elbow_hint := Vector3.ZERO) -> void:
	var blade := skeleton.find_bone(side + "Shoulder")
	var upper := skeleton.find_bone(side + "UpperArm")
	var lower := skeleton.find_bone(side + "LowerArm")
	var wrist := skeleton.find_bone(side + "Hand")
	var out := 1.0 if side == "Left" else -1.0
	var chest := skeleton.get_bone_global_pose(skeleton.get_bone_parent(blade)) * rest("Chest").affine_inverse()
	var a := skeleton.get_bone_rest(lower).origin.length()
	var b := skeleton.get_bone_rest(wrist).origin.length()

	# Shoulder blade: lifts when he reaches up, and slides after the hand at the end of a long reach.
	var pivot := rest(side + "Shoulder").origin
	var socket := rest(side + "UpperArm").origin
	var to := chest.affine_inverse() * hand.origin - socket
	var dir := to.normalized()
	var far := smoothstep(0.90, 1.06, to.length() / (a + b))
	var shift := Vector3(dir.x, dir.y * (1.0 if dir.y > 0.0 else 0.35), dir.z) * 0.045 * far
	shift += Vector3(out * 0.045, 0.055, -0.01) * smoothstep(0.1, 0.95, dir.y)
	var lift := Basis(Quaternion((socket - pivot).normalized(), (socket + shift - pivot).normalized()))
	var blade_basis := chest.basis * lift * rest(side + "Shoulder").basis
	skeleton.set_bone_pose_rotation(blade, ((chest.basis * rest("Chest").basis).inverse() * blade_basis).get_rotation_quaternion())
	var slide := socket + shift - (pivot + lift * (socket - pivot))
	skeleton.set_bone_pose_position(blade, skeleton.get_bone_rest(blade).origin + rest("Chest").basis.inverse() * slide)
	var shoulder := chest * (socket + shift)

	# Upper arm and forearm.
	to = hand.origin - shoulder
	var d := clampf(to.length(), absf(a - b) + 0.12, a + b - 0.002)
	dir = to.normalized()
	var hint := elbow_hint if elbow_hint != Vector3.ZERO else chest.basis * _elbow_side(chest.basis.inverse() * dir, out)
	var pole := (hint - dir * hint.dot(dir)).normalized()
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var height := sqrt(maxf(a * a - along * along, 0.0))
	var elbow := shoulder + dir * along + pole * height
	var hinge := pole.cross(dir).normalized()
	var ub := _aim(elbow - shoulder, hinge)
	var lb := _aim(shoulder + dir * d - elbow, hinge)
	skeleton.set_bone_pose_rotation(upper, (blade_basis.inverse() * ub).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(lower, (ub.inverse() * lb).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(wrist, (lb.inverse() * hand.basis).get_rotation_quaternion())
	settle(side)


## Spreads each bend of the arm over the skin around the joint, so it never pinches or stretches.
## reach() does this for you. Call it yourself only after turning arm joints by hand.
func settle(side: String) -> void:
	var up_bind: Basis = _bind[side + "Shoulder"].inverse() * _bind[side + "UpperArm"]
	var up := Basis(_turned(side + "UpperArm"))
	var swing := Quaternion(up_bind.y.normalized(), up.y.normalized())
	_put(side + "ShoulderBlend", Quaternion.IDENTITY.slerp(swing, 0.5) * up_bind.get_rotation_quaternion())
	var straight := swing * up_bind.get_rotation_quaternion()
	var roll := _twist(Basis(straight.inverse() * _turned(side + "UpperArm")))
	_put(side + "UpperArmSwing", straight * Quaternion(Vector3.UP, roll * 0.4 * (1.0 - smoothstep(2.0, 3.1, absf(roll)))))
	var elbow_bind: Quaternion = (_bind[side + "UpperArm"].inverse() * _bind[side + "LowerArm"]).get_rotation_quaternion()
	_put(side + "ElbowBlend", elbow_bind.slerp(_turned(side + "LowerArm"), 0.5))
	var wrist_bind: Quaternion = (_bind[side + "LowerArm"].inverse() * _bind[side + "Hand"]).get_rotation_quaternion()
	var hand := _turned(side + "Hand")
	roll = _twist(Basis(hand * wrist_bind.inverse()))
	var turned := Quaternion(Vector3.UP, roll * lerpf(0.75, 1.0, smoothstep(2.0, 3.1, absf(roll))))
	_put(side + "ForearmTwist", turned)
	_put(side + "WristBlend", (turned * wrist_bind).slerp(hand, 0.5))


# Which way the elbow points for each direction he can reach in (left arm: x is out, y up, z forward).
const ELBOWS := [
	[Vector3(0.30, -0.95, 0.07), Vector3(0.65, 0.10, -0.75)],
	[Vector3(0.00, 0.00, 1.00), Vector3(0.61, -0.79, -0.00)],
	[Vector3(0.00, 1.00, 0.00), Vector3(0.36, -0.27, -0.27)],
	[Vector3(1.00, 0.00, 0.00), Vector3(-0.01, -0.69, -0.71)],
	[Vector3(-0.71, 0.00, 0.71), Vector3(0.82, 0.33, 0.37)],
	[Vector3(-0.51, 0.61, 0.61), Vector3(-0.20, -0.44, 0.17)],
	[Vector3(0.00, 0.00, -1.00), Vector3(0.00, -0.09, 0.12)],
	[Vector3(0.20, -0.69, -0.69), Vector3(-0.34, 0.05, -0.55)],
	[Vector3(0.71, 0.00, -0.71), Vector3(-0.10, -0.13, -0.09)],
	[Vector3(0.71, 0.71, 0.00), Vector3(0.29, -0.36, -0.85)],
	[Vector3(0.00, 0.71, 0.71), Vector3(0.98, -0.32, 0.34)],
	[Vector3(0.00, -0.71, 0.71), Vector3(0.90, -0.39, -0.46)],
	[Vector3(0.71, -0.71, 0.00), Vector3(0.25, 0.24, -0.94)],
	[Vector3(-0.61, -0.61, 0.51), Vector3(0.30, -0.39, 0.51)],
	[Vector3(0.50, 0.50, 0.70), Vector3(0.79, -0.52, -0.12)],
	[Vector3(0.50, -0.50, 0.70), Vector3(0.72, -0.27, -0.56)],
	[Vector3(0.50, 0.50, -0.70), Vector3(-0.23, -0.43, -0.25)],
	[Vector3(0.61, -0.51, -0.61), Vector3(0.32, -0.03, -0.64)],
	[Vector3(0.00, 0.60, -0.80), Vector3(-0.02, -0.32, -0.28)],
	[Vector3(-0.50, 0.86, 0.10), Vector3(0.18, 0.10, -0.34)],
	[Vector3(-0.30, -0.90, 0.30), Vector3(-0.16, 0.47, 0.19)],
	[Vector3(0.00, -1.00, 0.00), Vector3(0.50, 0.10, -0.23)],
	[Vector3(-0.30, 0.30, 0.90), Vector3(0.62, -0.48, 0.13)],
	[Vector3(-0.41, -0.30, -0.86), Vector3(-0.05, 0.09, -0.38)],
	[Vector3(0.91, 0.35, 0.20), Vector3(0.19, -0.56, -0.75)],
	[Vector3(0.91, -0.35, 0.20), Vector3(0.20, -0.28, -0.89)],
]


func _elbow_side(dir: Vector3, out: float) -> Vector3:
	var v := Vector3(dir.x * out, dir.y, dir.z)
	var sum := Vector3.ZERO
	for e: Array in ELBOWS:
		var n: Vector3 = e[0]
		sum += e[1] * exp(9.0 * (n.normalized().dot(v) - 1.0))
	return Vector3(sum.x * out, sum.y, sum.z)


func _aim(y: Vector3, x: Vector3) -> Basis:
	y = y.normalized()
	x = (x - y * x.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


# How far a turn rolls around the length of the arm.
func _twist(turned: Basis) -> float:
	var q := turned.get_rotation_quaternion()
	return wrapf(2.0 * atan2(q.y, q.w), -PI, PI)


func _turned(joint: String) -> Quaternion:
	return skeleton.get_bone_pose_rotation(skeleton.find_bone(joint))


func _put(joint: String, turned: Quaternion) -> void:
	skeleton.set_bone_pose_rotation(skeleton.find_bone(joint), turned)


# The pose his skin was attached in: arms held half way out, so no reach is ever far from it.
func _read_bind(mesh: MeshInstance3D) -> void:
	for i in mesh.skin.get_bind_count():
		var joint := String(mesh.skin.get_bind_name(i))
		if joint.is_empty():
			joint = skeleton.get_bone_name(mesh.skin.get_bind_bone(i))
		_bind[joint] = mesh.skin.get_bind_pose(i).affine_inverse().basis.orthonormalized()
