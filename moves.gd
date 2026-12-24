class_name LemurMoves
extends RefCounted
## A 12 second loop that shows his joints working: look around, wave, hop twice, shake his head.
## Blinking, ears, tongue, breathing and tail come from LemurLife, not from here.

const LENGTH := 12.0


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
	var wave := _in_out(t, 2.9, 6.2)
	var hop := 0.0
	var air := 0.0
	if t > 6.8 and t < 10.0:
		var p := fposmod(t - 6.8, 1.6) / 1.6
		hop = _hop_height(p)
		air = clampf((p - 0.36) / 0.40, 0.0, 1.0)
		air = sin(air * PI)
	var shake := sin((t - 10.3) * TAU * 2.6) * _in_out(t, 10.3, 11.5, 0.25)

	# Body: bobs, leans onto the planted hand while waving, tips a little when hopping.
	var hips := s.find_bone("Hips")
	s.set_bone_pose_position(hips, s.get_bone_rest(hips).origin + Vector3(0.05 * wave, hop, 0.0))
	lemur.turn("Hips", Vector3(-0.10 * air, 0.0, -0.10 * wave))
	lemur.turn("Chest", Vector3(0.0, 0.0, -0.05 * wave))

	# Head: looks left, then right, then tilts while waving.
	var look := 0.55 * _in_out(t, 0.4, 1.6) - 0.55 * _in_out(t, 1.5, 2.8)
	lemur.turn("Neck", Vector3(0.0, look * 0.35 + shake * 0.12, 0.06 * wave))
	lemur.turn("Head", Vector3(-hop * 0.35, look * 0.65 + shake * 0.34, 0.16 * wave))

	# Hands: planted on the ground unless he is waving or in the air.
	for side: String in ["Left", "Right"]:
		var out := 1.0 if side == "Left" else -1.0
		var hand := lemur.rest(side + "Hand")
		var lift := maxf(hop - 0.07, 0.0)
		hand.origin += Vector3(-out * 0.03 * air, lift + 0.05 * air, -0.03 * air)
		hand.basis = Basis(Vector3.RIGHT, 0.55 * air) * hand.basis
		if side == "Right" and wave > 0.0:
			var swing := sin((t - 3.2) * TAU * 1.7) * wave
			var up := Basis(Vector3.BACK, 0.32 * swing) * Basis(Vector3.RIGHT, -1.95) * lemur.rest("RightHand").basis
			var from := hand.basis.get_rotation_quaternion()
			hand.basis = Basis(from.slerp(up.get_rotation_quaternion(), wave))
			var spot := Vector3(-0.43 - 0.07 * swing, 0.93, 0.17)
			hand.origin = hand.origin.lerp(spot, wave) + Vector3(-0.10, 0.0, 0.10) * sin(wave * PI)
		lemur.reach(side, hand)
		var curl := 0.35 * air + (0.10 * sin(t * 9.0) * wave if side == "Right" else 0.0)
		for finger: String in ["Index", "Middle", "Thumb"]:
			lemur.turn(side + finger + "Proximal", Vector3(curl, 0.0, 0.0))
			lemur.turn(side + finger + "Distal", Vector3(curl, 0.0, 0.0))
