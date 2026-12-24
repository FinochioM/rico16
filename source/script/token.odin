package script

Kind :: enum u8 {
	Eof, Error,
	Name, Number, String, Text,

	And, Break, Do, Else, Elseif, End, False, For, Function, Goto, If,
	In, Local, Nil, Not, Or, Repeat, Return, Then, True, Until, While,

	Dots, Concat_Set, Floor_Set,
	Add_Set, Sub_Set, Mul_Set, Div_Set, Mod_Set,
	Concat, Equal, Not_Equal, Bang_Equal, Less_Equal, More_Equal,
	Floor, Label, Shift_Left, Shift_Right,
	Add, Sub, Mul, Div, Mod, Pow, Len, Amp, Tilde, Pipe,
	Less, More, Set,
	Paren_Open, Paren_Close, Brace_Open, Brace_Close, Bracket_Open, Bracket_Close,
	Semicolon, Colon, Comma, Dot,
}

SPELLING := [Kind]string {
	.Eof = "end of cart", .Error = "error",
	.Name = "name", .Number = "number", .String = "string", .Text = "text",

	.And = "and", .Break = "break", .Do = "do", .Else = "else",
	.Elseif = "elseif", .End = "end", .False = "false", .For = "for",
	.Function = "function", .Goto = "goto", .If = "if", .In = "in",
	.Local = "local", .Nil = "nil", .Not = "not", .Or = "or",
	.Repeat = "repeat", .Return = "return", .Then = "then", .True = "true",
	.Until = "until", .While = "while",

	.Dots = "...", .Concat_Set = "..=", .Floor_Set = "//=",
	.Add_Set = "+=", .Sub_Set = "-=", .Mul_Set = "*=", .Div_Set = "/=", .Mod_Set = "%=",
	.Concat = "..", .Equal = "==", .Not_Equal = "~=", .Bang_Equal = "!=",
	.Less_Equal = "<=", .More_Equal = ">=",
	.Floor = "//", .Label = "::", .Shift_Left = "<<", .Shift_Right = ">>",
	.Add = "+", .Sub = "-", .Mul = "*", .Div = "/", .Mod = "%", .Pow = "^",
	.Len = "#", .Amp = "&", .Tilde = "~", .Pipe = "|",
	.Less = "<", .More = ">", .Set = "=",
	.Paren_Open = "(", .Paren_Close = ")", .Brace_Open = "{", .Brace_Close = "}",
	.Bracket_Open = "[", .Bracket_Close = "]",
	.Semicolon = ";", .Colon = ":", .Comma = ",", .Dot = ".",
}

FREE :: bit_set[Kind]{
	.End, .Local,
	.Paren_Close, .Brace_Close, .Bracket_Close,
	.Semicolon, .Colon, .Comma, .Dot,
}

Token :: struct {
	kind: Kind,
	text: string,
	line: int,
}

count :: proc(src: string) -> int {
	lx := lexer(src)
	n := 0
	last: Token

	for {
		tok := next(&lx)
		if tok.kind == .Eof {
			return n
		}

		inside_text := tok.kind == .Text && tok.text[0] == '}'
		if tok.kind not_in FREE && !inside_text {
			n += 1
		}
		if tok.kind == .Name && last.kind == .Name && last.text == "const" {
			n -= 1
		}
		last = tok
	}
}