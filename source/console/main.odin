package main

import "core:log"
import "core:os"
import "core:slice"
import "core:strings"
import "core:fmt"
import "rico16:luabind"
import "rico16:platform"
import "rico16:rico"
import "rico16:backend_sdl3"
import "rico16:editors"
import "rico16:player"

#assert(len(platform.Pad_Button) == len(rico.Button))
#assert(size_of(platform.Pad_State) == size_of(rico.Buttons))
#assert(platform.MAX_PADS == rico.MAX_PLAYERS)

VERSION :: "0.2.0"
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
}

console_init :: proc(con: ^Console) {
	shell_init(&con.shell)

	con.rom = new(rico.Memory)
	con.ram = new(rico.Memory)
	rico.init(con.rom, .Standard)
	rico.init(con.ram, .Standard)
	editors.init(&con.ed, con.rom)
	boot_init(&con.boot, con.shell.mem)
}

console_destroy :: proc(con: ^Console) {
	luabind.unload(&con.game)
	watch_stop(&con.watch)
	shell_destroy(&con.shell)
	editors.destroy(&con.ed)
	boot_destroy(&con.boot)

	delete(con.code)
	delete(con.path)
	free(con.rom)
	free(con.ram)
}

main :: proc() {
	context.logger = log.create_console_logger()

	if len(os.args) > 1 && os.args[1] == "--version" {
		fmt.println("rico16", VERSION)
		return
	}

	pf: platform.Interface = backend

	if png, ok := exported_cart(); ok {
		play_exported(pf, png)
		return
	}

	if !pf.init(TITLE, 1024, 896) {
		return
	}
	defer pf.shutdown()

	set_icon(pf)

	con := new(Console)
	defer free(con)

	console_init(con)
	defer console_destroy(con)

	has_audio := pf.audio_open(rico.SAMPLE_RATE)
	audio := make([]f32, AUDIO_AHEAD * 2)
	defer delete(audio)

	if len(os.args) > 1 && load_rom(con, os.args[1]) {
		run_game(con)
	} else {
		hello_cart(con)
	}

	pixels := make([]u32, rico.SCREEN_MAX_W * rico.SCREEN_MAX_H)
	defer delete(pixels)

	FRAME :: 1.0 / 60.0
	acc := 0.0
	last := pf.time()
	last_check := last

	for pf.process_events() {
		now := pf.time()
		acc += min(now - last, 0.25)
		last = now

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
			if .Escape in keys {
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

		if con.path != "" && now - last_check > 0.5 {
			last_check = now
			if watch_changed(&con.watch) {
				reload(con)
			}
		}

		ticked := false

		for acc >= FRAME {
			if con.state == .Running {
				for p in 0..<rico.MAX_PLAYERS {
					rico.update_pad(con.ram, p, transmute(rico.Buttons)pf.pad(p))
				}
				luabind.update(&con.game)
			}

			loaded := editors.skin_step(&con.ed)
			if con.state == .Boot && boot_tick(&con.boot, loaded, con.shell.logo) {
				con.state = .Shell
			}

			con.shell.blink += 1
			con.ed.blink += 1
			ticked = true
			acc -= FRAME
		}

		if has_audio {
			if need := AUDIO_AHEAD - pf.audio_queued(); need > 0 {
				if con.state == .Running {
					rico.mix(con.ram, audio[:need * 2])
				} else if con.state == .Editor {
					rico.mix(con.ed.mem, audio[:need * 2])
				} else {
					slice.zero(audio[:need * 2])
				}
				pf.audio_push(audio[:need * 2])
			}
		}

		screen := con.shell.mem

		switch con.state {
		case .Boot:
			boot_draw(&con.boot, screen, con.shell.logo)
		case .Shell:
			shell_draw(&con.shell, &con.ed)
		case .Editor:
			screen = con.ed.mem
			editors.draw(&con.ed)
		case .Running:
			screen = con.ram
			if ticked {
				luabind.draw(&con.game)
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
		rico.to_rgb(screen, pixels)
		pf.present(pixels, w, h)

		free_all(context.temp_allocator)
	}
}

reload :: proc(con: ^Console) {
	running := con.state == .Running
	log.infof("reloading %s", con.path)

	path := strings.clone(con.path, context.temp_allocator)
	if load_rom(con, path) && running {
		run_game(con)
	}
}
