package script

import "core:fmt"
import "core:strings"

TAB_MARK :: "-->8"
TAB_MARK_FENNEL :: ";->8"

is_tab_mark :: proc(line: string) -> bool {
	s := strings.trim_right(line, "\r")
	return s == TAB_MARK || s == TAB_MARK_FENNEL
}

line_name :: proc(src: string, line: int) -> string {
	tab, in_tab, tabs, n := 1, 0, 1, 0

	rest := src
	for text in strings.split_lines_iterator(&rest) {
		n += 1
		if is_tab_mark(text) {
			tabs += 1
			if n <= line {
				tab += 1
				in_tab = 0
			}
		} else if n <= line {
			in_tab += 1
		}
	}

	if tabs == 1 {
		return fmt.tprintf("line %d", line)
	}
	return fmt.tprintf("tab %d, line %d", tab, max(in_tab, 1))
}