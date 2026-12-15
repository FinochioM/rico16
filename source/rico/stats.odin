package rico

Stats :: struct {
	cpu: int,
	fps: int,
	drawn: int,
	since: f64,
}

count_frame :: proc(mem: ^Memory, used, now: f64) {
	s := &mem.stats
	s.cpu = int(used * 60 * 100)

	if s.since == 0 {
		s.since = now
		s.fps = 60
		return
	}

	s.drawn += 1
	if now - s.since >= 1 {
		s.fps = s.drawn
		s.drawn = 0
		s.since = now
	}
}