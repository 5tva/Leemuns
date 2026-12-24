class_name LemurMoves
extends RefCounted
## A 19 second loop that shows his joints working: look around, wave, reach up high, out wide and
## across, hop twice, shake his head.
## Blinking, ears, tongue, breathing and tail come from LemurLife, not from here.

const LENGTH := 19.0


static func _in_out(t: float, start: float, end: float, fade := 0.45) -> float:
	return smoothstep(start, start + fade, t) * (1.0 - smoothstep(end - fade, end, t))


static func _hop_height(p: float) -> float:
	if p < 0.25:
		return -0.11 * smoothstep(0.0, 0.25, p)
	if p < 0.36:
		return lerpf(-0.11, 0.07, pow((p - 0.25) / 0.11, 1.5))
	if p < 0.76:
		var q := (p - 0.36) / 0.40
		return 0.07 + 4.0 * 0.36 * q * (1.0 - q)
	if p < 0.86:
		return lerpf(0.07, -0.09, smoothstep(0.0, 1.0, (p - 0.76) / 0.10))
	return -0.09 * (1.0 - smoothstep(0.86, 1.0, p))


static func pose(lemur: Lemur, time: float) -> void:
	var t := fposmod(time, LENGTH)
	var s := lemur.skeleton
	var wave := _in_out(t, 2.9, 6.0)
	var high := _in_out(t, 6.3, 8.6, 0.8)
	var wide := _in_out(t, 7.9, 10.0, 0.8)
	var across := _in_out(t, 10.2, 12.8, 0.8)
	var hop := 0.0
	var air := 0.0
	if t > 13.2 and t < 16.4:
		var p := fposmod(t - 13.2, 1.6) / 1.6
		hop = _hop_height(p)
		air = sin(clampf((p - 0.36) / 0.40, 0.0, 1.0) * PI)
	var shake := sin((t - 16.9) * TAU * 2.6) * _in_out(t, 16.9, 18.1, 0.25)
	var right_busy := clampf(wave + high + wide, 0.0, 1.0)

	# Body: bobs, leans onto the planted hand while the other is busy, tips a little when hopping.
	var hips := s.find_bone("Hips")
	s.set_bone_pose_position(hips, s.get_bone_rest(hips).origin + Vector3(0.05 * (right_busy - across), hop, 0.0))
	lemur.turn("Hips", Vector3(-0.10 * air, 0.0, -0.10 * right_busy + 0.08 * across))
	lemur.turn("Chest", Vector3(0.0, -0.10 * across, -0.05 * right_busy + 0.04 * across))

	# Head: looks left, then right, tilts while waving, then watches the reaching hand.
	var look := 0.55 * _in_out(t, 0.4, 1.6) - 0.55 * _in_out(t, 1.5, 2.8) - 0.30 * high - 0.45 * wide - 0.35 * across
	var up := 0.28 * high
	lemur.turn("Neck", Vector3(-up * 0.3, look * 0.35 + shake * 0.12, 0.06 * wave))
	lemur.turn("Head", Vector3(-hop * 0.35 - up * 0.7, look * 0.65 + shake * 0.34, 0.16 * wave))

	# Hands: planted on the ground unless they are busy or in the air.
	var stand := lemur.rest("RightUpperArm").origin
	for side: String in ["Left", "Right"]:
		var out := 1.0 if side == "Left" else -1.0
		var hand := lemur.rest(side + "Hand")
		var lift := maxf(hop - 0.07, 0.0)
		hand.origin += Vector3(-out * 0.03 * air, lift + 0.05 * air, -0.03 * air)
		hand.basis = Basis(Vector3.RIGHT, 0.55 * air) * hand.basis
		if side == "Right":
			var swing := sin((t - 3.2) * TAU * 1.7) * wave
			var palm_out := Basis(Vector3.RIGHT, -1.95) * lemur.rest("RightHand").basis
			hand = _toward(hand, Transform3D(Basis(Vector3.BACK, 0.32 * swing) * palm_out, stand + Vector3(-0.32 - 0.07 * swing, 0.33, 0.18)), wave)
			hand = _toward(hand, Transform3D(palm_out, stand + Vector3(-0.12, 0.70, 0.12)), high)
			hand = _toward(hand, Transform3D(Basis(Vector3.BACK, 1.35) * palm_out, stand + Vector3(-0.72, 0.10, 0.05)), wide)
		else:
			hand = _toward(hand, Transform3D(Basis(Vector3.BACK, 1.2) * Basis(Vector3.RIGHT, -1.95) * lemur.rest("LeftHand").basis, lemur.rest("LeftUpperArm").origin + Vector3(-0.30, 0.02, 0.42)), across)
		lemur.reach(side, hand)
		var curl := 0.35 * air + (0.10 * sin(t * 9.0) * wave if side == "Right" else 0.0)
		for finger: String in ["Index", "Middle", "Thumb"]:
			lemur.turn(side + finger + "Proximal", Vector3(curl, 0.0, 0.0))
			lemur.turn(side + finger + "Distal", Vector3(curl, 0.0, 0.0))


## Moves a hand part of the way to a new spot, swinging it out in front of him so it clears his body.
static func _toward(from: Transform3D, to: Transform3D, amount: float) -> Transform3D:
	if amount <= 0.0:
		return from
	var turned := from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), amount)
	var out := signf(from.origin.x)
	return Transform3D(Basis(turned), from.origin.lerp(to.origin, amount) + Vector3(0.08 * out, 0.0, 0.10) * sin(amount * PI))
