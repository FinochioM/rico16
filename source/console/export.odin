package main

import "core:fmt"
import "core:os"
import "core:strings"
import "rico16:cart"
import "rico16:platform"
import "rico16:player"

EXE_EXT :: ".exe" when ODIN_OS == .Windows else ""
WEB_FILES := [?]string{"index.html", "rico16.js", "rico16.wasm", "icon.png"}

exported_cart :: proc() -> (png: []byte, ok: bool) {
	exe, err := os.get_executable_path(context.temp_allocator)
	if err != nil {
		return
	}

	data, rerr := os.read_entire_file(exe, context.allocator)
	if rerr != nil {
		return
	}

	png, ok = cart.unbundle(data)
	if !ok {
		delete(data)
	}

	return
}

play_exported :: proc(pf: platform.Interface, png: []byte) {
	exe, _ := os.get_executable_path(context.temp_allocator)
	name := os.stem(exe)

	if !pf.init(name, 1024, 896) {
		return
	}
	defer pf.shutdown()

	set_icon(pf)

    p: player.Player
	if !player.start(&p, pf, png, name) {
		return
	}
	defer player.stop(&p)

	for player.step(&p) {}
}

export_game :: proc(con: ^Console, name: string) {
	sh := &con.shell

	if con.path == "" && con.code == "" {
		shell_print(sh, "nothing to export", BAD)
		return
	}

	base := name
	if base == "" {
		base = cart_name(con.path) if con.path != "" else "untitled"
	}

	dir, _ := os.split_path(con.path)
	label := make_label(join(dir, cat(base, ".r16.png")))

	png, used, err := cart.write_png(con.rom, con.code, label, context.temp_allocator)
	if err != .None {
		shell_print(sh, fmt.tprintf("cart too big: %d / %d bytes", used, cart.CAPACITY), BAD)
		return
	}

	exe_path, _ := os.get_executable_path(context.temp_allocator)
	exe_dir, _ := os.get_executable_directory(context.temp_allocator)

	exe, rerr := os.read_entire_file(exe_path, context.temp_allocator)
	if rerr != nil {
		shell_print(sh, fmt.tprintf("can't read %s", exe_path), BAD)
		return
	}

	out := cat(base, "_export")
	desk := join(out, ODIN_OS_STRING)

	if merr := os.make_directory_all(desk); merr != nil {
		shell_print(sh, fmt.tprintf("can't make %s: %v", desk, merr), BAD)
		return
	}

	game := cart.bundle(exe, png, context.temp_allocator)
	perm := os.Permissions_Read_All + os.Permissions_Execute_All + {.Write_User}
	if werr := os.write_entire_file(join(desk, cat(base, EXE_EXT)), game, perm); werr != nil {
		shell_print(sh, fmt.tprintf("can't write the game: %v", werr), BAD)
		return
	}

	if infos, derr := os.read_all_directory_by_path(exe_dir, context.temp_allocator); derr == nil {
		for fi in infos {
			if strings.has_suffix(fi.name, ".dll") || strings.contains(fi.name, ".so") {
				_ = os.copy_file(join(desk, fi.name), fi.fullpath)
			}
		}
	}

	shell_print(sh, fmt.tprintf("exported %s/%s", out, ODIN_OS_STRING), GOOD)

	web_dir := join(exe_dir, "web")
	if !os.is_file(join(web_dir, "rico16.wasm")) {
		shell_print(sh, "no web player next to rico16, build it with scripts/build_web.sh", TEXT)
		return
	}

	web := join(out, "web")
	_ = os.make_directory_all(web)

	for f in WEB_FILES {
		_ = os.copy_file(join(web, f), join(web_dir, f))
	}

	if werr := os.write_entire_file(join(web, "cart.r16.png"), png); werr != nil {
		shell_print(sh, fmt.tprintf("can't write the web cart: %v", werr), BAD)
		return
	}

	shell_print(sh, fmt.tprintf("exported %s/web", out), GOOD)
}

cart_name :: proc(path: string) -> string {
	_, file := os.split_path(path)

	for ext in ([]string{".r16.png", ".r16", ".lua"}) {
		if strings.has_suffix(file, ext) {
			return strings.trim_suffix(file, ext)
		}
	}

	return file
}

cat :: proc(a, b: string) -> string {
	return strings.concatenate({a, b}, context.temp_allocator)
}

join :: proc(a, b: string) -> string {
	p, _ := os.join_path({a, b}, context.temp_allocator)
	return p
}