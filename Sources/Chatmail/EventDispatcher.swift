import Foundation

public struct CoreEvent: Decodable, Sendable {
    public enum Kind: Equatable, Sendable {
        case msgsChanged, incomingMsg, incomingMsgBunch, incomingWebxdcNotify, msgsNoticed, msgDelivered, msgRead, msgFailed
        case webxdcRealtimeData, webxdcRealtimeAdvertisementReceived
        case reactionsChanged, locationChanged, chatModified, chatlistChanged, chatlistItemChanged
        case accountsChanged, accountsItemChanged, connectivityChanged
        /// Backup export, import or transfer; `progress` runs from 1 to 1000, and 0 means it failed.
        case imexProgress
        /// Calls; `callInfo` holds the peer's SDP for `.incomingCall` and `.outgoingCallAccepted`.
        case incomingCall, incomingCallAccepted, outgoingCallAccepted, callEnded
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
    /// Permille of `.imexProgress`.
    public let progress: Int?
    /// Log text of `.info`, `.warning` and `.error`.
    public let message: String?
    /// Notification text of `.incomingWebxdcNotify`.
    public let text: String?
    /// Optional target link of `.incomingWebxdcNotify`.
    public let href: String?
    /// Raw bytes of `.webxdcRealtimeData`.
    public let realtimeData: Data?
    /// `place_call_info` of `.incomingCall`, `accept_call_info` of `.outgoingCallAccepted`.
    public let callInfo: String?
    /// `hasVideo` of `.incomingCall`.
    public let hasVideo: Bool?
    /// `fromThisDevice` of `.incomingCallAccepted`.
    public let fromThisDevice: Bool?

    private enum Envelope: CodingKey { case event, contextId }
    private enum Payload: CodingKey { case kind, chatId, msgId, n, msg, progress, text, href, data }
    /// Core writes the call events' fields in snake_case, unlike the others.
    private enum CallPayload: String, CodingKey {
        case chatId = "chat_id", msgId = "msg_id", placeCallInfo = "place_call_info", acceptCallInfo = "accept_call_info"
        case hasVideo = "has_video", fromThisDevice = "from_this_device"
    }

    public init(from decoder: Decoder) throws {
        let envelope = try decoder.container(keyedBy: Envelope.self)
        contextId = try envelope.decode(Int.self, forKey: .contextId)
        let payload = try envelope.nestedContainer(keyedBy: Payload.self, forKey: .event)
        let name = try payload.decode(String.self, forKey: .kind)
        switch name {
        case "MsgsChanged": kind = .msgsChanged
        case "IncomingMsg": kind = .incomingMsg
        case "IncomingMsgBunch": kind = .incomingMsgBunch
        case "IncomingWebxdcNotify": kind = .incomingWebxdcNotify
        case "WebxdcRealtimeData": kind = .webxdcRealtimeData
        case "WebxdcRealtimeAdvertisementReceived": kind = .webxdcRealtimeAdvertisementReceived
        case "MsgsNoticed": kind = .msgsNoticed
        case "MsgDelivered": kind = .msgDelivered
        case "MsgRead": kind = .msgRead
        case "MsgFailed": kind = .msgFailed
        case "ReactionsChanged": kind = .reactionsChanged
        case "LocationChanged": kind = .locationChanged
        case "ChatModified": kind = .chatModified
        case "ChatlistChanged": kind = .chatlistChanged
        case "ChatlistItemChanged": kind = .chatlistItemChanged
        case "AccountsChanged": kind = .accountsChanged
        case "AccountsItemChanged": kind = .accountsItemChanged
        case "ConnectivityChanged": kind = .connectivityChanged
        case "ImexProgress": kind = .imexProgress
        case "EventChannelOverflow": kind = .overflow
        case "IncomingCall": kind = .incomingCall
        case "IncomingCallAccepted": kind = .incomingCallAccepted
        case "OutgoingCallAccepted": kind = .outgoingCallAccepted
        case "CallEnded": kind = .callEnded
        case "Info": kind = .info
        case "Warning": kind = .warning
        case "Error": kind = .error
        default: kind = .unknown(name)
        }
        switch kind {
        case .incomingCall, .incomingCallAccepted, .outgoingCallAccepted, .callEnded:
            let call = try envelope.nestedContainer(keyedBy: CallPayload.self, forKey: .event)
            chatId = try call.decode(Int.self, forKey: .chatId)
            msgId = try call.decode(Int.self, forKey: .msgId)
        case .msgsChanged, .incomingMsg, .incomingWebxdcNotify, .msgDelivered, .msgFailed, .msgRead, .reactionsChanged:
            chatId = try payload.decode(Int.self, forKey: .chatId)
            msgId = try payload.decode(Int.self, forKey: .msgId)
        case .chatModified, .msgsNoticed:
            chatId = try payload.decode(Int.self, forKey: .chatId)
            msgId = nil
        case .chatlistItemChanged:
            chatId = try payload.decodeIfPresent(Int.self, forKey: .chatId)
            msgId = nil
        case .webxdcRealtimeData, .webxdcRealtimeAdvertisementReceived:
            chatId = nil
            msgId = try payload.decode(Int.self, forKey: .msgId)
        default:
            chatId = nil
            msgId = nil
        }
        skipped = kind == .overflow ? try payload.decode(UInt64.self, forKey: .n) : nil
        progress = kind == .imexProgress ? try payload.decode(Int.self, forKey: .progress) : nil
        message = [.info, .warning, .error].contains(kind) ? try payload.decodeIfPresent(String.self, forKey: .msg) : nil
        text = kind == .incomingWebxdcNotify ? try payload.decodeIfPresent(String.self, forKey: .text) : nil
        href = kind == .incomingWebxdcNotify ? try payload.decodeIfPresent(String.self, forKey: .href) : nil
        realtimeData =
            kind == .webxdcRealtimeData
            ? Data(try payload.decode([UInt8].self, forKey: .data))
            : nil
        let call = try envelope.nestedContainer(keyedBy: CallPayload.self, forKey: .event)
        callInfo =
            switch kind {
            case .incomingCall: try call.decode(String.self, forKey: .placeCallInfo)
            case .outgoingCallAccepted: try call.decode(String.self, forKey: .acceptCallInfo)
            default: nil
            }
        hasVideo = kind == .incomingCall ? try call.decode(Bool.self, forKey: .hasVideo) : nil
        fromThisDevice = kind == .incomingCallAccepted ? try call.decode(Bool.self, forKey: .fromThisDevice) : nil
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
