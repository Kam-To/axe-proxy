import Foundation

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

struct Route {
    static let commands: Set<String> = [
        "describe-ui", "tap", "swipe", "drag", "draw", "type", "button", "key",
        "key-combo", "key-sequence", "gesture", "touch", "slider",
    ]
    let device: String
    let command: String
    let line: String
    let json: Bool

    init?(_ arguments: [String]) {
        var args = arguments
        var formatted = false
        if args.starts(with: ["--output", "json"]) {
            args.removeFirst(2)
            formatted = true
        } else if args.first == "--output=json" {
            args.removeFirst()
            formatted = true
        }
        guard let name = args.first, Self.commands.contains(name) else { return nil }
        var udid: String?
        var words = [String]()
        var options = true
        var idx = 0
        while idx < args.count {
            let token = args[idx]
            idx += 1
            if options && (token == "--udid" || token.hasPrefix("--udid=")) {
                guard udid == nil else { return nil }
                let value: String
                if token == "--udid" {
                    guard idx < args.count else { return nil }
                    value = args[idx]
                    idx += 1
                } else { value = String(token.dropFirst(7)) }
                guard let id = UUID(uuidString: value) else { return nil }
                udid = id.uuidString
                continue
            }
            // Paths, stdin, help and diagnostics must retain the caller's environment.
            if options {
                let key = String(token.prefix { $0 != "=" })
                if ["--file", "--stdin", "--device-set", "--output", "--help", "-h",
                    "--help-hidden", "--verbose", "--version", "--input-mode", "--json"].contains(key) {
                    return nil
                }
                if token == "--agent" { formatted = true }
                if token == "--" { options = false }
            }
            // AXe serve uses a line tokenizer, not a shell. Never send a second line.
            guard !token.contains(where: { $0.isNewline }) else { return nil }
            words.append("'" + token.replacingOccurrences(of: "'", with: "'\\''") + "'")
        }
        guard let udid else { return nil }
        device = udid
        command = name
        line = words.joined(separator: " ")
        json = formatted
    }

    func render(_ raw: Data) throws -> Response {
        guard let result = try JSONSerialization.jsonObject(with: raw) as? [String: Any],
              let failed = result["didError"] as? Bool,
              result["command"] as? String == command ||
                (json && result["schema"] as? String == "axe.output.agent-result") else {
            throw Failure("Unexpected AXe reply")
        }
        if json { return Response(code: failed ? 1 : 0, body: raw) }
        if failed {
            let error = result["error"] as? [String: Any]
            let message = error?["message"] as? String ?? "AXe command failed"
            return Response(error: message, code: error?["code"] as? String == "invalidArguments" ? 64 : 1)
        }
        guard let data = result["data"] as? [String: Any] else { throw Failure("Missing AXe data") }
        if command == "describe-ui" {
            guard let tree = data["result"] else { throw Failure("Missing accessibility tree") }
            var encoded = try JSONSerialization.data(withJSONObject: tree, options: [.fragmentsAllowed])
            encoded.append(10)
            return Response(body: encoded)
        }
        let messages = data["messages"] as? [String] ?? []
        return Response(body: Data(messages.map { $0 + "\n" }.joined().utf8))
    }
}

struct Request: Codable {
    enum Action: String, Codable { case run, status, stop }
    let action: Action
    var args: [String] = []
}

struct Response: Codable {
    let code: Int32
    let body: Data
    var stderr = false
    var passthrough = false

    init(code: Int32 = 0, body: Data = Data(), passthrough: Bool = false) {
        self.code = code
        self.body = body
        self.passthrough = passthrough
    }

    init(error: String, code: Int32 = 1) {
        self.init(code: code, body: Data((error + "\n").utf8))
        stderr = true
    }
}
