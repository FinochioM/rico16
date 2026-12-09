package main

import "core:image/png"
import "core:os"
import "core:strings"
import "rico16:cart"
import "rico16:rico"

make_label :: proc(path: string) -> []u32 {
	label := make([]u32, cart.LABEL_W * cart.LABEL_H, context.temp_allocator)

	mem := new(rico.Memory)
	defer free(mem)
	rico.init(mem, .Hires)

	_, file := os.split_path(path)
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
	data, err := os.read_entire_file(art, context.temp_allocator)
	if err != nil {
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