package player

import "core:log"
import "rico16:cart"
import "rico16:luabind"
import "rico16:platform"
import "rico16:rico"

FRAME :: 1.0 / 60.0
AUDIO_AHEAD :: rico.SAMPLE_RATE * 4 / 60

Player :: struct {
	pf: platform.Interface,
	mem: ^rico.Memory,
	game: luabind.Cart,
	code: string,
	pixels: []u32,
	audio: []f32,
	has_audio: bool,
	acc: f64,
	last: f64,
}

start :: proc(p: ^Player, pf: platform.Interface, png: []byte, name: string, save: []byte = nil) -> bool {
	p.pf = pf
	p.mem = new(rico.Memory)
	rico.init(p.mem, .Standard)

	code, err := cart.read_png(p.mem, png)
	if err != .None {
		log.errorf("%s: %v", name, err)
		return false
	}

	p.code = code
	rico.load_save(p.mem, save)
	p.pixels = make([]u32, rico.SCREEN_MAX_W * rico.SCREEN_MAX_H)
	p.audio = make([]f32, AUDIO_AHEAD * 2)
	p.has_audio = pf.audio_open(rico.SAMPLE_RATE)
	p.last = pf.time()

	luabind.load(&p.game, p.mem, transmute([]byte)p.code, name, pf.escape_down)
	return true
}

step :: proc(p: ^Player) -> bool {
	pf := p.pf

	if !pf.process_events() {
		return false
	}

	now := pf.time()
	p.acc += min(now - p.last, 0.25)
	p.last = now

	ticked := false
	used := 0.0

	for p.acc >= FRAME {
		start := pf.time()
		for i in 0..<rico.MAX_PLAYERS {
			rico.update_pad(p.mem, i, transmute(rico.Buttons)pf.pad(i))
		}

		luabind.update(&p.game)
		used += pf.time() - start
		ticked = true
		p.acc -= FRAME
	}

	if p.has_audio {
		if need := AUDIO_AHEAD - pf.audio_queued(); need > 0 {
			rico.mix(p.mem, p.audio[:need * 2])
			pf.audio_push(p.audio[:need * 2])
		}
	}

	if ticked {
		start := pf.time()
		luabind.draw(&p.game)
		rico.count_frame(p.mem, used + pf.time() - start, now)

		if p.game.err != "" {
			draw_error(p.mem, p.game.err, "sorry, this cart crashed")
		}
	}

	w, h := rico.screen_size(p.mem)
	rico.to_rgb(p.mem, p.pixels)
	pf.present(p.pixels, w, h)

	free_all(context.temp_allocator)
	return true
}

stop :: proc(p: ^Player) {
	luabind.unload(&p.game)

	delete(p.code)
	delete(p.pixels)
	delete(p.audio)
	free(p.mem)
}