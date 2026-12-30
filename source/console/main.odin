package main

import "core:log"
import "core:slice"
import "core:strings"
import "rico16:luabind"
import "rico16:platform"
import "rico16:rico"
import "rico16:backend_sdl3"
import "rico16:editors"
import "rico16:player"
import "rico16:cart"

#assert(len(platform.Pad_Button) == len(rico.Button))
#assert(size_of(platform.Pad_State) == size_of(rico.Buttons))
#assert(platform.MAX_PADS == rico.MAX_PLAYERS)

VERSION :: "0.8.0"
TITLE :: "RICO-16 v" + VERSION

RICO_BACKEND :: #config(RICO_BACKEND, "sdl3")
AUDIO_AHEAD :: rico.SAMPLE_RATE * 4 / 60

when RICO_BACKEND == "sdl3" {
	backend :: backend_sdl3.INTERFACE
}

State :: enum {
	Boot, Shell, Running, Editor,
}

Console :: struct {
	state: State,
	shell: Shell,
	rom: ^rico.Memory, 
	ram: ^rico.Memory,
	code: string,
	path: string,
	game: luabind.Cart,
	watch: Watch,
	boot: Boot,
	ed: editors.Editors,
	back: State,

	pf: platform.Interface,
	has_audio: bool,
	audio: []f32,
	pixels: []u32,
	acc: f64,
	last: f64,
	last_check: f64,
	gif: cart.Gif,
	recording: bool,
	note: Note,
}

console_init :: proc(con: ^Console) {
	shell_init(&con.shell)

	con.rom = new(rico.Memory)
	con.ram = new(rico.Memory)
	rico.init(con.rom, .Standard)
	rico.init(con.ram, .Standard)
	editors.init(&con.ed, con.rom)
}

console_destroy :: proc(con: ^Console) {
	luabind.unload(&con.game)
	watch_stop(&con.watch)
	shell_destroy(&con.shell)
	editors.destroy(&con.ed)

	delete(con.code)
	delete(con.path)
	delete(con.note.text)
	free(con.rom)
	free(con.ram)
}

console_start :: proc(con: ^Console, pf: platform.Interface, first: string) -> bool {
	if !pf.init(TITLE, 1024, 896) {
		return false
	}

	con.pf = pf
	set_icon(pf)
	console_init(con)

	con.has_audio = pf.audio_open(rico.SAMPLE_RATE)
	con.audio = make([]f32, AUDIO_AHEAD * 2)
	con.pixels = make([]u32, rico.SCREEN_MAX_W * rico.SCREEN_MAX_H)

	if first != "" && load_rom(con, first) {
		run_game(con)
	} else {
		hello_cart(con)
	}

	con.last = pf.time()
	con.last_check = con.last

	return true
}

console_stop :: proc(con: ^Console) {
	if con.recording {
		gif_save(con)
	}

	console_destroy(con)
	delete(con.audio)
	delete(con.pixels)
	con.pf.shutdown()
}

console_step :: proc(con: ^Console) -> bool {
	FRAME :: 1.0 / 60.0

	pf := con.pf

	if !pf.process_events() {
		return false
	}

	now := pf.time()
	con.acc += min(now - con.last, 0.25)
	con.last = now

	keys: platform.Keys
	for k in platform.Key {
		if pf.key_pressed(k) {
			keys += {k}
		}
	}
	typed := pf.text_input()

	if path := pf.dropped(); path != "" {
		drop_file(con, path)
	}

	switch con.state {
	case .Boot:
	case .Shell:
		if .Escape in keys {
			con.state = .Editor
		} else if editors.tab_key(&con.ed, keys) {
			con.state = .Editor
		} else if .Tab in keys {
			complete(con)
		} else if line, ok := shell_input(&con.shell, typed, keys); ok {
			run_command(con, line)
		} 
	case .Running:
		if .Escape in keys {
			con.state = con.back
		} else if editors.tab_key(&con.ed, keys) {
			con.state = .Editor
		} else if .Tab in keys {
			next := rico.Mode((int(con.ram.mode) + 1) % len(rico.Mode))
			rico.set_mode(con.ram, next)
		}
	case .Editor:
		if .Escape in keys && !editors.wants_escape(&con.ed) {
			editors.stop_sound(&con.ed)
			con.state = .Shell
		} else {
			input := editors.Input {
				keys = keys,
				typed = typed,
				mods = pf.mods(),
				shortcut = pf.shortcut(),
				mouse = pf.mouse(),
			}

			if input.shortcut == 'v' {
				input.clipboard = pf.get_clipboard()
			}

			action := editors.update(&con.ed, input)
			sync_code(con)

			switch action {
			case .None:
			case .Save:
				save_rom(con, "")
				status_from_shell(con)
			case .Run:
				editors.stop_sound(&con.ed)
				run_game(con)
			case .Copy:
				pf.set_clipboard(string(con.ed.code.copied[:]))
			}
		}
	}

	if con.path != "" && now - con.last_check > 0.5 {
		con.last_check = now
		if watch_changed(&con.watch) {
			reload(con)
		}
	}

	ticked := false
	used := 0.0

	for con.acc >= FRAME {
		if con.state == .Running {
			start := pf.time()
			for p in 0..<rico.MAX_PLAYERS {
				rico.update_pad(con.ram, p, transmute(rico.Buttons)pf.pad(p))
			}
			luabind.update(&con.game)
			used += pf.time() - start
		}

		loaded := editors.skin_step(&con.ed)
		if con.state == .Boot && boot_tick(&con.boot, loaded) {
			con.state = .Shell
		}

		con.shell.blink += 1
		con.ed.blink += 1
		ticked = true
		con.acc -= FRAME
	}

	if con.state == .Running && con.path != "" {
		write_save(con.ram, save_path(con.path))
	}

	if con.has_audio {
		if need := AUDIO_AHEAD - pf.audio_queued(); need > 0 {
			if con.state == .Running {
				rico.mix(con.ram, con.audio[:need * 2])
			} else if con.state == .Editor {
				rico.mix(con.ed.mem, con.audio[:need * 2])
			} else {
				slice.zero(con.audio[:need * 2])
			}
			pf.audio_push(con.audio[:need * 2])
		}
	}

	screen := con.shell.mem

	switch con.state {
	case .Boot:
		boot_draw(&con.boot, screen)
	case .Shell:
		shell_draw(&con.shell, &con.ed)
	case .Editor:
		screen = con.ed.mem
		editors.draw(&con.ed)
	case .Running:
		screen = con.ram
		if ticked {
			start := pf.time()
			luabind.draw(&con.game)
			rico.count_frame(con.ram, used + pf.time() - start, now)
			if con.game.err != "" {
				player.draw_error(con.ram, con.game.err, "fix the cart and save, it reloads by itself")
			}
		}
	}

	own_mouse := false
	#partial switch con.state {
	case .Shell:
		own_mouse = editors.draw_mouse(&con.ed, screen, pf.mouse(), .Arrow)
	case .Editor:
		own_mouse = editors.draw_mouse(&con.ed, screen, pf.mouse(), con.ed.pointer)
	}
	pf.show_cursor(!own_mouse)

	w, h := rico.screen_size(screen)
	if con.state == .Editor {
		editors.to_rgb(&con.ed, con.pixels)
	} else {
		rico.to_rgb(screen, con.pixels)
	}
	if .F6 in keys {
		screenshot(con, w, h)
	}

	if .F7 in keys {
		label_shot(con, w, h)
	}

	if .F8 in keys {
		gif_toggle(con, w, h)
	} else if ticked {
		gif_step(con, w, h)
	}

	note_draw(con, w, h)
	pf.present(con.pixels, w, h)

	if ticked && con.note.left > 0 {
		con.note.left -= 1
	}

	free_all(context.temp_allocator)

	return true
}

reload :: proc(con: ^Console) {
	running := con.state == .Running
	log.infof("reloading %s", con.path)

	path := strings.clone(con.path, context.temp_allocator)
	if load_rom(con, path) && running {
		run_game(con)
	}
}
