package rico

import "core:image/png"

NO_COLOR :: 0xff

Image :: struct {
	w, h: int,
	px: []u8,
}

load_image :: proc(mem: ^Memory, data: []byte, allocator := context.allocator) -> (img: Image, ok: bool) {
	if len(data) == 0 {
		return
	}

	src, err := png.load_from_bytes(data, {.alpha_add_if_missing})
	if err != nil {
		return
	}
	defer png.destroy(src)

	if src.channels != 4 || src.depth != 8 {
		return
	}

	p := src.pixels[:]
	img.w, img.h = src.width, src.height
	img.px = make([]u8, img.w * img.h, allocator)

	for &c, i in img.px {
		if p[i * 4 + 3] < 128 {
			c = NO_COLOR
			continue
		}

		rgb := u32(p[i * 4]) << 16 | u32(p[i * 4 + 1]) << 8 | u32(p[i * 4 + 2])
		c = nearest_color(mem, rgb)
	}

	return img, true
}

image_delete :: proc(img: Image, allocator := context.allocator) {
	delete(img.px, allocator)
}

blit :: proc(mem: ^Memory, img: Image, x, y, sx, sy, sw, sh: int) {
	for j in 0..<sh {
		for i in 0..<sw {
			u, v := sx + i, sy + j
			if u < 0 || v < 0 || u >= img.w || v >= img.h {
				continue
			}

			c := img.px[v * img.w + u]
			if c != NO_COLOR {
				pset(mem, x + i, y + j, c)
			}
		}
	}
}

draw_image :: proc(mem: ^Memory, img: Image, x, y: int) {
	blit(mem, img, x, y, 0, 0, img.w, img.h)
}

draw_image_scaled :: proc(mem: ^Memory, img: Image, x, y, scale: int) {
	for j in 0..< img.h {
		for i in 0..< img.w {
			c := img.px[j * img.w + i]
			if c == NO_COLOR {
				continue
			}

			px, py := x + i * scale, y + j * scale
			rectfill(mem, px, py, px + scale - 1, py + scale - 1, c)
		}
	}
}