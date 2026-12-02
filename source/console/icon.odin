package main

import "core:image/png"
import "rico16:platform"

icon_file :: proc() -> []u8 {
	when #exists("../../assets/icon/icon.png") {
		return #load("../../assets/icon/icon.png")
	} else {
		return nil
	}
}

set_icon :: proc(pf: platform.Interface) {
	data := icon_file()
	if len(data) == 0 {
		return
	}

	img, err := png.load_from_bytes(data, {.alpha_add_if_missing})
	if err != nil {
		return
	}
	defer png.destroy(img)

	if img.channels != 4 || img.depth != 8 {
		return
	}

	p := img.pixels[:]
	px := make([]u32, img.width * img.height, context.temp_allocator)

	for &c, i in px {
		c = u32(p[i * 4 + 3]) << 24 | u32(p[i * 4]) << 16 | u32(p[i * 4 + 1]) << 8 | u32(p[i * 4 + 2])
	}

	pf.set_icon(px, img.width, img.height)
}