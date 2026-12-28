package main

import "core:strings"

complete :: proc(con: ^Console) {
	sh := &con.shell

	line := string(sh.input[:])
	space := strings.index_byte(line, ' ')
	if space < 0 {
		return
	}

	command := line[:space]
	if command != "load" && command != "cd" && command != "import" {
		return
	}

	typed := strings.trim_left_space(line[space:])
	cut := strings.last_index_any(typed, "/\\") + 1
	folder, part := typed[:cut], typed[cut:]

	infos, ok := dir_list(folder if folder != "" else ".")
	if !ok {
		return
	}

	matches := make([dynamic]string, context.temp_allocator)
	for fi in infos {
		if !fits(command, fi) || !starts_with(fi.name, part) {
			continue
		}
		if strings.has_prefix(fi.name, ".") && part == "" {
			continue
		}
		append(&matches, cat(fi.name, "/") if fi.is_dir else fi.name)
	}

	if len(matches) == 0 {
		return
	}

	same := matches[0]
	for m in matches[1:] {
		n := 0
		for n < min(len(same), len(m)) && same[n] == m[n] {
			n += 1
		}
		same = same[:n]
	}

	if len(same) > len(part) || len(matches) == 1 {
		set_input(sh, strings.concatenate({command, " ", folder, same}, context.temp_allocator))
		return
	}

	shell_print(sh, strings.join(matches[:], "  ", context.temp_allocator), BRIGHT)
}

fits :: proc(command: string, fi: Dir_Entry) -> bool {
	if fi.is_dir {
		return true
	}

	switch command {
	case "load":
		return is_cart(fi.name)
	case "import":
		lower := strings.to_lower(fi.name, context.temp_allocator)
		return strings.has_suffix(lower, ".wav") || strings.has_suffix(lower, ".brr")
	}
	return false
}

starts_with :: proc(name, part: string) -> bool {
	return len(name) >= len(part) && strings.equal_fold(name[:len(part)], part)
}