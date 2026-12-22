package luabind

import "rico16:rico"
import "rico16:script"

count_tokens :: proc(src: string, lang := rico.Lang.Lua) -> int {
	if lang == .Fennel {
		return count_fennel_tokens(src)
	}

	return script.count(src)
}