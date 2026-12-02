package editors

import "rico16:platform"
import "rico16:rico"

Part :: enum u8 {
	Cursor, Topbar, Statusbar, Tabs, Button, Icons,
	Waves, Fx, Panel, Select, Pixel, Swatch, Mouse,
}

CELL := [Part][2]int {
	.Cursor = {0, 0},
	.Topbar = {0, 0},
	.Statusbar = {0, 0},
	.Tabs = {16, 9},
	.Button = {0, 8},
	.Icons = {8, 8},
	.Waves = {16, 6},
	.Fx = {16, 6},
	.Panel = {0, 0},
	.Select = {0, 0},
	.Pixel = {0, 0},
	.Swatch = {0, 0},
	.Mouse = {8, 8},
}

Icon :: enum u8 {
	Minus, Plus, Play, Stop, Pen, Fill, Loop_Start, Loop_End, Stop_Here,
}

Pointer :: enum u8 {
	Arrow, Hand, Beam,
}

POINTER_TIP := [Pointer][2]int {
	.Arrow = {0, 0},
	.Hand = {2, 0},
	.Beam = {4, 4},
}

ui_file :: proc($name: string) -> []u8 {
	when #exists("../../assets/ui/" + name) {
		return #load("../../assets/ui/" + name)
	} else {
		return nil
	}
}

skin_file :: proc(p: Part) -> []u8 {
	switch p {
	case .Cursor:
		return ui_file("cursor.png")
	case .Topbar:
		return ui_file("topbar.png")
	case .Statusbar:
		return ui_file("statusbar.png")
	case .Tabs:
		return ui_file("tabs.png")
	case .Button:
		return ui_file("button.png")
	case .Icons:
		return ui_file("icons.png")
	case .Waves:
		return ui_file("waves.png")
	case .Fx:
		return ui_file("fx.png")
	case .Panel:
		return ui_file("panel.png")
	case .Select:
		return ui_file("select.png")
	case .Pixel:
		return ui_file("pixel.png")
	case .Swatch:
		return ui_file("swatch.png")
	case .Mouse:
		return ui_file("mouse.png")
	}

	return nil
}

skin_step :: proc(ed: ^Editors) -> f32 {
	if ed.skin_loaded < len(Part) {
		p := Part(ed.skin_loaded)
		ed.skin[p], _ = rico.load_image(ed.mem, skin_file(p))
		ed.skin_loaded += 1
	}

	return f32(ed.skin_loaded) / f32(len(Part))
}

skin_destroy :: proc(ed: ^Editors) {
	for img in ed.skin {
		rico.image_delete(img)
	}
}

has :: proc(ed: ^Editors, p: Part) -> bool {
	return ed.skin[p].w > 0
}

hslice :: proc(mem: ^rico.Memory, img: rico.Image, x, y, w: int, row := 0, row_h := -1) {
	h := img.h if row_h < 0 else row_h
	sy := row * h
	edge := img.w / 2

	rico.blit(mem, img, x, y, 0, sy, edge, h)
	for i in 0..<w - 2 * edge {
		rico.blit(mem, img, x + edge + i, y, edge, sy, 1, h)
	}
	rico.blit(mem, img, x + w - edge, y, edge + 1, sy, edge, h)
}

nine :: proc(mem: ^rico.Memory, img: rico.Image, x, y, w, h: int) {
	ex, ey := img.w / 2, img.h / 2
	right, bottom := x + w - ex, y + h - ey

	rico.blit(mem, img, x, y, 0, 0, ex, ey)
	rico.blit(mem, img, right, y, ex + 1, 0, ex, ey)
	rico.blit(mem, img, x, bottom, 0, ey + 1, ex, ey)
	rico.blit(mem, img, right, bottom, ex + 1, ey + 1, ex, ey)

	for i in x + ex..<right {
		rico.blit(mem, img, i, y, ex, 0, 1, ey)
		rico.blit(mem, img, i, bottom, ex, ey + 1, 1, ey)
	}

	for j in y + ey..<bottom {
		rico.blit(mem, img, x, j, 0, ey, ex, 1)
		rico.blit(mem, img, right, j, ex + 1, ey, ex, 1)
	}
}

cell :: proc(ed: ^Editors, p: Part, i, row: int, r: Rect) -> bool {
	if !has(ed, p) {
		return false
	}

	c := CELL[p]
	rico.blit(ed.mem, ed.skin[p], r.x + (r.w - c.x) / 2, r.y + (r.h - c.y) / 2, i * c.x, row * c.y, c.x, c.y)

	return true
}

outline :: proc(ed: ^Editors, p: Part, r: Rect) -> bool {
	if !has(ed, p) {
		return false
	}

	img := ed.skin[p]
	rico.draw_image(ed.mem, img, r.x - (img.w - r.w) / 2, r.y - (img.h - r.h) / 2)

	return true
}

panel :: proc(ed: ^Editors, r: Rect, fallback := true) {
	if !has(ed, .Panel) {
		if fallback {
			frame(ed.mem, r, BAR)
		}
		return
	}

	img := ed.skin[.Panel]
	ex, ey := img.w / 2, img.h / 2
	nine(ed.mem, img, r.x - ex, r.y - ey, r.w + 2 * ex, r.h + 2 * ey)
}

draw_cursor :: proc(ed: ^Editors, mem: ^rico.Memory, x, y, w: int) {
	img := ed.skin[.Cursor]
	if img.w == 0 {
		rico.rectfill(mem, x, y, x + w - 1, y + rico.LINE_HEIGHT - 1, ACCENT)
		return
	}

	hslice(mem, img, x, y, w)
}

draw_mouse :: proc(ed: ^Editors, mem: ^rico.Memory, m: platform.Mouse, p: Pointer) -> bool {
	if !has(ed, .Mouse) {
		return false
	}

	c := CELL[.Mouse]
	tip := POINTER_TIP[p]
	rico.blit(mem, ed.skin[.Mouse], m.x - tip.x, m.y - tip.y, int(p) * c.x, 0, c.x, c.y)

	return true
}