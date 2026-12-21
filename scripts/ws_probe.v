// Minimal WebSocket probe used by api_conformance.ps1.
//
// Usage: ws_probe <ws-url> <peer-token>
// Sends a `hello` envelope and prints the first server reply.
import net.websocket
import os

fn main() {
	if os.args.len < 3 {
		eprintln('usage: ws_probe <ws-url> <peer-token>')
		exit(2)
	}
	address := os.args[1]
	token := os.args[2]
	mut ws := websocket.new_client(address)!
	ws.connect()!
	ws.on_message(fn (mut c websocket.Client, msg &websocket.Message) ! {
		println(msg.payload.bytestr())
		c.close(1000, 'done') or {}
	})
	ws.write_string('{"v":1,"kind":"hello","from":"idm:s2.corp","peer_token":"${token}","msg_id":"probe"}')!
	ws.listen()!
}
