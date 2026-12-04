package main

import "rico16:rico"

BOOT_SCALE :: 4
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
	anim: rico.Image,
	bar: rico.Image,
	ticks: int,
	hold: int,
	progress: f32,
}

boot_init :: proc(b: ^Boot, mem: ^rico.Memory) {
	b.anim, _ = rico.load_image(mem, boot_file("boot.png"))
	b.bar, _ = rico.load_image(mem, boot_file("bar.png"))
}

boot_destroy :: proc(b: ^Boot) {
	rico.image_delete(b.anim)
	rico.image_delete(b.bar)
}

frame_w :: proc(b: ^Boot, logo: rico.Image) -> int {
	return logo.w if logo.w > 0 else b.anim.h
}

frame_count :: proc(b: ^Boot, logo: rico.Image) -> int {
	if b.anim.w == 0 {
		return 1
	}
	return max(b.anim.w / frame_w(b, logo), 1)
}

boot_tick :: proc(b: ^Boot, loaded: f32, logo: rico.Image) -> bool {
	b.ticks += 1
	b.progress = min(loaded, f32(b.ticks) / BOOT_FRAMES)

	if b.progress >= 1 {
		b.hold += 1
	}

	return b.hold >= BOOT_HOLD
}

draw_frame :: proc(mem: ^rico.Memory, img: rico.Image, sx, sw, x, y: int) {
	for j in 0..< img.h {
		for i in 0..< sw {
			u := sx + i
			if u >= img.w {
				break
			}

			c := img.px[j * img.w + u]
			if c == rico.NO_COLOR {
				continue
			}

			px, py := x + i * BOOT_SCALE, y + j * BOOT_SCALE
			rico.rectfill(mem, px, py, px + BOOT_SCALE - 1, py + BOOT_SCALE - 1, c)
		}
	}
}

boot_draw :: proc(b: ^Boot, mem: ^rico.Memory, logo: rico.Image) {
	w, h := rico.screen_size(mem)

	rico.cls(mem, 0)

	img := b.anim if b.anim.w > 0 else logo
	fw := frame_w(b, logo)

	lh := img.h * BOOT_SCALE if img.w > 0 else rico.LINE_HEIGHT
	bh := b.bar.h / 2 if b.bar.w > 0 else 3
	y := (h - lh - 8 - bh) / 2

	if img.w > 0 {
		n := frame_count(b, logo)
		f := min(int(b.progress * f32(n - 1)), n - 1)
		draw_frame(mem, img, f * fw, fw, (w - fw * BOOT_SCALE) / 2, y)
	} else {
		title := "RICO-16"
		rico.print(mem, title, w / 2 - rico.text_width(mem, title) / 2, y, BRIGHT)
	}

	y += lh + 8

	if b.bar.w > 0 {
		x := (w - b.bar.w) / 2
		rico.blit(mem, b.bar, x, y, 0, 0, b.bar.w, bh)
		rico.blit(mem, b.bar, x, y, 0, bh, int(f32(b.bar.w) * b.progress), bh)
	} else {
		rico.rectfill(mem, w / 2 - 40, y, w / 2 - 40 + int(80 * b.progress), y + 2, GOOD)
	}
}