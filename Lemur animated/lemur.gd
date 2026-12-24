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

const SHADER := preload("res://lemur.gdshader")
const FUR := preload("res://fur.png")

var skeleton: Skeleton3D
var _material: ShaderMaterial


func _ready() -> void:
	skeleton = find_children("*", "Skeleton3D", true, false)[0]
	var mesh: MeshInstance3D = find_children("*", "MeshInstance3D", true, false)[0]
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


## Put a hand ("Left" or "Right") at a spot in the skeleton's space. The shoulder and elbow follow.
func reach(side: String, hand: Transform3D, elbow_hint := Vector3.ZERO) -> void:
	var upper := skeleton.find_bone(side + "UpperArm")
	var lower := skeleton.find_bone(side + "LowerArm")
	var wrist := skeleton.find_bone(side + "Hand")
	var chest := skeleton.get_bone_global_pose(skeleton.get_bone_parent(upper))
	var shoulder := chest * skeleton.get_bone_rest(upper).origin
	var a := skeleton.get_bone_rest(lower).origin.length()
	var b := skeleton.get_bone_rest(wrist).origin.length()
	var to := hand.origin - shoulder
	var d := clampf(to.length(), absf(a - b) + 0.01, a + b - 0.002)
	var dir := to.normalized()
	if elbow_hint == Vector3.ZERO:
		var s := rest(side + "UpperArm").origin
		elbow_hint = chest.basis * rest("Chest").basis.inverse() * (rest(side + "LowerArm").origin - s.lerp(rest(side + "Hand").origin, 0.5))
	var pole := (elbow_hint - dir * elbow_hint.dot(dir)).normalized()
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var elbow := shoulder + dir * along + pole * sqrt(maxf(a * a - along * along, 0.0))
	var hinge := pole.cross(dir).normalized()
	var ub := _aim(elbow - shoulder, hinge)
	var lb := _aim(shoulder + dir * d - elbow, hinge)
	skeleton.set_bone_pose_rotation(upper, (chest.basis.inverse() * ub).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(lower, (ub.inverse() * lb).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(wrist, (lb.inverse() * hand.basis).get_rotation_quaternion())


func _aim(y: Vector3, x: Vector3) -> Basis:
	y = y.normalized()
	x = (x - y * x.dot(y)).normalized()
	return Basis(x, y, x.cross(y))
