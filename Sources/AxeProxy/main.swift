import Foundation
import Darwin

func exchange(_ request: Request, fd: Int32) throws -> Response {
    defer { close(fd) }
    let data = try JSONEncoder().encode(request)
    guard data.count < 1024 * 1024 else { throw Failure("Request exceeds 1 MiB") }
    do {
        try sendLine(data, to: fd)
        let line = try receiveLine(from: fd, timeout: 150)
        return try JSONDecoder().decode(Response.self, from: line)
    } catch {
        if request.action == .run {
            throw Failure("Worker connection failed: \(error). Outcome unknown. Check UI before retrying.")
        }
        throw error
    }
}

func management(_ args: [String], config: Config) throws {
    guard args.count == 2 || args.count == 3 else { throw Failure("Use proxy help") }
    if args[1] == "doctor" {
        print("AXe: \(config.axe.path)\nSockets: \(config.directory)\nIdle timeout: \(config.idle)s")
        fflush(nil)
        try config.forward(["--version"])
    }
    try config.prepare()
    if args[1] == "_worker", args.count == 3, let device = UUID(uuidString: args[2]) {
        _ = setsid()
        try runWorker(config, device: device.uuidString)
        return
    }
    guard let action = Request.Action(rawValue: args[1] == "stats" ? "status" : args[1]), action != .run else { throw Failure("Use proxy help") }
    let files = try FileManager.default.contentsOfDirectory(atPath: config.directory)
    var devices = files.filter { $0.hasSuffix(".sock") }.compactMap { UUID(uuidString: String($0.dropLast(5))) }
    if args.count == 3 {
        guard let id = UUID(uuidString: args[2]) else { throw Failure("Expected a simulator UUID") }
        devices = [id]
    }
    var reports = [String]()
    for device in devices.sorted(by: { $0.uuidString < $1.uuidString }) {
        let socket = config.socket(device.uuidString)
        guard let fd = try? endpoint(socket, listenForClients: false) else { continue }
        do {
            let result = try exchange(Request(action: action), fd: fd)
            reports.append(String(decoding: result.body, as: UTF8.self))
        } catch where action == .status && !FileManager.default.fileExists(atPath: socket) {
            // This session expired between connecting and reading its status.
            continue
        }
    }
    print("[" + reports.joined(separator: ",") + "]")
}

let version = "0.2.0"
let args = Array(CommandLine.arguments.dropFirst())
do {
    if args == ["proxy", "version"] {
        print(version)
    } else if args.first == "proxy", args.count == 1 || args[1] == "help" {
        print("""
        axe-proxy \(version) — pass AXe commands as usual
          proxy version          Show proxy version (--version reports AXe)
          proxy doctor           Show resolved AXe and runtime directory
          proxy status [UDID]    Show active sessions and request timings (JSON)
          proxy stop [UDID]      Close idle or completed sessions
        AXE_PROXY_AXE: path to real AXe. AXE_PROXY_IDLE_SECONDS: default 300.
        """)
    } else {
        let config = try Config()
        if args.first == "proxy" {
            signal(SIGPIPE, SIG_IGN)
            try management(args, config: config)
        } else {
            guard let route = Route(args) else { try config.forward(args) }
            try config.prepare()
            let fd = try config.connect(route.device)
            signal(SIGPIPE, SIG_IGN)
            let reply = try exchange(Request(action: .run, args: route.workerArgs), fd: fd)
            if reply.passthrough {
                signal(SIGPIPE, SIG_DFL)
                try config.forward(args)
            }
            if let diagnostic = reply.diagnostic {
                try FileHandle.standardError.write(contentsOf: Data(diagnostic.utf8))
            }
            let stream = reply.stderr ? FileHandle.standardError : FileHandle.standardOutput
            try stream.write(contentsOf: reply.body)
            exit(reply.code)
        }
    }
} catch {
    FileHandle.standardError.write(Data("axe-proxy: \(error)\n".utf8))
    exit(1)
}
