import Darwin
import Testing
@testable import AxeProxy

@Test func detectsClientCancellationBeforeDispatch() throws {
    var pair = [Int32](repeating: -1, count: 2)
    try #require(socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0)
    defer {
        close(pair[0])
        close(pair[1])
    }
    #expect(clientIsWaiting(pair[0]))
    try #require(shutdown(pair[1], SHUT_RDWR) == 0)
    #expect(!clientIsWaiting(pair[0]))
}

@Test func rejectsExtraClientDataBeforeDispatch() throws {
    var pair = [Int32](repeating: -1, count: 2)
    try #require(socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0)
    defer {
        close(pair[0])
        close(pair[1])
    }
    var byte: UInt8 = 10
    try #require(write(pair[1], &byte, 1) == 1)
    #expect(!clientIsWaiting(pair[0]))
}
