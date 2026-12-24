package script

import "core:strings"

MAX_TEXTS :: 8

Lexer :: struct {
	src: string,
	at: int,
	line: int,
	texts: int,
	braces: [MAX_TEXTS]int,
}

lexer :: proc(src: string) -> Lexer {
	return {src = src, line = 1}
}

next :: proc(lx: ^Lexer) -> Token {
	if !skip_blanks(lx) {
		return {.Error, "comment never closes", lx.line}
	}

	rest := lx.src[lx.at:]
	if rest == "" {
		return {.Eof, "", lx.line}
	}

	ch := rest[0]

	switch {
	case ch == '"' || ch == '\'':
		size, ok := quoted_size(rest)
		tok := take(lx, .String, size)
		return tok if ok else {.Error, "text never closes", tok.line}

	case ch == '[' && long_level(rest) >= 0:
		size, ok := long_size(rest)
		tok := take(lx, .String, size)
		return tok if ok else {.Error, "text never closes", tok.line}

	case is_digit(ch) || (ch == '.' && len(rest) > 1 && is_digit(rest[1])):
		return take(lx, .Number, number_size(rest))
	case ch == '`' || (ch == '}' && lx.texts > 0 && lx.braces[lx.texts - 1] == 0):
		return text_piece(lx, rest)

	case is_name_char(ch):
		size := 0
		for size < len(rest) && is_name_char(rest[size]) {
			size += 1
		}
		return take(lx, word_kind(rest[:size]), size)
	}

	for kind in Kind.Dots ..= Kind.Dot {
		if strings.has_prefix(rest, SPELLING[kind]) {
			if lx.texts > 0 && kind == .Brace_Open {
				lx.braces[lx.texts - 1] += 1
			}
			if lx.texts > 0 && kind == .Brace_Close {
				lx.braces[lx.texts - 1] -= 1
			}
			return take(lx, kind, len(SPELLING[kind]))
		}
	}
	tok := take(lx, .Error, 1)
	tok.text = "unknown symbol"
	return tok
}

@(private)
take :: proc(lx: ^Lexer, kind: Kind, size: int) -> Token {
	tok := Token{kind, lx.src[lx.at:][:size], lx.line}
	lx.at += size
	lx.line += strings.count(tok.text, "\n")
	return tok
}

@(private)
word_kind :: proc(word: string) -> Kind {
	for kind in Kind.And ..= Kind.While {
		if SPELLING[kind] == word {
			return kind
		}
	}
	return .Name
}

@(private)
skip_blanks :: proc(lx: ^Lexer) -> bool {
	for lx.at < len(lx.src) {
		rest := lx.src[lx.at:]

		switch {
		case rest[0] == '\n':
			lx.line += 1
			lx.at += 1
		case rest[0] == ' ' || rest[0] == '\t' || rest[0] == '\r':
			lx.at += 1
		case strings.has_prefix(rest, "--[") && long_level(rest[2:]) >= 0:
			size, ok := long_size(rest[2:])
			take(lx, .Eof, size + 2)
			if !ok {
				return false
			}
		case strings.has_prefix(rest, "--"):
			for lx.at < len(lx.src) && lx.src[lx.at] != '\n' {
				lx.at += 1
			}
		case:
			return true
		}
	}
	return true
}

@(private)
long_level :: proc(s: string) -> int {
	i := 1
	for i < len(s) && s[i] == '=' {
		i += 1
	}
	return i - 1 if i < len(s) && s[i] == '[' else -1
}

@(private)
long_size :: proc(s: string) -> (size: int, ok: bool) {
	level := long_level(s)

	for i := level + 2; i < len(s); i += 1 {
		if s[i] != ']' {
			continue
		}

		j := i + 1
		for j < len(s) && s[j] == '=' {
			j += 1
		}
		if j < len(s) && s[j] == ']' && j - i - 1 == level {
			return j + 1, true
		}
	}
	return len(s), false
}

@(private)
quoted_size :: proc(s: string) -> (size: int, ok: bool) {
	i := 1

	for i < len(s) {
		switch s[i] {
		case s[0]:
			return i + 1, true
		case '\n':
			return i, false
		case '\\':
			skip_spaces := i + 1 < len(s) && s[i + 1] == 'z'
			i += 2
			for skip_spaces && i < len(s) && strings.is_space(rune(s[i])) {
				i += 1
			}
		case:
			i += 1
		}
	}
	return len(s), false
}

@(private)
number_size :: proc(s: string) -> int {
	hex := len(s) > 1 && s[0] == '0' && (s[1] == 'x' || s[1] == 'X')
	i := 1

	for i < len(s) {
		prev := s[i - 1]
		exp := (prev == 'p' || prev == 'P') if hex else (prev == 'e' || prev == 'E')
		sign := s[i] == '+' || s[i] == '-'

		if !is_name_char(s[i]) && s[i] != '.' && !(sign && exp) {
			break
		}
		i += 1
	}
	return i
}

@(private)
is_digit :: proc(ch: u8) -> bool {
	return ch >= '0' && ch <= '9'
}

@(private)
is_name_char :: proc(ch: u8) -> bool {
	return is_digit(ch) || ch == '_' || (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch >= 0x80
}
@(private)
text_piece :: proc(lx: ^Lexer, rest: string) -> Token {
	i := 1

	for i < len(rest) && rest[i] != '\n' {
		switch rest[i] {
		case '\\':
			i += 1
		case '`':
			if rest[0] == '}' {
				lx.texts -= 1
			}
			return take(lx, .Text, i + 1)
		case '{':
			if rest[0] == '`' {
				if lx.texts == MAX_TEXTS {
					tok := take(lx, .Error, i + 1)
					tok.text = "too many texts inside each other"
					return tok
				}
				lx.braces[lx.texts] = 0
				lx.texts += 1
			}
			return take(lx, .Text, i + 1)
		}
		i += 1
	}

	lx.texts = 0
	tok := take(lx, .Error, min(i, len(rest)))
	tok.text = "text never closes"
	return tok
}