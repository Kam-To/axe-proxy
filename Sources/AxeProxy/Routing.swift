import Foundation

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

struct Route {
    static let commands: Set<String> = [
        "describe-ui", "tap", "swipe", "drag", "draw", "type", "button", "key",
        "key-combo", "key-sequence", "gesture", "touch", "slider", "screenshot",
    ]
    let device: String
    let command: String
    let line: String
    let json: Bool
    let workerArgs: [String]
    private let selectedScreen: Bool

    init?(_ arguments: [String], directory: String? = nil) {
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
        var words = [name]
        var capture = [String: String]()
        var options = true
        var idx = 1
        while idx < args.count {
            let token = args[idx]
            idx += 1
            let key = String(token.prefix { $0 != "=" })
            if options && (key == "--udid" || name == "screenshot") {
                let value: String
                if token == key {
                    guard idx < args.count else { return nil }
                    value = args[idx]
                    idx += 1
                } else {
                    value = String(token.dropFirst(key.count + 1))
                }
                if key == "--udid" {
                    guard udid == nil, let id = UUID(uuidString: value) else { return nil }
                    udid = id.uuidString
                } else {
                    guard ["--output", "--screen-id", "--screen-uuid"].contains(key),
                          capture[key] == nil, !value.isEmpty, !value.hasPrefix("-") else { return nil }
                    capture[key] = value
                }
                continue
            }
            // Paths, stdin, help and diagnostics must retain the caller's environment.
            if options {
                if ["--file", "--stdin", "--device-set", "--output", "--help", "-h",
                    "--help-hidden", "--verbose", "--version", "--input-mode", "--json"].contains(key) {
                    return nil
                }
                if token == "--agent" { formatted = true }
                if token == "--" { options = false }
            }
            words.append(token)
        }
        guard let udid else { return nil }
        selectedScreen = capture["--screen-id"] != nil
        if name == "screenshot" {
            guard selectedScreen == (capture["--screen-uuid"] != nil) else { return nil }
            if let id = capture["--screen-id"], let uuid = capture["--screen-uuid"] {
                words += ["--screen-id", id, "--screen-uuid", uuid]
            }
            // Serve may have been started by a caller in a different directory.
            let path = capture["--output"] ?? ""
            guard !path.hasPrefix("~") else { return nil }
            let output: String
            if path.hasPrefix("/") {
                output = path
            } else {
                let cwd = directory ?? FileManager.default.currentDirectoryPath
                guard cwd.hasPrefix("/") else { return nil }
                output = (cwd as NSString).appendingPathComponent(path)
            }
            words += ["--output", output]
            workerArgs = (formatted ? ["--output", "json"] : []) + words + ["--udid", udid]
        } else {
            workerArgs = arguments
        }
        // AXe serve uses a line tokenizer, not a shell. Never send a second line.
        guard !words.contains(where: { $0.contains(where: \.isNewline) }) else { return nil }
        device = udid
        command = name
        line = words.map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }.joined(separator: " ")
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
        if command == "screenshot" {
            guard let capture = data["result"] as? [String: Any],
                  let path = capture["path"] as? String, !path.isEmpty else {
                throw Failure("Missing screenshot path")
            }
            var reply = Response(body: Data((path + "\n").utf8))
            if !selectedScreen { reply.diagnostic = "Screenshot saved to \(path)\n" }
            return reply
        }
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
    var diagnostic: String?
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
