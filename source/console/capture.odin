package main

import "core:fmt"
import "core:log"
import "rico16:cart"

CAPTURE_SCALE :: 2
GIF_FRAMES :: 300

capture_path :: proc(con: ^Console, ext: string) -> string {
	base := cart_name(con.path) if con.path != "" else "rico16"

	for n in 1..<1000 {
		path := join(capture_dir(), fmt.tprintf("%s_%d%s", base, n, ext))
		if !file_exists(path) {
			return path
		}
	}

	return join(capture_dir(), cat(base, ext))
}

save_capture :: proc(con: ^Console, path: string, data: []byte) {
	if !file_write(path, data) {
		shell_print(&con.shell, fmt.tprintf("can't write %s", path), BAD)
		note(con, "can't save here", BAD)
		return
	}

	deliver(path)
	shell_print(&con.shell, fmt.tprintf("saved %s", path), GOOD)
	log.infof("saved %s", path)

	_, file := path_split(path)
	note(con, fmt.tprintf("saved %s", file))
}

screenshot :: proc(con: ^Console, w, h: int) {
	png := cart.screenshot_png(con.pixels[:w * h], w, h, CAPTURE_SCALE, context.temp_allocator)
	save_capture(con, capture_path(con, ".png"), png)
}

gif_toggle :: proc(con: ^Console, w, h: int) {
	if con.recording {
		gif_save(con)
		return
	}

	cart.gif_start(&con.gif, w, h, CAPTURE_SCALE)
	con.recording = true
	con.note.left = 0
	shell_print(&con.shell, "recording gif", GOOD)
}

gif_step :: proc(con: ^Console, w, h: int) {
	if !con.recording {
		return
	}

	if w != con.gif.w || h != con.gif.h || con.gif.frames >= GIF_FRAMES {
		gif_save(con)
		return
	}

	con.gif.ticks += 1
	if con.gif.ticks % 2 == 1 {
		cart.gif_frame(&con.gif, con.pixels[:w * h])
	}
}

gif_save :: proc(con: ^Console) {
	con.recording = false
	if con.gif.frames == 0 {
		cart.gif_destroy(&con.gif)
		return
	}

	data := cart.gif_finish(&con.gif, context.temp_allocator)
	cart.gif_destroy(&con.gif)
	save_capture(con, capture_path(con, ".gif"), data)
}