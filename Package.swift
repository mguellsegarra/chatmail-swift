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
        url: "https://github.com/mguellsegarra/chatmail-swift/releases/download/v0.1.3/CDeltaChat.xcframework.zip",
        checksum: "10531ebc56e3da97cba2caf4cc786cce6f0638a40561527c19ef26a3fcf6006e")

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
