package main

import "core:fmt"
import "core:strings"
import "rico16:cart"
import "rico16:luabind"
import "rico16:editors"
import "rico16:rico"

HELP := [?]string {
	"new [lua|fennel]: start a new cart",
	"load <cart>: load a .r16, .r16.png, .lua or .fnl cart",
	"run: run the loaded cart",
	"resume: go back to the currently running cart",
	"save [name]: save the cart as .r16 or .r16.png with label",
	"export [name]: make the game for linux, windows, macos and web",
	"import <file> [slot]: put a .wav or .brr sample in sound ram",
	"download [cart]: get a cart out of the web version",
	"ls: list carts and folders",
	"cd [folder]: change folder",
	"cls: clear the shell/screen",
	"esc: shell, editors and tools",
}

run_command :: proc(con: ^Console, line: string) {
	args := strings.fields(line, context.temp_allocator)
	if len(args) == 0 {
		return
	}

	arg := args[1] if len(args) > 1 else ""
	rest := strings.trim_space(strings.trim_space(line)[len(args[0]):])
	sh := &con.shell

	switch args[0] {
	case "help":
		for h in HELP {
			shell_print(sh, h)
		}
	case "new":
		new_cart(con, arg)
	case "load":
		if arg == "" {
			shell_print(sh, "load what?", BAD)
		} else {
			load_rom(con, rest)
		}
	case "run":
		run_game(con)
	case "resume":
		if con.game.L == nil {
			shell_print(sh, "nothing to resume", BAD)
		} else {
			con.state = .Running
		}
	case "save":
		save_rom(con, rest)
	case "ls":
		list_dir(con)
	case "cd":
		change_dir(con, rest)
	case "cls":
		shell_clear(sh)
	case "export":
		export_game(con, arg)
	case "import":
		if arg == "" {
			shell_print(sh, "import what?", BAD)
		} else {
			import_sample(con, arg, args[2] if len(args) > 2 else "")
		}
	case "download":
		download_cart(con, arg)
	case:
		shell_print(sh, fmt.tprintf("unknown command: %s", args[0]), BAD)
	}
}

find_cart :: proc(name: string) -> string {
	if file_exists(name) {
		return name
	}

	for ext in ([]string{".r16", ".r16.png", ".lua", ".fnl"}) {
		p := strings.concatenate({name, ext}, context.temp_allocator)
		if file_exists(p) {
			return p
		}
	}

	return ""
}

load_rom :: proc(con: ^Console, name: string) -> bool {
	sh := &con.shell

	found := find_cart(name)
	if found == "" {
		shell_print(sh, fmt.tprintf("can't find %s", name), BAD)
		return false
	}

	path, ok := file_abs(found)
	if !ok {
		shell_print(sh, fmt.tprintf("can't open %s", found), BAD)
		return false
	}

	code: string

	switch {
	case strings.has_suffix(path, ".r16.png"):
		code, ok = load_png(con.rom, path)
	case strings.has_suffix(path, ".r16"):
		code, ok = load_r16(con.rom, path)
	case:
		code, ok = load_lua(con.rom, path)
	}

	if !ok {
		shell_print(sh, fmt.tprintf("can't load %s", found), BAD)
		delete(path)
		return false
	}

	delete(con.code)
	con.code = strings.clone(code)

	delete(con.path)
	con.path = path

	editors.set_code(&con.ed, con.code)
	con.ed.tokens = luabind.count_tokens(con.code, con.rom.lang)

	watch_stop(&con.watch)
	watch_start(&con.watch, con.path)

	_, file := path_split(path)
	shell_print(sh, fmt.tprintf("loaded %s (%d tokens)", file, luabind.count_tokens(code, con.rom.lang)), GOOD)
	return true
}

new_cart :: proc(con: ^Console, lang: string) {
	switch lang {
	case "", "lua":
		hello_cart(con, .Lua)
	case "fennel":
		hello_cart(con, .Fennel)
	case:
		shell_print(&con.shell, fmt.tprintf("unknown language: %s (lua or fennel)", lang), BAD)
		return
	}
	shell_print(&con.shell, "new cart, esc to edit it", GOOD)
}

sync_code :: proc(con: ^Console) {
	if !con.ed.code.changed {
		return
	}

	con.ed.code.changed = false
	delete(con.code)
	con.code = strings.clone(string(con.ed.code.text[:]))
	con.ed.tokens = luabind.count_tokens(con.code, con.rom.lang)
}

status_from_shell :: proc(con: ^Console) {
	if n := len(con.shell.lines); n > 0 {
		l := con.shell.lines[n - 1]
		editors.set_status(&con.ed, l.text, l.col)
	}
}

run_game :: proc(con: ^Console) -> bool {
	if con.path == "" && con.code == "" {
		shell_print(&con.shell, "nothing to run", BAD)
		return false
	}

	name := con.path if con.path != "" else "untitled"
	con.back = .Editor if con.state == .Editor else .Shell

	con.ram^ = con.rom^
	if con.path != "" {
		if data, ok := file_read(save_path(con.path)); ok {
			rico.load_save(con.ram, data)
		}
	}
	luabind.load(&con.game, con.ram, transmute([]byte)con.code, name, backend.escape_down)

	luabind.check_names(&con.game, con.code)
	show_warnings(con)

	con.state = .Running

	return true
}

show_warnings :: proc(con: ^Console) {
	rest := con.game.warning
	first := true

	for line in strings.split_lines_iterator(&rest) {
		shell_print(&con.shell, line, PROMPT)
		if first {
			editors.set_status(&con.ed, line, PROMPT)
		}
		first = false
	}
}

save_rom :: proc(con: ^Console, name: string) {
	sh := &con.shell

	target := name if name != "" else con.path
	if target == "" {
		shell_print(sh, "save as what? save <name>", BAD)
		return
	}

	switch {
	case strings.has_suffix(target, ".r16.png"):
	case strings.has_suffix(target, ".png"):
		target = strings.concatenate({strings.trim_suffix(target, ".png"), ".r16.png"}, context.temp_allocator)
	case strings.has_suffix(target, ".lua"):
		target = strings.concatenate({strings.trim_suffix(target, ".lua"), ".r16"}, context.temp_allocator)
	case strings.has_suffix(target, ".fnl"):
		target = strings.concatenate({strings.trim_suffix(target, ".fnl"), ".r16"}, context.temp_allocator)
	case !strings.has_suffix(target, ".r16"):
		target = strings.concatenate({target, ".r16"}, context.temp_allocator)
	}

	data: []byte
	size: string

	if strings.has_suffix(target, ".r16.png") {
		png, used, err := cart.write_png(con.rom, con.code, make_label(target), context.temp_allocator)
		if err != .None {
			shell_print(sh, fmt.tprintf("cart too big: %d / %d bytes", used, cart.CAPACITY), BAD)
			return
		}
		data = png
		size = fmt.tprintf("%d / %d bytes, sound %d / %d", used, cart.CAPACITY, rico.sound_used(con.rom), rico.SOUND_RAM)
	} else {
		data = transmute([]byte)cart.write(con.rom, con.code, context.temp_allocator)
		size = fmt.tprintf("%d bytes", len(data))
	}

	if !file_write(target, data) {
		shell_print(sh, fmt.tprintf("can't write %s", target), BAD)
		return
	}

	if path, ok := file_abs(target); ok {
		delete(con.path)
		con.path = path

		watch_stop(&con.watch)
		watch_start(&con.watch, con.path)
	}

	_, file := path_split(target)
	shell_print(sh, fmt.tprintf("saved %s (%s)", file, size), GOOD)
}

list_dir :: proc(con: ^Console) {
	infos, ok := dir_list(".")
	if !ok {
		shell_print(&con.shell, "can't list this folder", BAD)
		return
	}

	for fi in infos {
		if strings.has_prefix(fi.name, ".") {
			continue
		}

		if fi.is_dir {
			shell_print(&con.shell, strings.concatenate({fi.name, "/"}, context.temp_allocator), PROMPT)
		} else if strings.has_suffix(fi.name, ".r16") || strings.has_suffix(fi.name, ".r16.png") || strings.has_suffix(fi.name, ".lua") || strings.has_suffix(fi.name, ".fnl") {
			shell_print(&con.shell, fi.name, BRIGHT)
		}
	}
}

change_dir :: proc(con: ^Console, dir: string) {
	if dir != "" {
		if !dir_set(dir) {
			shell_print(&con.shell, fmt.tprintf("no folder %s", dir), BAD)
			return
		}
	}

	shell_print(&con.shell, dir_get())
}
