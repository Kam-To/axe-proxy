import Darwin
import Foundation

final class Session {
    let process = Process()
    let input = Pipe()
    let output = Pipe()

    init(axe: URL, device: String) throws {
        process.executableURL = axe
        process.arguments = ["serve", "--udid", device]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        do {
            try configure(input.fileHandleForWriting.fileDescriptor)
            let data = try receiveLine(from: output.fileHandleForReading.fileDescriptor, timeout: 12)
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            let result = (json?["data"] as? [String: Any])?["result"] as? [String: Any]
            guard result?["ready"] as? Bool == true, result?["udid"] as? String == device else {
                throw Failure("AXe serve was not ready")
            }
        } catch {
            stop()
            throw error
        }
    }

    func stop() {
        try? input.fileHandleForWriting.close()
        try? output.fileHandleForReading.close()
        for _ in 0..<20 where process.isRunning { usleep(10_000) }
        if process.isRunning { process.terminate() }
    }

    func execute(_ route: Route) throws -> Response {
        try sendLine(Data(route.line.utf8), to: input.fileHandleForWriting.fileDescriptor)
        let data = try receiveLine(from: output.fileHandleForReading.fileDescriptor, timeout: 120, limit: 16 << 20)
        return try route.render(data + Data([10]))
    }
}

struct Statistics: Encodable {
    let udid: String
    let pid = getpid()
    var servePID: Int32?
    var starts = 0
    var commands = 0
    var failures = 0
    var totalMS = 0.0
    var lastMS = 0.0
    let startedAt = Date().timeIntervalSince1970
}

// One serial listener per simulator. A blocked simulator cannot stall another device.
func runWorker(_ config: Config, device: String) throws {
    let path = config.socket(device)
    let lock = open(path + ".lock", O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
    guard lock >= 0 else { throw systemFailure("lock") }
    defer { close(lock) }
    guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { return }
    unlink(path)
    let listener = try endpoint(path, listenForClients: true)
    defer { close(listener); unlink(path) }
    var session: Session?
    defer { session?.stop() }
    var stats = Statistics(udid: device)
    var stopping = false
    var expiry = now() + config.idle
    while !stopping, try ready(listener, POLLIN, until: expiry) {
        let fd = accept(listener, nil, nil)
        if fd < 0 {
            if errno == EINTR || errno == EAGAIN { continue }
            throw systemFailure("accept")
        }
        defer { close(fd) }
        do {
            try checkPeer(fd)
            let data = try receiveLine(from: fd, timeout: 3, limit: 1024 * 1024)
            let request = try JSONDecoder().decode(Request.self, from: data)
            let reply: Response
            switch request.action {
            case .status, .stop:
                stats.servePID = session?.process.isRunning == true ? session?.process.processIdentifier : nil
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                reply = Response(body: try encoder.encode(stats))
                stopping = request.action == .stop
                if stopping {
                    session?.stop()
                    session = nil
                }
            case .run:
                guard let route = Route(request.args), route.device == device else {
                    throw Failure("Invalid device or command")
                }
                if session?.process.isRunning != true {
                    session?.stop()
                    // Passthrough is safe only before the command has reached AXe.
                    do {
                        session = try Session(axe: config.axe, device: device)
                        stats.starts += 1
                    } catch {
                        try sendLine(JSONEncoder().encode(Response(passthrough: true)), to: fd)
                        return
                    }
                }
                guard let active = session else { throw Failure("No AXe session") }
                let start = now()
                do {
                    reply = try active.execute(route)
                } catch {
                    session?.stop()
                    session = nil
                    reply = Response(error: "AXe response lost: \(error). Outcome unknown. Check UI before retrying.")
                }
                stats.commands += 1
                if reply.code != 0 { stats.failures += 1 }
                stats.lastMS = (now() - start) * 1000
                stats.totalMS += stats.lastMS
                expiry = now() + config.idle
            }
            try sendLine(JSONEncoder().encode(reply), to: fd)
        } catch {
            // A disconnected client must not tear down other callers or repeat an action.
            continue
        }
    }
}
