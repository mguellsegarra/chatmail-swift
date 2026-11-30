import Foundation

/// Read-only preview client for a single conversation.
public struct MockRPCClient: CoreClient {
    public init() {}

    public func request<R: Decodable & Sendable>(_ method: String, _ params: [any Encodable & Sendable],
                                                 as: R.Type) async throws -> R {
        let result: String
        switch method {
        case "get_all_account_ids": result = "[1]"
        case "get_selected_account_id": result = "1"
        case "get_account_info": result = ##"{"kind":"Configured","id":1,"displayName":"Sam","color":"#3085be"}"##
        case "is_configured": result = "true"
        case "get_chatlist_entries": result = "[10]"
        case "get_chatlist_items_by_entries":
            result = ##"""
                {"10": {
                    "kind": "ChatListItem", "id": 10, "name": "Laia", "color": "#876492",
                    "chatType": "Single", "lastUpdated": 1795953600000, "summaryText1": "",
                    "summaryText2": "See you tomorrow", "summaryStatus": 16, "freshMessageCounter": 0,
                    "isGroup": false, "isDeviceTalk": false, "isSelfTalk": false, "isArchived": false,
                    "isPinned": false, "isMuted": false, "isContactRequest": false, "lastMessageId": 42
                }}
                """##
        case "get_full_chat_by_id", "get_basic_chat_info":
            result = ##"""
                {
                    "id": 10, "name": "Laia", "color": "#876492", "chatType": "Single",
                    "archived": false, "pinned": false, "isMuted": false, "isSelfTalk": false,
                    "isDeviceChat": false, "isContactRequest": false, "freshMessageCounter": 0,
                    "contactIds": [12], "canSend": true
                }
                """##
        case "get_message_ids": result = "[42]"
        case "get_messages": result = "{\"42\":" + Self.message + "}"
        case "get_message": result = Self.message
        case "get_contact": result = Self.contact
        case "get_fresh_msg_cnt", "get_connectivity": result = "0"
        case "get_next_event_batch": result = "[]"
        case "get_config", "maybe_network", "start_io_for_all_accounts", "stop_io_for_all_accounts",
             "marknoticed_chat", "markseen_msgs": result = "null"
        default: throw CoreError.rpc(code: -32601, message: "No preview fixture for " + method)
        }
        return try JSONDecoder().decode(R.self, from: Data(result.utf8))
    }

    private static let contact = ##"{"id":12,"displayName":"Laia","address":"laia@example.org","color":"#876492"}"##
    private static let message = ##"""
        {
            "kind": "message", "id": 42, "chatId": 10, "fromId": 12, "text": "See you tomorrow",
            "state": 16, "timestamp": 1795953600, "sortTimestamp": 1795953600, "receivedTimestamp": 1795953600,
            "sender": \##(contact), "viewType": "Text", "dimensionsWidth": 0, "dimensionsHeight": 0,
            "isInfo": false, "systemMessageType": "Unknown"
        }
        """##
}
