extends SceneTree
## The swing on its own, in numbers: catches, pumping, how hard it pulls, and how far a launch carries.
const TICK := 1.0 / 60.0

func _initialize() -> void:
	print("--- catches: [where he is from the bar, speed] -> hardest push felt, furthest out, highest swing")
	for c: Array in [
		[Vector3(0, -1.1, 0), Vector3.ZERO, "standing under it"],
		[Vector3(0, -0.75, -0.75), Vector3(0, 0, 3.0), "running jump, 3 m/s"],
		[Vector3(0, -0.6, -1.0), Vector3(0, 1.0, 5.0), "fast jump, 5 m/s"],
		[Vector3(0, -0.6, -1.0), Vector3(0, -1.0, 8.0), "very fast, 8 m/s"],
		[Vector3(0, -0.3, -0.9), Vector3(0, -5.0, 0.5), "falling past it, 5 m/s"],
		[Vector3(0, 0.5, -0.5), Vector3(0, -1.0, 1.0), "from above"],
		[Vector3(0, -1.0, 0.3), Vector3(0, -4.0, 4.0), "flying away from it"],
		[Vector3(0.8, -0.7, 0), Vector3(-4.0, 0, 0.0), "along the bar, 4 m/s"],
	]:
		var s := TailSwing.new()
		var p: Vector3 = c[0]
		s.catch_at(p, c[1])
		var hardest := 0.0
		var far := 0.0
		var high := 0.0
		var before: Vector3 = c[1]
		var peaks := []
		var last_side := 0.0
		var best := 0.0
		for i in 60 * 14:
			var q := s.step(p, Vector3.ZERO, TICK)
			hardest = maxf(hardest, (s.speed - before).length() / TICK)
			before = s.speed
			p = q
			far = maxf(far, p.length())
			if i > 20: high = maxf(high, TailSwing.height_of(p))
			var side := signf(p.z)
			if side != last_side and last_side != 0.0:
				peaks.append(snappedf(best, 0.1))
				best = 0.0
			last_side = side
			best = maxf(best, TailSwing.height_of(p))
		print("%-26s felt %5.1f m/s2  out %.2f m  high %.0f deg  settles at %.3f  each swing %s" % [c[2], hardest, far, high, p.length(), peaks.slice(0, 9)])

	print("--- pumping: holding forward the whole time")
	for strength: float in [2.0, 3.0, 4.0]:
		var s := TailSwing.new()
		var p := Vector3(0, -0.9, 0)
		s.catch_at(p, Vector3.ZERO)
		var tops := []
		var best := 0.0
		var last := 0.0
		var crossed := 0.0
		var times := []
		for i in 60 * 20:
			p = s.step(p, TailGrab.shape_push(Vector3(0, 0, 1) * strength, p, s.speed), TICK)
			if signf(p.z) != last and last != 0.0:
				tops.append(snappedf(best, 1.0))
				if last < 0.0:
					times.append(snappedf(i * TICK - crossed, 0.01))
					crossed = i * TICK
				best = 0.0
			last = signf(p.z)
			best = maxf(best, TailSwing.height_of(p))
		print("push %.0f: each swing up to %s degrees, one full swing takes %s s" % [strength, tops.slice(0, 16), times.slice(1, 5)])

	print("--- launches: let go at an angle after a full swing, where is he when he is reachable again")
	for boost: float in [1.0, 1.4, 1.6, 1.8]:
		for top: float in [50.0, 60.0, 72.0]:
			var row := []
			for gap: float in [2.2, 2.6, 3.0, 3.5, 4.0]:
				var ok := []
				for let_go: float in [10.0, 20.0, 30.0, 40.0, 50.0, 60.0]:
					if let_go < top and _reaches(top, let_go, boost, gap): ok.append(int(let_go))
				row.append("%.1f m: %s" % [gap, ok])
			print("boost %.1f from %.0f deg  %s" % [boost, top, row])
	quit()

func _reaches(top: float, let_go: float, boost: float, gap: float) -> bool:
	var s := TailSwing.new()
	var a := deg_to_rad(top)
	var p := Vector3(0, -cos(a), -sin(a)) * 0.9
	s.catch_at(p, Vector3.ZERO)
	for i in 600:
		p = s.step(p, Vector3.ZERO, TICK)
		if p.z > 0.0 and TailSwing.height_of(p) >= let_go:
			break
	if TailSwing.height_of(p) < let_go - 2.0 or p.z < 0.0: return false
	var v := TailGrab.launch(s.speed, boost)
	for i in 180:
		v.y -= 9.8 * TICK
		p += v * TICK
		if p.distance_to(Vector3(0, 0, gap)) < 1.15: return true
	return false
