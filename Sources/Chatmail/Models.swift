import Foundation

public struct AccountInfo: Identifiable, Codable, Sendable {
    public let id: Int
    public let kind: String
    public let displayName: String?
    public let profileImage: String?
    public let color: String?
}

public struct ChatListItem: Identifiable, Codable, Sendable {
    public let id: Int
    public let name: String
    public let avatarPath: String?
    public let color: String
    public let chatType: String
    /// Unix milliseconds. Message timestamps are in seconds.
    public let lastUpdated: Int64?
    public let summaryText1: String
    public let summaryText2: String
    public let summaryStatus: Int
    public let freshMessageCounter: Int
    public let isGroup: Bool
    public let isDeviceTalk: Bool
    public let isSelfTalk: Bool
    public let isArchived: Bool
    public let isPinned: Bool
    public let isMuted: Bool
    public let isContactRequest: Bool
    public let lastMessageId: Int?
}

public struct ChatInfo: Identifiable, Codable, Sendable {
    public let id: Int
    public let name: String
    public let profileImage: String?
    public let chatType: String
    public let color: String
    public let archived: Bool
    public let pinned: Bool
    public let isMuted: Bool
    public let isSelfTalk: Bool
    public let isDeviceChat: Bool
    public let isContactRequest: Bool
    // Only present in the full chat response.
    public let freshMessageCounter: Int?
    public let contactIds: [Int]?
    public let canSend: Bool?
}

public struct ContactInfo: Identifiable, Codable, Sendable, Equatable {
    public let id: Int
    public let displayName: String
    public let address: String
    public let color: String
    public let profileImage: String?
}

public struct ChatMessage: Identifiable, Codable, Sendable, Equatable {
    public let id: Int
    public let chatId: Int
    public let fromId: Int
    public let text: String
    public let state: Int
    public let timestamp: Int64
    public let sortTimestamp: Int64
    public let receivedTimestamp: Int64
    public let sender: ContactInfo
    public let overrideSenderName: String?
    public let viewType: String
    public let file: String?
    public let fileName: String?
    public let fileMime: String?
    public let dimensionsWidth: Int
    public let dimensionsHeight: Int
    public let quote: MessageQuote?
    public let reactions: MessageReactions?
    public let isInfo: Bool
    public let systemMessageType: String
    // Optional so older fixtures still decode.
    public let parentId: Int?
    public let isEdited: Bool?
    public let isForwarded: Bool?
    /// Milliseconds, for voice, audio and video.
    public let duration: Int?
    public let fileBytes: Int64?
    /// "Done", "Available", "Failure", "Undecipherable", "InProgress".
    public let downloadState: String?
    public let error: String?
    /// True when core bound a point of interest to the message (see `getLocations`).
    public let hasLocation: Bool?
    public var isOutgoing: Bool { fromId == 1 } // DC_CONTACT_ID_SELF
}

public struct MessageQuote: Codable, Sendable, Equatable {
    public let kind: String
    public let text: String
    public let messageId: Int?
    public let chatId: Int?
    public let authorDisplayName: String?
    public let authorDisplayColor: String?
    public let overrideSenderName: String?
    public let image: String?
}

public struct MessageReactions: Codable, Sendable, Equatable {
    public let reactions: [Reaction]
    public struct Reaction: Codable, Sendable, Equatable {
        public let emoji: String
        public let count: Int
        public let isFromSelf: Bool
    }
}

/// The address part of a relay transport, enough for display.
public struct TransportAddress: Decodable, Sendable {
    public let addr: String
}

public struct TransportLogin: Codable, Sendable {
    public let addr: String
    public let password: String
    public var imapServer: String?
    public var imapUser: String?
    public var imapPort: UInt16?
    public var imapSecurity: SocketSecurity?
    public var imapFolder: String?
    public var smtpServer: String?
    public var smtpUser: String?
    public var smtpPassword: String?
    public var smtpPort: UInt16?
    public var smtpSecurity: SocketSecurity?
    public var certificateChecks: CertificateChecks?

    public enum SocketSecurity: String, Codable, Sendable { case automatic, ssl, starttls, plain }
    public enum CertificateChecks: String, Codable, Sendable { case automatic, strict, acceptInvalidCertificates }

    public init(addr: String, password: String) {
        self.addr = addr
        self.password = password
    }
}

public struct QRResult: Codable, Sendable {
    public let kind: String
    public let domain: String?
    public let address: String?
    public let text: String?
    public let url: String?
    public let contactId: Int?

    // QrObject applies camelCase to variant names only.
    enum CodingKeys: String, CodingKey {
        case kind, domain, address, text, url
        case contactId = "contact_id"
    }
}

private enum FetchKeys: CodingKey { case kind, error, freshMessageCounter }

public enum ChatListEntry: Decodable, Sendable {
    case chat(ChatListItem)
    case archiveLink(Int)
    case error(String)

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: FetchKeys.self)
        switch try fields.decode(String.self, forKey: .kind) {
        case "ChatListItem": self = try .chat(ChatListItem(from: decoder))
        case "ArchiveLink": self = try .archiveLink(fields.decode(Int.self, forKey: .freshMessageCounter))
        case "Error": self = try .error(fields.decode(String.self, forKey: .error))
        default: throw CoreError.invalidResponse
        }
    }
}

public enum MessageResult: Decodable, Sendable {
    case message(ChatMessage)
    case error(String)

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: FetchKeys.self)
        switch try fields.decode(String.self, forKey: .kind) {
        case "message": self = try .message(ChatMessage(from: decoder))
        case "loadingError": self = try .error(fields.decode(String.self, forKey: .error))
        default: throw CoreError.invalidResponse
        }
    }
}

/// Fields of core's `MessageData` for `send_msg`. viewtype: "Text", "Image", "Gif", "Sticker", "Audio", "Voice",
/// "Video", "File". Nil fields encode as null.
public struct MessageData: Encodable, Sendable {
    public var text: String?
    public var viewtype: String?
    public var file: String?
    public var filename: String?
    public var quotedMessageId: Int?
    /// `[latitude, longitude]`: binds a point of interest to the message.
    public var location: [Double]?

    public init(text: String? = nil, viewtype: String? = nil, file: String? = nil, filename: String? = nil,
                quotedMessageId: Int? = nil, location: [Double]? = nil) {
        self.location = location
        self.text = text
        self.viewtype = viewtype
        self.file = file
        self.filename = filename
        self.quotedMessageId = quotedMessageId
    }
}


/// A point reported by a contact: part of a streaming session, or `isIndependent` when bound to a single message.
public struct Location: Codable, Sendable, Equatable, Identifiable {
    public let locationId: Int
    public let isIndependent: Bool
    public let latitude: Double
    public let longitude: Double
    public let accuracy: Double
    /// Seconds since 1970.
    public let timestamp: Int64
    public let contactId: Int
    public let msgId: Int
    public let chatId: Int
    public let marker: String?
    public var id: Int { locationId }
}
