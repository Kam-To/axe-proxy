import CryptoKit
import Foundation
import Darwin

struct Config {
    let executable: URL
    let axe: URL
    let directory: String
    let idle: Double

    init() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["AXE_PROXY_FORWARDED"] == nil else {
            throw Failure("Recursive AXe invocation. Set AXE_PROXY_AXE to the real AXe executable.")
        }
        guard let own = Bundle.main.executableURL?.resolvingSymlinksInPath() else {
            throw Failure("Cannot locate axe-proxy")
        }
        executable = own
        let adjacent = own.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("libexec/axe-proxy/axe").path
        let search = (env["PATH"] ?? "").split(separator: ":")
            .filter { $0.hasPrefix("/") }.map { String($0) + "/axe" }
        let paths = env["AXE_PROXY_AXE"].map { [$0] } ?? ([adjacent] + search)
        guard let selected = paths.first(where: {
            FileManager.default.isExecutableFile(atPath: $0) &&
            URL(fileURLWithPath: $0).resolvingSymlinksInPath() != own
        }) else { throw Failure("Set AXE_PROXY_AXE to an executable AXe 2.3.0+ binary (not this proxy)") }
        axe = URL(fileURLWithPath: selected).resolvingSymlinksInPath()
        let seconds = Double(env["AXE_PROXY_IDLE_SECONDS"] ?? "300") ?? 300
        idle = seconds.isFinite ? min(86400, max(1, seconds)) : 300
        let identity = [own.path, axe.path, env["DEVELOPER_DIR"] ?? "", env["AXE_DEVICE_SET_PATH"] ?? "", String(idle)]
        let key = SHA256.hash(data: Data(identity.joined(separator: "\0").utf8))
            .prefix(10).map { String(format: "%02x", $0) }.joined()
        directory = "/private/tmp/axe-proxy-\(getuid())-\(key)"
    }

    func prepare() throws {
        if mkdir(directory, 0o700) != 0 && errno != EEXIST { throw systemFailure("mkdir") }
        var info = stat()
        guard lstat(directory, &info) == 0, info.st_uid == getuid(),
              (info.st_mode & S_IFMT) == S_IFDIR, info.st_mode & 0o077 == 0 else {
            throw Failure("Unsafe proxy runtime directory")
        }
    }

    func socket(_ device: String) -> String { "\(directory)/\(device).sock" }

    func connect(_ device: String) throws -> Int32 {
        let path = socket(device)
        if let fd = try? endpoint(path, listenForClients: false) { return fd }
        let child = Process()
        child.executableURL = executable
        child.arguments = ["proxy", "_worker", device]
        child.standardInput = FileHandle.nullDevice
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        try child.run()
        let end = now() + 3
        repeat {
            usleep(5000)
            if let fd = try? endpoint(path, listenForClients: false) { return fd }
        } while now() < end
        throw Failure("Proxy worker failed to start")
    }

    func forward(_ args: [String]) throws -> Never {
        guard setenv("AXE_PROXY_FORWARDED", "1", 1) == 0 else { throw systemFailure("setenv") }
        let strings = ([axe.path] + args).map { strdup($0) } + [nil]
        _ = strings.withUnsafeBufferPointer { execv(axe.path, $0.baseAddress!) }
        throw systemFailure("exec AXe")
    }
}
