import Testing
import Foundation
@testable import AxeProxy

private let id = "ABCD1234-1234-4ABC-ABCD-123456789ABC"

@Test func quotesWithoutChangingTokens() throws {
    let route = try #require(Route(["type", "--udid=\(id.lowercased())", "--", "it's #1 \\ path", ""]))
    #expect(route.device == id)
    #expect(route.line == #"'type' '--' 'it'\''s #1 \ path' ''"#)
}

@Test func forwardsUnsafeOrUnsupportedForms() {
    for args in [
        ["tap"], ["--version"], ["tap", "--udid", "booted"],
        ["tap", "--udid", id, "--udid", id],
        ["type", "--udid", id, "text\ntap -x 1"],
        ["type", "--udid", id, "--stdin"],
        ["type", "--file=relative.txt", "--udid", id],
        ["tap", "--device-set", "/other", "--udid", id],
        ["type", "--", "--udid", id], ["batch", "--udid", id],
        ["record-video", "--output", "movie.mp4", "--udid", id],
        ["tap", "--output", "photo.png", "--udid", id],
        ["screenshot", "--udid", id, "--verbose"],
        ["screenshot", "--udid", id, "--device-set", "/other"],
        ["screenshot", "--udid", id, "--output"],
        ["screenshot", "--udid", id, "--output="],
        ["screenshot", "--udid", id, "--output", "a", "--output=b"],
        ["screenshot", "--udid", id, "--output", "file\ntap -x 1"],
        ["screenshot", "--udid", id, "--screen-id", "1"],
        ["screenshot", "--udid", id, "--", "--output", "file"],
        ["tap", "--help", "--udid", id],
    ] {
        #expect(Route(args) == nil)
    }
}

@Test func unwrapsTreeForMCP() throws {
    let route = try #require(Route(["describe-ui","--udid",id]))
    let data = Data(#"{"command":"describe-ui","didError":false,"data":{"result":[{"AXLabel":"站台"}]}}"#.utf8)
    let reply = try route.render(data)
    let rows = try JSONDecoder().decode([[String:String]].self, from: reply.body)
    #expect(rows.first?["AXLabel"] == "站台")
    #expect(reply.code == 0)
}

@Test func preservesEnvelope() throws {
    let route = try #require(Route(["--output","json","tap","--udid",id]))
    let raw = Data(#"{"didError":true,"command":"tap","error":{"message":"unavailable"}}"#.utf8)
    let response = try route.render(raw)
    #expect(response.code != 0)
    #expect(response.body == raw)
    #expect(!response.stderr)
    let agent = try #require(Route(["describe-ui","--agent","--udid",id]))
    let capture = Data(#"{"didError":false,"schema":"axe.output.agent-result","data":{"capture":{}}}"#.utf8)
    #expect(try agent.render(capture).body == capture)
}

@Test func preservesTextAndFailsClosed() throws {
    let route = try #require(Route(["tap","--udid",id]))
    let ok = Data(#"{"command":"tap","didError":false,"data":{"messages":["done"]}}"#.utf8)
    #expect(try route.render(ok).body == Data("done\n".utf8))
    let error = Data(#"{"command":"tap","didError":true,"error":{"message":"No match"}}"#.utf8)
    let reply = try route.render(error)
    #expect(reply.stderr && !reply.passthrough && reply.code != 0)
    #expect(reply.body == Data("No match\n".utf8))
    #expect(throws: Failure.self) {
        try route.render(Data(#"{"command":"swipe","didError":false}"#.utf8))
    }
}

@Test func errorArgumentsAndEmptyTokens() throws {
    let route = try #require(Route(["tap", "--udid", id, "--label", ""]))
    #expect(route.line == "'tap' '--label' ''")
    let invalid = Data(#"{"command":"tap","didError":true,"error":{"code":"invalidArguments","message":"bad flag"}}"#.utf8)
    #expect(try route.render(invalid).code == 64)
    #expect(Route(["--output=text", "describe-ui", "--udid", id]) == nil)
}

@Test func handlesLargeTrees() throws {
    let route = try #require(Route(["describe-ui", "--udid", id]))
    let label = String(repeating: "test", count: 50_000)
    let result = [["AXLabel": label]]
    let raw = try JSONSerialization.data(withJSONObject: [
        "command": "describe-ui", "didError": false, "data": ["result": result]
    ])
    let response = try route.render(raw)
    #expect(try JSONDecoder().decode([[String:String]].self, from: response.body) == result)
}

@Test func resolvesScreenshotInCallingDirectory() throws {
    let args = ["screenshot", "--udid", id]
    let automatic = try #require(Route(args, directory: "/caller"))
    #expect(automatic.line == "'screenshot' '--output' '/caller'")
    let relative = try #require(Route(args + ["--output=it's here/../test.png"], directory: "/caller"))
    #expect(relative.line == #"'screenshot' '--output' '/caller/it'\''s here/../test.png'"#)
    for route in [automatic, relative] {
        let worker = try #require(Route(route.workerArgs, directory: "/worker"))
        #expect(worker.line == route.line)
    }
    #expect(Route(args, directory: "/line\nbreak") == nil)
}

@Test func rendersScreenshotPathAndDiagnostic() throws {
    let args = ["screenshot", "--udid", id, "--output", "/tmp/图片.png"]
    let route = try #require(Route(args))
    #expect(route.line == "'screenshot' '--output' '/tmp/图片.png'")
    let raw = Data(#"{"command":"screenshot","didError":false,"data":{"result":{"path":"/tmp/图片.png","pixelWidth":1179,"pixelHeight":2556}}}"#.utf8)
    let reply = try route.render(raw)
    #expect(reply.body == Data("/tmp/图片.png\n".utf8))
    #expect(!reply.stderr && reply.diagnostic == "Screenshot saved to /tmp/图片.png\n")
    let selected = try #require(Route(args + ["--screen-id=1", "--screen-uuid", id]))
    #expect(try selected.render(raw).diagnostic == nil)
    let json = try #require(Route(["--output=json"] + args))
    let worker = try #require(Route(json.workerArgs))
    #expect(try worker.render(raw).body == raw)
    #expect(try worker.render(raw).diagnostic == nil)
    #expect(throws: Failure.self) {
        try route.render(Data(#"{"command":"screenshot","didError":false,"data":{"result":{}}}"#.utf8))
    }
    let error = try route.render(Data(#"{"command":"screenshot","didError":true,"error":{"message":"Failed"}}"#.utf8))
    #expect(error.code != 0 && error.stderr && error.diagnostic == nil)
}
