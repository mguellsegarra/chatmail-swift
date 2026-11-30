# chatmail-swift

Swift client for [chatmail core](https://github.com/chatmail/core) (Delta Chat). It speaks the same JSON-RPC API as
`deltachat-rpc-server`, in-process through the core's C FFI (`dc_jsonrpc_*`), so it works on iOS, where apps
can't spawn processes, and on macOS.

iOS 26 or macOS 15 (arm64), Swift 6.2. Core v2.69.0 (`189c007`).

## Use

```swift
.package(url: "https://github.com/mguellsegarra/chatmail-swift", from: "0.1.0")
// target dependency: .product(name: "Chatmail", package: "chatmail-swift")
```

```swift
import Chatmail

let session = try CoreSession(directory: accountsURL)  // one per directory, lives until the process exits
session.events.start()
let id = try await session.client.addAccount()
```

`CoreSession` reuses the same session for a directory that is already open. `MockRPCClient` is for previews and tests.

## Core binary

The core is a Rust static library packaged as `CDeltaChat.xcframework` (iOS device, iOS simulator, macOS arm64).
Consumers download it from the GitHub release named in `Package.swift`. To build it locally:

    ./scripts/build-core.sh          # needs rustup with toolchain 1.91.1 and the three Apple targets

It writes `Vendor/CDeltaChat.xcframework`, which `Package.swift` prefers when present, and the release zip with
its checksum. Set `CARGO_TARGET_DIR` to keep the Rust cache elsewhere.

## Tests

    swift test                      # macOS, against a real offline core in a temp dir

## Release

1. `./scripts/build-core.sh --force`, note the checksum it prints.
2. Put the version and checksum in `Package.swift`, commit, tag `vX.Y.Z`, push.
3. `gh release create vX.Y.Z Vendor/CDeltaChat.xcframework.zip`

## Credits

Special thanks to [trufae](https://github.com/trufae) and [Parla](https://github.com/trufae/parla), the GTK
Delta Chat client this package follows: same JSON-RPC calls, same multi-relay model.

The engine underneath is [chatmail core](https://github.com/chatmail/core) by the chatmail and Delta Chat
contributors. This package only wraps it for Swift.

## License

GPL-3.0, see `LICENSE`. The bundled chatmail core is MPL-2.0.
