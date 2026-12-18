// swift-tools-version: 6.2
import Foundation
import PackageDescription

// scripts/build-core.sh puts a local core in Vendor/; consumers download the released one.
let localCore = FileManager.default.fileExists(
    atPath: Context.packageDirectory + "/Vendor/CDeltaChat.xcframework")
let core: Target = localCore
    ? .binaryTarget(name: "CDeltaChat", path: "Vendor/CDeltaChat.xcframework")
    : .binaryTarget(
        name: "CDeltaChat",
        url: "https://github.com/mguellsegarra/chatmail-swift/releases/download/v0.1.4/CDeltaChat.xcframework.zip",
        checksum: "6c78940398c86c8926a99f70be84276b52a52fa96c066a7eda6ce3626698d6fa")

let package = Package(
    name: "chatmail-swift",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [.library(name: "Chatmail", targets: ["Chatmail"])],
    targets: [
        core,
        .target(name: "Chatmail", dependencies: ["CDeltaChat"], linkerSettings: [
            .linkedFramework("Security"),
            .linkedFramework("SystemConfiguration"),
            .linkedFramework("CoreFoundation"),
            .linkedLibrary("iconv"),
        ]),
        .testTarget(name: "ChatmailTests", dependencies: ["Chatmail"]),
    ]
)
