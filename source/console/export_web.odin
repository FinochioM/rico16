#+build js
package main

import "core:fmt"
import "core:strings"
import "rico16:cart"

foreign import env "env.o"

@(default_calling_convention = "c")
foreign env {
	emscripten_run_script :: proc(script: cstring) ---
}

EXPORT_DIR :: "/rico"
WEB_FILES := [?]string{"index.html", "rico16.js", "rico16.wasm", "icon.png"}
LINUX_LIBS := [?]string{"libSDL3.so.0"}
WINDOWS_LIBS := [?]string{"SDL3.dll", "lua54.dll"}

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

	dir, _ := path_split(con.path)
	label := make_label(join(dir, cat(base, ".r16.png")))

	png, used, err := cart.write_png(con.rom, con.code, label, context.temp_allocator)
	if err != .None {
		shell_print(sh, fmt.tprintf("cart too big: %d / %d bytes", used, cart.CAPACITY), BAD)
		return
	}

	z := Zip {
		data = make([dynamic]byte, context.temp_allocator),
		dir = make([dynamic]byte, context.temp_allocator),
	}
	made := make([dynamic]string, context.temp_allocator)

	if file_exists(join(EXPORT_DIR, "web/rico16.wasm")) {
		for f in WEB_FILES {
			if data, ok := file_read(join(EXPORT_DIR, cat("web/", f))); ok {
				zip_add(&z, fmt.tprintf("%s/web/%s", base, f), data, false)
			}
		}
		zip_add(&z, fmt.tprintf("%s/web/cart.r16.png", base), png, false)
		append(&made, "web")
	}

	if exe, ok := file_read(join(EXPORT_DIR, "linux/rico16")); ok {
		zip_add(&z, fmt.tprintf("%s/linux/%s", base, base), cart.bundle(exe, png, context.temp_allocator), true)
		for f in LINUX_LIBS {
			if data, lok := file_read(join(EXPORT_DIR, cat("linux/", f))); lok {
				zip_add(&z, fmt.tprintf("%s/linux/%s", base, f), data, false)
			}
		}
		append(&made, "linux")
	}

	if exe, ok := file_read(join(EXPORT_DIR, "windows/rico16.exe")); ok {
		zip_add(&z, fmt.tprintf("%s/windows/%s.exe", base, base), cart.bundle(exe, png, context.temp_allocator), false)
		for f in WINDOWS_LIBS {
			if data, wok := file_read(join(EXPORT_DIR, cat("windows/", f))); wok {
				zip_add(&z, fmt.tprintf("%s/windows/%s", base, f), data, false)
			}
		}
		append(&made, "windows")
	}

	if len(made) == 0 {
		shell_print(sh, "export files are still loading, try again in a moment", BAD)
		return
	}

	out := join("/tmp", cat(base, "_export.zip"))
	if !file_write(out, zip_bytes(&z)) {
		shell_print(sh, fmt.tprintf("can't write %s", out), BAD)
		return
	}

	download(out)
	shell_print(sh, fmt.tprintf("exported %s_export.zip (%s)", base, strings.join(made[:], " ", context.temp_allocator)), GOOD)
}

download_cart :: proc(con: ^Console, name: string) {
	sh := &con.shell

	target := name if name != "" else con.path
	if target == "" {
		shell_print(sh, "save the cart first: save <name>", BAD)
		return
	}

	found := find_cart(target)
	if found == "" {
		shell_print(sh, fmt.tprintf("can't find %s", target), BAD)
		return
	}

	download(found)

	_, file := path_split(found)
	shell_print(sh, fmt.tprintf("downloading %s", file), GOOD)
}

download :: proc(path: string) {
	script := fmt.tprintf("rico_download(%q)", path)
	emscripten_run_script(strings.clone_to_cstring(script, context.temp_allocator))
}