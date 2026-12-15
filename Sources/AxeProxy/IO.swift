import Darwin
import Foundation

func now() -> Double { ProcessInfo.processInfo.systemUptime }

func systemFailure(_ operation: String) -> Failure {
    Failure("\(operation): \(String(cString: strerror(errno)))")
}

func ready(_ fd: Int32, _ event: Int32, until deadline: Double) throws -> Bool {
    var item = pollfd(fd: fd, events: Int16(event), revents: 0)
    while true {
        let remaining = deadline - now()
        guard remaining > 0 else { return false }
        let result = poll(&item, 1, Int32(ceil(remaining * 1000)))
        if result >= 0 { return result > 0 }
        if errno != EINTR { throw systemFailure("poll") }
    }
}

func sendLine(_ data: Data, to fd: Int32, timeout: Double = 5) throws {
    let end = now() + timeout
    try (data + Data([10])).withUnsafeBytes { bytes in
        var pos = 0
        while pos < bytes.count {
            guard try ready(fd, POLLOUT, until: end) else { throw Failure("Write timeout") }
            let n = write(fd, bytes.baseAddress!.advanced(by: pos), min(4096, bytes.count - pos))
            if n < 0 && (errno == EINTR || errno == EAGAIN) { continue }
            guard n > 0 else { throw systemFailure("write") }
            pos += n
        }
    }
}

// One request at a time. Unsolicited extra lines would desynchronize the next command.
func receiveLine(from fd: Int32, timeout: Double, limit: Int = 24 << 20) throws -> Data {
    let end = now() + timeout
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 16384)
    while true {
        guard try ready(fd, POLLIN, until: end) else { throw Failure("Read timeout") }
        let n = read(fd, &buffer, buffer.count)
        if n < 0 && (errno == EINTR || errno == EAGAIN) { continue }
        guard n > 0 else { throw Failure("Connection closed before reply") }
        guard data.count + n <= limit else { throw Failure("Message too large") }
        data.append(contentsOf: buffer.prefix(n))
        if let i = buffer.prefix(n).firstIndex(of: 10) {
            guard i == n - 1 else { throw Failure("Extra lines in reply") }
            data.removeLast()
            return data
        }
    }
}

func configure(_ fd: Int32) throws {
    guard fcntl(fd, F_SETFD, FD_CLOEXEC) != -1,
          fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK) != -1 else {
        throw systemFailure("fcntl")
    }
}

func checkPeer(_ fd: Int32) throws {
    var uid: uid_t = 0
    var gid: gid_t = 0
    guard getpeereid(fd, &uid, &gid) == 0, uid == getuid() else {
        throw Failure("Peer user mismatch")
    }
    try configure(fd)
}

// The client sends exactly one line and keeps the socket open for the reply.
// At dispatch, EOF means it has cancelled while queued. Extra input is invalid.
func clientIsWaiting(_ fd: Int32) -> Bool {
    var byte: UInt8 = 0
    while recv(fd, &byte, 1, MSG_PEEK | MSG_DONTWAIT) < 0 {
        if errno != EINTR { return errno == EAGAIN || errno == EWOULDBLOCK }
    }
    return false
}

func endpoint(_ path: String, listenForClients: Bool) throws -> Int32 {
    var addr = sockaddr_un()
    let bytes = Array(path.utf8) + [UInt8(0)]
    guard bytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else {
        throw Failure("Socket path too long")
    }
    addr.sun_family = sa_family_t(AF_UNIX)
    addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: bytes) }
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { throw systemFailure("socket") }
    do {
        let size = socklen_t(addr.sun_len)
        try withUnsafePointer(to: &addr) { ptr in
            try ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                if listenForClients {
                    guard bind(fd, sa, size) == 0, listen(fd, 64) == 0 else { throw systemFailure("listen") }
                    try configure(fd)
                } else {
                    guard connect(fd, sa, size) == 0 else { throw systemFailure("connect") }
                    try checkPeer(fd)
                }
            }
        }
        return fd
    } catch {
        close(fd)
        throw error
    }
}
