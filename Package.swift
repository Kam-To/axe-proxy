// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "axe-proxy",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "axe-proxy", targets: ["AxeProxy"])],
    targets: [
        .executableTarget(name: "AxeProxy"),
        .testTarget(name: "AxeProxyTests", dependencies: ["AxeProxy"]),
    ]
)
