package main

import "core:strings"

Watch :: struct {
	paths: [3]string,
	last: [3]i64,
}

watch_start :: proc(w: ^Watch, path: string) {
	sheet, pals := art_paths(path)
	w.paths = {path, strings.clone(sheet), strings.clone(pals)}

	for p, i in w.paths {
		w.last[i] = file_time(p)
	}
}

watch_stop :: proc(w: ^Watch) {
	delete(w.paths[1])
	delete(w.paths[2])
	w^ = {}
}

watch_changed :: proc(w: ^Watch) -> bool {
	changed := false

	for p, i in w.paths {
		if p == "" {
			continue
		}

		t := file_time(p)
		if t == 0 || t == w.last[i] {
			continue
		}

		w.last[i] = t
		changed = true
	}

	return changed
}
