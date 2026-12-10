package editors

import "rico16:rico"

Transform :: enum u8 {
	Flip_H, Flip_V, Rotate, Wrap,
}

@(private)
transform_pixels :: proc(src, dst: []u8, w, h: int, op: Transform, dx, dy: int) -> (nw, nh: int) {
	nw, nh = w, h
	if op == .Rotate {
		nw, nh = h, w
	}

	for y in 0..<h {
		for x in 0..<w {
			c := src[y * w + x]
			switch op {
			case .Flip_H:
				dst[y * w + w - 1 - x] = c
			case .Flip_V:
				dst[(h - 1 - y) * w + x] = c
			case .Rotate:
				dst[x * nw + h - 1 - y] = c
			case .Wrap:
				dst[(y + dy + h) % h * w + (x + dx + w) % w] = c
			}
		}
	}

	return
}

@(private)
transform :: proc(ed: ^Editors, u: ^Art_Undo, op: Transform, dx := 0, dy := 0) {
	side := rico.SPRITE_SIZE * ed.size
	out: [BLOCK_PIXELS * BLOCK_PIXELS]u8

	if !ed.sel_on {
		src: [BLOCK_PIXELS * BLOCK_PIXELS]u8
		for y in 0..<side {
			for x in 0..<side {
				src[y * side + x] = canvas_get(ed, x, y)
			}
		}

		transform_pixels(src[:], out[:], side, side, op, dx, dy)

		for y in 0..<side {
			for x in 0..<side {
				canvas_put(ed, u, x, y, out[y * side + x])
			}
		}
		return
	}

	if !ed.lifted {
		sel_lift(ed)
	}

	s := ed.sel
	for j in 0..<s.h {
		for i in 0..<s.w {
			canvas_put(ed, u, s.x + i, s.y + j, ed.under[j * s.w + i])
		}
	}

	w, h := transform_pixels(ed.lift[:], out[:], s.w, s.h, op, dx, dy)
	ed.lift = out
	ed.sel = {clamp(s.x, 0, side - w), clamp(s.y, 0, side - h), w, h}
	sel_place(ed, u)
}