import CDeltaChat
import Foundation
import Synchronization

public struct CoreSession: Sendable {
    public let client: RPCClient
    public let events: EventDispatcher
    private let manager: ProcessHandle

    // Core skips its inventory lock on iOS. Share the same writer and event reader
    // for every caller opening this directory until the process exits.
    private static let sessions = Mutex<[String: CoreSession]>([:])

    /// Opens (or reuses) the accounts manager stored in `directory`.
    public init(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.standardizedFileURL.resolvingSymlinksInPath().path
        self = try Self.sessions.withLock { sessions in
            if let existing = sessions[path] { return existing }
            guard let manager = dc_accounts_new(path, 1) else { throw CoreError.openAccounts }
            guard let handle = dc_jsonrpc_init(manager) else {
                dc_accounts_unref(manager)
                throw CoreError.openRPC
            }
            let session = CoreSession(
                client: RPCClient(handle: ProcessHandle(pointer: handle)), manager: ProcessHandle(pointer: manager))
            sessions[path] = session
            return session
        }
    }

    private init(client: RPCClient, manager: ProcessHandle) {
        self.client = client
        self.events = EventDispatcher(client: client)
        self.manager = manager
    }

    /// Hands the push token to every profile; JSON-RPC has no call for it.
    /// The core encrypts it for the notification server and stores it on each relay that supports push.
    public func setPushDeviceToken(_ token: String) {
        dc_accounts_set_push_device_token(manager.pointer, token)
    }
}

// The C API supports concurrent requests and one blocking reader. Both the
// accounts manager and JSON-RPC handle stay alive for the lifetime of the process.
struct ProcessHandle: @unchecked Sendable {
    let pointer: OpaquePointer
}
