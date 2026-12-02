package main

import "rico16:rico"

LOGO_W :: 128
LOGO_TICKS :: 6
BOOT_FRAMES :: 120
BOOT_HOLD :: 40

boot_file :: proc($name: string) -> []u8 {
	when #exists("../../assets/boot/" + name) {
		return #load("../../assets/boot/" + name)
	} else {
		return nil
	}
}

Boot :: struct {
	logo: rico.Image,
	bar: rico.Image,
	ticks: int,
	hold: int,
	progress: f32,
}

boot_init :: proc(b: ^Boot, mem: ^rico.Memory) {
	b.logo, _ = rico.load_image(mem, boot_file("logo.png"))
	b.bar, _ = rico.load_image(mem, boot_file("bar.png"))
}

boot_destroy :: proc(b: ^Boot) {
	rico.image_delete(b.logo)
	rico.image_delete(b.bar)
}

logo_frames :: proc(b: ^Boot) -> int {
	return max(b.logo.w / LOGO_W, 1)
}

boot_tick :: proc(b: ^Boot, loaded: f32) -> bool {
	b.ticks += 1
	b.progress = min(loaded, f32(b.ticks) / BOOT_FRAMES)

	if b.progress >= 1 && b.ticks >= logo_frames(b) * LOGO_TICKS {
		b.hold += 1
	}

	return b.hold >= BOOT_HOLD
}

boot_draw :: proc(b: ^Boot, mem: ^rico.Memory) {
	w, h := rico.screen_size(mem)

	rico.cls(mem, 0)

	if b.logo.w > 0 {
		f := min(b.ticks / LOGO_TICKS, logo_frames(b) - 1)
		lw := min(LOGO_W, b.logo.w)
		rico.blit(mem, b.logo, (w - lw) / 2, h / 2 - b.logo.h, f * LOGO_W, 0, lw, b.logo.h)
	} else {
		title := "RICO-16"
		rico.print(mem, title, w / 2 - rico.text_width(mem, title) / 2, h / 2 - 8, BRIGHT)
	}

	if b.bar.w > 0 {
		bh := b.bar.h / 2
		x := (w - b.bar.w) / 2
		y := h / 2 + 8
		rico.blit(mem, b.bar, x, y, 0, 0, b.bar.w, bh)
		rico.blit(mem, b.bar, x, y, 0, bh, int(f32(b.bar.w) * b.progress), bh)
	} else {
		rico.rectfill(mem, w / 2 - 40, h / 2 + 4, w / 2 - 40 + int(80 * b.progress), h / 2 + 6, GOOD)
	}
}