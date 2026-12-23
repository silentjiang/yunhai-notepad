// swift-tools-version:5.9
import PackageDescription

var targets: [Target] = [
    .target(name: "NotepadCore"),
    .testTarget(name: "NotepadCoreTests", dependencies: ["NotepadCore"]),
]
#if os(macOS)
targets.append(.executableTarget(name: "YunHaiNote", dependencies: ["NotepadCore"], path: "Sources/App"))
#endif

let package = Package(name: "YunHaiNote", platforms: [.macOS(.v14), .iOS(.v17)], targets: targets)
