import Foundation

public struct CoreEvent: Decodable, Sendable {
    public enum Kind: Equatable, Sendable {
        case msgsChanged, incomingMsg, incomingMsgBunch, msgsNoticed, msgDelivered, msgRead, msgFailed
        case reactionsChanged, chatModified, chatlistChanged, chatlistItemChanged
        case accountsChanged, accountsItemChanged, connectivityChanged
        /// Core's own log lines; the text is in `message` and can hold addresses, names or message text.
        case info, warning, error
        /// Refresh the inventory and visible views for every account (contextId is zero).
        case overflow
        case unknown(String)
    }

    public let contextId: Int
    public let kind: Kind
    public let chatId: Int?
    public let msgId: Int?
    public let skipped: UInt64?
    /// Log text of `.info`, `.warning` and `.error`.
    public let message: String?

    private enum Envelope: CodingKey { case event, contextId }
    private enum Payload: CodingKey { case kind, chatId, msgId, n, msg }

    public init(from decoder: Decoder) throws {
        let envelope = try decoder.container(keyedBy: Envelope.self)
        contextId = try envelope.decode(Int.self, forKey: .contextId)
        let payload = try envelope.nestedContainer(keyedBy: Payload.self, forKey: .event)
        let name = try payload.decode(String.self, forKey: .kind)
        switch name {
        case "MsgsChanged": kind = .msgsChanged
        case "IncomingMsg": kind = .incomingMsg
        case "IncomingMsgBunch": kind = .incomingMsgBunch
        case "MsgsNoticed": kind = .msgsNoticed
        case "MsgDelivered": kind = .msgDelivered
        case "MsgRead": kind = .msgRead
        case "MsgFailed": kind = .msgFailed
        case "ReactionsChanged": kind = .reactionsChanged
        case "ChatModified": kind = .chatModified
        case "ChatlistChanged": kind = .chatlistChanged
        case "ChatlistItemChanged": kind = .chatlistItemChanged
        case "AccountsChanged": kind = .accountsChanged
        case "AccountsItemChanged": kind = .accountsItemChanged
        case "ConnectivityChanged": kind = .connectivityChanged
        case "EventChannelOverflow": kind = .overflow
        case "Info": kind = .info
        case "Warning": kind = .warning
        case "Error": kind = .error
        default: kind = .unknown(name)
        }
        switch kind {
        case .msgsChanged, .incomingMsg, .msgDelivered, .msgFailed, .msgRead, .reactionsChanged:
            chatId = try payload.decode(Int.self, forKey: .chatId)
            msgId = try payload.decode(Int.self, forKey: .msgId)
        case .chatModified, .msgsNoticed:
            chatId = try payload.decode(Int.self, forKey: .chatId)
            msgId = nil
        case .chatlistItemChanged:
            chatId = try payload.decodeIfPresent(Int.self, forKey: .chatId)
            msgId = nil
        default:
            chatId = nil
            msgId = nil
        }
        skipped = kind == .overflow ? try payload.decode(UInt64.self, forKey: .n) : nil
        message = [.info, .warning, .error].contains(kind) ? try payload.decodeIfPresent(String.self, forKey: .msg) : nil
    }
}

struct EventBatch: Decodable, Sendable {
    let events: [CoreEvent]
    let isClosed: Bool

    init(from decoder: Decoder) throws {
        var elements = try decoder.unkeyedContainer()
        isClosed = elements.isAtEnd
        var valid: [CoreEvent] = []
        while !elements.isAtEnd {
            let element = try elements.superDecoder()
            if let event = try? CoreEvent(from: element) { valid.append(event) }
        }
        events = valid
    }
}

@MainActor
public final class EventDispatcher {
    private let client: any CoreClient
    private var handlers: [UUID: @MainActor (CoreEvent) -> Void] = [:]
    private var started = false
    public private(set) var failure: (any Error)?

    nonisolated public init(client: any CoreClient) { self.client = client }

    @discardableResult
    public func register(_ handler: @escaping @MainActor (CoreEvent) -> Void) -> UUID {
        let id = UUID()
        handlers[id] = handler
        return id
    }

    public func unregister(_ id: UUID) { handlers.removeValue(forKey: id) }

    public func start() {
        guard !started else { return }
        started = true
        Task {
            do {
                while true {
                    let batch = try await client.request("get_next_event_batch", [], as: EventBatch.self)
                    if batch.isClosed { return }
                    for event in batch.events {
                        for handler in handlers.values { handler(event) }
                    }
                }
            } catch {
                failure = error
            }
        }
    }
}
