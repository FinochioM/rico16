#+build js
package main

export_game :: proc(con: ^Console, name: string) {
	shell_print(&con.shell, "export on the web comes in the next step", BAD)
}