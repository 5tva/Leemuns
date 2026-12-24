class_name LemurLook
extends Node3D
## Shows the player as the lemur: his eyes go where the player's eyes are and his paws where
## the paws really are. The model does the rest, from elbows to tail (see the lemur folder).

## Makes him sit on the ground when the player's head is at resting height.
const SCALE := 0.93
## The model faces +Z, but Godot's cameras face -Z.
const ABOUT_FACE := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1))
## These spots are in the model's resting pose. The palm is the middle of the paw's ball, so
## his fingers lie exactly on whatever the paw touches.
const EYES := Vector3(0, 0.967, 0.174)
const LEFT_PALM := Vector3(0.37, 0.0645, 0.125)
## How much of a nod or tilt the neck takes, leaving the rest to the head.
const NECK_SHARE := 0.35
const HEAD_BONES: Array[String] = ["Neck", "Head", "LeftEye", "RightEye", "LeftEyelid", "RightEyelid",
		"LeftEar", "RightEar", "Tongue1", "Tongue2"]

@export var body: LemurBody
## Hides his head from the player who is looking out of it. Its shadow stays.
@export var first_person := true:
	set(value):
		first_person = value
		_show_head()

var _head_mesh: MeshInstance3D

@onready var lemur: Lemur = $Lemur


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = Transform3D.IDENTITY
	body.lemur = lemur
	_split_head()
	_show_head()


func _process(_delta: float) -> void:
	pose(lemur, head_now(), [hand_now(LemurBody.LEFT), hand_now(LemurBody.RIGHT)])


## The player's head in the world, as it is being drawn this frame.
func head_now() -> Transform3D:
	return body.get_global_transform_interpolated() * body.head_pose


## A hand in the world, as it is being drawn this frame.
func hand_now(index: int) -> Transform3D:
	# On a flat screen the body is drawn between physics ticks, so shift the hands to match.
	var shift := body.get_global_transform_interpolated().origin - body.global_position
	return Transform3D(body.global_basis * body.hand_poses[index].basis, body.hands[index].position + shift)


## Poses a lemur from a head and two hands in the world. They all face -Z, and a hand's +Y
## is the back of the hand.
static func pose(who: Lemur, head: Transform3D, hands: Array[Transform3D]) -> void:
	var facing := Basis(Vector3.UP, head.basis.get_euler().y)
	var skeleton := who.skeleton
	var tilt := (ABOUT_FACE * (facing.inverse() * head.basis) * ABOUT_FACE).get_rotation_quaternion()
	_face(skeleton, "Neck", Quaternion.IDENTITY.slerp(tilt, NECK_SHARE))
	_face(skeleton, "Head", tilt)

	var head_bone := skeleton.find_bone("Head")
	var eyes := skeleton.get_bone_global_pose(head_bone) * skeleton.get_bone_global_rest(head_bone).affine_inverse() * EYES
	var stance := (facing * ABOUT_FACE).scaled(Vector3.ONE * SCALE)
	who.global_transform = Transform3D(stance, head.origin - stance * eyes)

	for i in 2:
		var side := "Left" if i == LemurBody.LEFT else "Right"
		var palm := LEFT_PALM * Vector3(1.0 if i == LemurBody.LEFT else -1.0, 1, 1)
		var rest := who.rest(side + "Hand")
		var turned := (facing * ABOUT_FACE).inverse() * hands[i].basis.orthonormalized() * ABOUT_FACE
		var at := skeleton.global_transform.affine_inverse() * hands[i].origin
		who.reach(side, Transform3D(turned * rest.basis, at + turned * (rest.origin - palm)))


## Turns a joint away from its resting direction, measured in the skeleton's own space.
static func _face(skeleton: Skeleton3D, joint: String, turned: Quaternion) -> void:
	var bone := skeleton.find_bone(joint)
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.get_rotation_quaternion()
	var rest := skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, parent.inverse() * turned * rest)


func _show_head() -> void:
	if _head_mesh:
		_head_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if first_person \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Splits the model in two, so the head can cast a shadow without being drawn.
func _split_head() -> void:
	var whole: MeshInstance3D = lemur.find_children("*", "MeshInstance3D", true, false)[0]
	var arrays := whole.mesh.surface_get_arrays(0)
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var per_vertex := bones.size() / (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

	var head_binds := {}
	for bind in whole.skin.get_bind_count():
		var bone := whole.skin.get_bind_bone(bind)
		var joint := whole.skin.get_bind_name(bind) if bone < 0 else StringName(lemur.skeleton.get_bone_name(bone))
		head_binds[bind] = String(joint) in HEAD_BONES

	var head_corners := PackedInt32Array()
	var body_corners := PackedInt32Array()
	for i in range(0, corners.size(), 3):
		var headness := 0.0
		for k in 3:
			var first := corners[i + k] * per_vertex
			for w in per_vertex:
				if head_binds[bones[first + w]]:
					headness += weights[first + w]
		(head_corners if headness > 1.5 else body_corners).append_array(corners.slice(i, i + 3))

	_head_mesh = whole.duplicate()
	_head_mesh.name = "HeadMesh"
	whole.add_sibling(_head_mesh)
	_head_mesh.mesh = _with_corners(arrays, head_corners)
	whole.mesh = _with_corners(arrays, body_corners)


func _with_corners(arrays: Array, corners: PackedInt32Array) -> ArrayMesh:
	var part := arrays.duplicate()
	part[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	var eight := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if (part[Mesh.ARRAY_BONES] as PackedInt32Array).size() == 8 * (part[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() else 0
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part, [], {}, eight)
	return mesh
