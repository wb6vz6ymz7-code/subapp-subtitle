import Foundation
import Network

// 簡易 MCP Server（Streamable HTTP / JSON-RPC），跑在手機上 port 8765
// 同 WiFi 的電腦可用 http://<手機IP>:8765/mcp 連
final class MCPServer: ObservableObject {
    @Published var running = false
    private var listener: NWListener?
    var statusProvider: () -> String = { "ok" }

    func toggle() { running ? stop() : start() }
    func start() {
        let params = NWParameters.tcp
        listener = try? NWListener(using: params, on: 8765)
        listener?.newConnectionHandler = { [weak self] conn in self?.handle(conn) }
        listener?.start(queue: .global())
        running = true
    }
    func stop() { listener?.cancel(); running = false }

    private func handle(_ conn: NWConnection) {
        conn.start(queue: .global())
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, _, _ in
            guard let self, let data, let text = String(data: data, encoding: .utf8) else {
                conn.cancel(); return
            }
            let body = text.components(separatedBy: "\r\n\r\n").dropFirst().joined(separator: "\r\n\r\n")
            let reply = self.dispatch(body)
            let http = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(reply.utf8.count)\r\nConnection: close\r\n\r\n\(reply)"
            conn.send(content: http.data(using: .utf8), completion: .contentProcessed { _ in conn.cancel() })
        }
    }

    private func dispatch(_ body: String) -> String {
        guard let obj = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any],
              let method = obj["method"] as? String else {
            return #"{"jsonrpc":"2.0","id":null,"error":{"code":-32700,"message":"parse error"}}"#
        }
        let id = obj["id"] ?? 0
        func wrap(_ result: String) -> String {
            "{\"jsonrpc\":\"2.0\",\"id\":\(id),\"result\":\(result)}"
        }
        switch method {
        case "initialize":
            return wrap(#"{"protocolVersion":"2025-03-26","capabilities":{"tools":{}},"serverInfo":{"name":"subapp","version":"1.0"}}"#)
        case "tools/list":
            return wrap(#"{"tools":[{"name":"app_status","description":"字幕君目前狀態","inputSchema":{"type":"object","properties":{}}},{"name":"ping","description":"測試連線","inputSchema":{"type":"object","properties":{}}}]}"#)
        case "tools/call":
            let params = obj["params"] as? [String: Any]
            let name = params?["name"] as? String ?? ""
            let text = name == "app_status" ? statusProvider() : "pong"
            let escaped = text.replacingOccurrences(of: "\"", with: "\\\"")
            return wrap("{\"content\":[{\"type\":\"text\",\"text\":\"\(escaped)\"}]}")
        case "ping":
            return wrap("{}")
        default:
            return "{\"jsonrpc\":\"2.0\",\"id\":\(id),\"error\":{\"code\":-32601,\"message\":\"method not found\"}}"
        }
    }
}
