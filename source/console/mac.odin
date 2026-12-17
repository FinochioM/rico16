#+build darwin
package main

import "core:os"

mac_folder :: proc(name: string) -> string {
	home := os.get_env("HOME", context.temp_allocator)
	return join(home, cat("Library/Application Support/", name))
}

mac_home :: proc() {
	if dir_get() != "/" {
		return
	}

	dir := mac_folder("RICO-16")
	carts := join(dir, "carts")

	if !os.exists(carts) {
		_ = os.make_directory_all(carts)
		exe_dir, _ := os.get_executable_directory(context.temp_allocator)
		if infos, err := os.read_all_directory_by_path(join(exe_dir, "../Resources/carts"), context.temp_allocator); err == nil {
			for fi in infos {
				_ = os.copy_file(join(carts, fi.name), fi.fullpath)
			}
		}
	}

	_ = os.set_working_directory(dir)
}

mac_cart :: proc() -> (png: []byte, ok: bool) {
	exe_dir, err := os.get_executable_directory(context.temp_allocator)
	if err != nil {
		return
	}

	data, rerr := os.read_entire_file(join(exe_dir, "../Resources/cart.r16.png"), context.allocator)
	return data, rerr == nil
}