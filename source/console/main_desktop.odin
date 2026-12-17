#+build !js
package main

import "core:fmt"
import "core:log"
import "core:os"
import "rico16:platform"

main :: proc() {
	context.logger = log.create_console_logger()

	if len(os.args) > 1 && os.args[1] == "--version" {
		fmt.println("rico16", VERSION)
		return
	}

	when ODIN_OS == .Darwin {
		mac_home()
	}

	pf: platform.Interface = backend

	if png, ok := exported_cart(); ok {
		play_exported(pf, png)
		return
	}

	con := new(Console)
	defer free(con)

	if !console_start(con, pf, os.args[1] if len(os.args) > 1 else "") {
		return
	}
	defer console_stop(con)

	for console_step(con) {}
}