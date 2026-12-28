package main

import "core:image/png"
import "core:strings"
import "core:fmt"
import "rico16:cart"
import "rico16:rico"

LABEL_EXISTS :: "it has a label already, F7 again replaces it"

make_label :: proc(path: string) -> []u32 {
	label := make([]u32, cart.LABEL_W * cart.LABEL_H, context.temp_allocator)

	mem := new(rico.Memory)
	defer free(mem)
	rico.init(mem, .Hires)

	_, file := path_split(path)
	name := strings.trim_suffix(file, ".r16.png")

	rico.cls(mem, 1)
	rico.rect(mem, 8, 8, cart.LABEL_W - 9, cart.LABEL_H - 9, 3)
	rico.print(mem, "RICO-16", 16, 16, 4)
	rico.print(mem, name, cart.LABEL_W / 2 - rico.text_width(mem, name) / 2, cart.LABEL_H / 2 - 3, 5)

	w, h := rico.screen_size(mem)
	screen := make([]u32, w * h, context.temp_allocator)
	rico.to_rgb(mem, screen)

	for y in 0..<cart.LABEL_H {
		copy(label[y * cart.LABEL_W:][:cart.LABEL_W], screen[y * w:][:cart.LABEL_W])
	}

	art := strings.concatenate({strings.trim_suffix(path, ".r16.png"), ".label.png"}, context.temp_allocator)
	data, ok := file_read(art)
	if !ok {
		return label
	}
	
	img, perr := png.load_from_bytes(data, {.alpha_add_if_missing}, context.temp_allocator)
	if perr != nil || img.channels != 4 || img.depth != 8 {
		return label
	}

	px := img.pixels[:]
	for y in 0..<min(img.height, cart.LABEL_H) {
		for x in 0..<min(img.width, cart.LABEL_W) {
			i := (y * img.width + x) * 4
			label[y * cart.LABEL_W + x] = u32(px[i]) << 16 | u32(px[i + 1]) << 8 | u32(px[i + 2])
		}
	}

	return label
}

label_shot :: proc(con: ^Console, w, h: int) {
	if con.state != .Running || con.game.err != "" {
		note(con, "run the cart to take its label", BAD)
		return
	}
	if con.path == "" {
		note(con, "save the cart first", BAD)
		return
	}

	dir, _ := path_split(con.path)
	name := cat(cart_name(con.path), ".label.png")
	path := join(dir, name)

	asked := con.note.left > 0 && con.note.text == LABEL_EXISTS
	if file_exists(path) && !asked {
		note(con, LABEL_EXISTS, PROMPT)
		return
	}

	label := make([]u32, cart.LABEL_W * cart.LABEL_H, context.temp_allocator)
	shrink := 2 if h > cart.LABEL_H else 1
	left := (cart.LABEL_W - w / shrink) / 2
	top := (cart.LABEL_H - h / shrink) / 2

	for y in 0..<cart.LABEL_H {
		for x in 0..<cart.LABEL_W {
			sx, sy := (x - left) * shrink, (y - top) * shrink
			if sx >= 0 && sy >= 0 && sx < w && sy < h {
				label[y * cart.LABEL_W + x] = con.pixels[sy * w + sx]
			}
		}
	}

	png_data := cart.screenshot_png(label, cart.LABEL_W, cart.LABEL_H, 1, context.temp_allocator)
	if !file_write(path, png_data) {
		note(con, "can't save here", BAD)
		return
	}

	note(con, fmt.tprintf("saved %s", name))
	shell_print(&con.shell, fmt.tprintf("saved %s, save %s.png uses it", name, cart_name(con.path)), GOOD)
}