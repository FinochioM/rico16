#+build !js
package main

import "core:fmt"
import "core:os"
import "core:strings"
import "rico16:cart"
import "rico16:platform"
import "rico16:player"

Target :: struct {
	name: string,
	exe:  string,
	os:   string,
}

TARGETS := [?]Target{{"linux", "rico16", "linux"}, {"windows", "rico16.exe", "windows"}, {"macos", "rico16", "macos"}}
WEB_FILES := [?]string{"index.html", "rico16.js", "rico16.wasm", "icon.png"}


MAC_PLIST :: `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key>
	<string>%s</string>
	<key>CFBundleIdentifier</key>
	<string>com.rico16.%s</string>
	<key>CFBundleName</key>
	<string>%s</string>
	<key>CFBundleIconFile</key>
	<string>rico16</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>LSMinimumSystemVersion</key>
	<string>11.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
</dict>
</plist>
`

exported_cart :: proc() -> (png: []byte, ok: bool) {
	when ODIN_OS == .Darwin {
		return mac_cart()
	}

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

	dir, _ := path_split(exe)
	when ODIN_OS == .Darwin {
		dir = mac_folder(name)
		_ = os.make_directory_all(dir)
	}

	save := join(dir, cat(name, ".sav"))
	data, _ := file_read(save)

	p: player.Player
	if !player.start(&p, pf, png, name, data) {
		return
	}
	defer player.stop(&p)

	for player.step(&p) {
		write_save(p.mem, save)
	}
}

export_desktop :: proc(con: ^Console, out, base: string, target: Target, exe_path, lib_dir: string, png: []byte) -> bool {
	sh := &con.shell

	exe, rerr := os.read_entire_file(exe_path, context.temp_allocator)
	if rerr != nil {
		shell_print(sh, fmt.tprintf("can't read %s", exe_path), BAD)
		return false
	}

	dir := join(out, target.name)
	if merr := os.make_directory_all(dir); merr != nil && merr != .Exist {
		shell_print(sh, fmt.tprintf("can't make %s: %v", dir, merr), BAD)
		return false
	}

	ext := ".exe" if target.name == "windows" else ""
	game := cart.bundle(exe, png, context.temp_allocator)
	perm := os.Permissions_Read_All + os.Permissions_Execute_All + {.Write_User}
	if werr := os.write_entire_file(join(dir, cat(base, ext)), game, perm); werr != nil {
		shell_print(sh, fmt.tprintf("can't write the %s game: %v", target.name, werr), BAD)
		return false
	}

	if infos, derr := os.read_all_directory_by_path(lib_dir, context.temp_allocator); derr == nil {
		for fi in infos {
			if strings.has_suffix(fi.name, ".dll") || strings.contains(fi.name, ".so") {
				_ = os.copy_file(join(dir, fi.name), fi.fullpath)
			}
		}
	}

	return true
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
	players := join(exe_dir, "export")
	when ODIN_OS == .Darwin {
		players = join(exe_dir, "../Resources/export")
	}
	out := cat(base, "_export")

	made := make([dynamic]string, context.temp_allocator)
	missing := make([dynamic]string, context.temp_allocator)

	for t in TARGETS {
		player_exe := exe_path
		lib_dir := exe_dir
		if t.os != ODIN_OS_STRING {
			lib_dir = join(players, t.name)
			player_exe = join(lib_dir, t.exe)
			if !os.is_file(player_exe) {
				append(&missing, t.name)
				continue
			}
		}

		if t.name == "macos" {
			if export_mac(con, out, base, player_exe, lib_dir, players, png) {
				append(&made, t.name)
			}
		} else if export_desktop(con, out, base, t, player_exe, lib_dir, png) {
			append(&made, t.name)
		}
	}

	web_dir := join(players, "web")
	if !os.is_file(join(web_dir, "rico16.wasm")) {
		web_dir = join(exe_dir, "web")
	}

	if os.is_file(join(web_dir, "rico16.wasm")) {
		web := join(out, "web")
		_ = os.make_directory_all(web)

		for f in WEB_FILES {
			_ = os.copy_file(join(web, f), join(web_dir, f))
		}

		if werr := os.write_entire_file(join(web, "cart.r16.png"), png); werr != nil {
			shell_print(sh, fmt.tprintf("can't write the web cart: %v", werr), BAD)
		} else {
			append(&made, "web")
		}
	} else {
		append(&missing, "web")
	}

	if len(made) > 0 {
		shell_print(sh, fmt.tprintf("exported %s: %s", out, strings.join(made[:], " ", context.temp_allocator)), GOOD)
	}

	if len(missing) > 0 {
		shell_print(sh, fmt.tprintf("no player for %s", strings.join(missing[:], " ", context.temp_allocator)), BAD)
		shell_print(sh, "get the full zip from efematt.itch.io/rico16", TEXT)
	}
}

download_cart :: proc(con: ^Console, name: string) {
	shell_print(&con.shell, "download only available on web version, your cart is already a saved file", TEXT)
}

export_mac :: proc(con: ^Console, out, base, exe_path, lib_dir, players: string, png: []byte) -> bool {
	sh := &con.shell

	exe, rerr := os.read_entire_file(exe_path, context.temp_allocator)
	if rerr != nil {
		shell_print(sh, fmt.tprintf("can't read %s", exe_path), BAD)
		return false
	}

	contents := join(join(join(out, "macos"), cat(base, ".app")), "Contents")
	bin := join(contents, "MacOS")
	res := join(contents, "Resources")
	fw := join(contents, "Frameworks/SDL3.framework/Versions/A")

	for d in ([]string{bin, res, fw}) {
		if merr := os.make_directory_all(d); merr != nil && merr != .Exist {
			shell_print(sh, fmt.tprintf("can't make %s: %v", d, merr), BAD)
			return false
		}
	}

	perm := os.Permissions_Read_All + os.Permissions_Execute_All + {.Write_User}
	if werr := os.write_entire_file(join(bin, base), exe, perm); werr != nil {
		shell_print(sh, fmt.tprintf("can't write the macos game: %v", werr), BAD)
		return false
	}

	if cerr := os.copy_file(join(fw, "SDL3"), join(lib_dir, "SDL3")); cerr != nil {
		shell_print(sh, fmt.tprintf("can't copy SDL3: %v", cerr), BAD)
		return false
	}

	if werr := os.write_entire_file(join(res, "cart.r16.png"), png); werr != nil {
		shell_print(sh, fmt.tprintf("can't write the macos cart: %v", werr), BAD)
		return false
	}

	id := transmute([]u8)strings.clone(base, context.temp_allocator)
	for &ch in id {
		if !(ch >= 'a' && ch <= 'z' || ch >= 'A' && ch <= 'Z' || ch >= '0' && ch <= '9') {
			ch = '-'
		}
	}

	plist := fmt.tprintf(MAC_PLIST, base, string(id), base)
	if werr := os.write_entire_file(join(contents, "Info.plist"), transmute([]u8)plist); werr != nil {
		shell_print(sh, fmt.tprintf("can't write Info.plist: %v", werr), BAD)
		return false
	}

	_ = os.copy_file(join(res, "rico16.icns"), join(players, "macos/rico16.icns"))
	return true
}
