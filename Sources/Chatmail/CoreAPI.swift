// The pin's deltachat-jsonrpc/src/api.rs defines positional arguments, including null optionals.
private struct NullResult: Decodable, Sendable {
    init(from decoder: Decoder) throws {
        guard try decoder.singleValueContainer().decodeNil() else { throw CoreError.invalidResponse }
    }
}

public extension CoreClient {
    func getAllAccountIds() async throws -> [Int] {
        try await request("get_all_account_ids", [], as: [Int].self)
    }

    func addAccount() async throws -> Int {
        try await request("add_account", [], as: Int.self)
    }

    func removeAccount(accountId: Int) async throws {
        _ = try await request("remove_account", [accountId], as: NullResult.self)
    }

    func selectAccount(accountId: Int) async throws {
        _ = try await request("select_account", [accountId], as: NullResult.self)
    }

    func getSelectedAccountId() async throws -> Int? {
        try await request("get_selected_account_id", [], as: Int?.self)
    }

    func getAccountInfo(accountId: Int) async throws -> AccountInfo {
        try await request("get_account_info", [accountId], as: AccountInfo.self)
    }

    func isConfigured(accountId: Int) async throws -> Bool {
        try await request("is_configured", [accountId], as: Bool.self)
    }

    func getConfig(accountId: Int, key: String) async throws -> String? {
        try await request("get_config", [accountId, key], as: String?.self)
    }

    func setConfig(accountId: Int, key: String, value: String?) async throws {
        _ = try await request("set_config", [accountId, key, value], as: NullResult.self)
    }

    func batchSetConfig(accountId: Int, config: [String: String?]) async throws {
        _ = try await request("batch_set_config", [accountId, config], as: NullResult.self)
    }

    func addTransportFromQR(accountId: Int, qr: String) async throws {
        _ = try await request("add_transport_from_qr", [accountId, qr], as: NullResult.self)
    }

    func addOrUpdateTransport(accountId: Int, param: TransportLogin) async throws {
        _ = try await request("add_or_update_transport", [accountId, param], as: NullResult.self)
    }

    /// Addresses of the profile's relays.
    func listTransports(accountId: Int) async throws -> [TransportAddress] {
        try await request("list_transports", [accountId], as: [TransportAddress].self)
    }

    /// Copies a profile from another device showing an "Add Second Device" QR. Start I/O afterwards.
    func getBackup(accountId: Int, qr: String) async throws {
        _ = try await request("get_backup", [accountId, qr], as: NullResult.self)
    }

    func checkQR(accountId: Int, qr: String) async throws -> QRResult {
        try await request("check_qr", [accountId, qr], as: QRResult.self)
    }

    func startIOForAllAccounts() async throws {
        _ = try await request("start_io_for_all_accounts", [], as: NullResult.self)
    }

    func stopIOForAllAccounts() async throws {
        _ = try await request("stop_io_for_all_accounts", [], as: NullResult.self)
    }

    func maybeNetwork() async throws {
        _ = try await request("maybe_network", [], as: NullResult.self)
    }

    func getChatlistEntries(accountId: Int, listFlags: Int? = nil, queryString: String? = nil, queryContactId: Int? = nil) async throws -> [Int] {
        try await request("get_chatlist_entries", [accountId, listFlags, queryString, queryContactId], as: [Int].self)
    }

    func getChatlistItemsByEntries(accountId: Int, entries: [Int]) async throws -> [Int: ChatListEntry] {
        try await request("get_chatlist_items_by_entries", [accountId, entries], as: [Int: ChatListEntry].self)
    }

    func getFullChatById(accountId: Int, chatId: Int) async throws -> ChatInfo {
        try await request("get_full_chat_by_id", [accountId, chatId], as: ChatInfo.self)
    }

    func getBasicChatInfo(accountId: Int, chatId: Int) async throws -> ChatInfo {
        try await request("get_basic_chat_info", [accountId, chatId], as: ChatInfo.self)
    }

    func getMessageIds(accountId: Int, chatId: Int, infoOnly: Bool = false, addDaymarker: Bool = false) async throws -> [Int] {
        try await request("get_message_ids", [accountId, chatId, infoOnly, addDaymarker], as: [Int].self)
    }

    func getMessages(accountId: Int, messageIds: [Int]) async throws -> [Int: MessageResult] {
        try await request("get_messages", [accountId, messageIds], as: [Int: MessageResult].self)
    }

    func getMessage(accountId: Int, messageId: Int) async throws -> ChatMessage {
        try await request("get_message", [accountId, messageId], as: ChatMessage.self)
    }

    func addDeviceMessage(accountId: Int, label: String, text: String?) async throws -> Int? {
        try await request("add_device_message", [accountId, label, text.map { ["text": $0] }], as: Int?.self)
    }

    func markseenMsgs(accountId: Int, messageIds: [Int]) async throws {
        _ = try await request("markseen_msgs", [accountId, messageIds], as: NullResult.self)
    }

    func marknoticedChat(accountId: Int, chatId: Int) async throws {
        _ = try await request("marknoticed_chat", [accountId, chatId], as: NullResult.self)
    }

    func getContact(accountId: Int, contactId: Int) async throws -> ContactInfo {
        try await request("get_contact", [accountId, contactId], as: ContactInfo.self)
    }

    func getFreshMsgCnt(accountId: Int, chatId: Int) async throws -> Int {
        try await request("get_fresh_msg_cnt", [accountId, chatId], as: Int.self)
    }

    func getConnectivity(accountId: Int) async throws -> Int {
        try await request("get_connectivity", [accountId], as: Int.self)
    }

    func createQRSVG(accountId: Int, text: String) async throws -> String {
        try await request("create_qr_svg", [accountId, text], as: String.self)
    }

    func getChatSecurejoinQRCode(accountId: Int, chatId: Int? = nil) async throws -> String {
        try await request("get_chat_securejoin_qr_code", [accountId, chatId], as: String.self)
    }

    func miscSendTextMessage(accountId: Int, chatId: Int, text: String) async throws -> Int {
        try await request("misc_send_text_message", [accountId, chatId, text], as: Int.self)
    }

    /// Returns whether streaming is on, so the caller knows if the point was kept.
    func setLocation(latitude: Double, longitude: Double, accuracy: Double) async throws -> Bool {
        try await request("set_location", [latitude, longitude, accuracy], as: Bool.self)
    }

    /// Timestamps are seconds; 0 for both returns everything.
    func getLocations(accountId: Int, chatId: Int?, contactId: Int?, from: Int64 = 0, to: Int64 = 0) async throws -> [Location] {
        try await request("get_locations", [accountId, chatId, contactId, from, to], as: [Location].self)
    }

    /// `seconds` 0 stops streaming in the chat.
    func sendLocationsToChat(accountId: Int, chatId: Int, seconds: Int) async throws {
        _ = try await request("send_locations_to_chat", [accountId, chatId, seconds], as: NullResult.self)
    }

    func isSendingLocations(accountId: Int) async throws -> Bool {
        try await request("is_sending_locations", [accountId], as: Bool.self)
    }

    func isSendingLocationsToChat(accountId: Int, chatId: Int) async throws -> Bool {
        try await request("is_sending_locations_to_chat", [accountId, chatId], as: Bool.self)
    }

    func stopSendingLocations() async throws {
        _ = try await request("stop_sending_locations", [], as: NullResult.self)
    }

    func sendMsg(accountId: Int, chatId: Int, data: MessageData) async throws -> Int {
        try await request("send_msg", [accountId, chatId, data], as: Int.self)
    }

    /// One emoji per call replaces the previous own reaction; an empty array removes it.
    func sendReaction(accountId: Int, messageId: Int, reaction: [String]) async throws -> Int {
        try await request("send_reaction", [accountId, messageId, reaction], as: Int.self)
    }

    func deleteMessages(accountId: Int, messageIds: [Int]) async throws {
        _ = try await request("delete_messages", [accountId, messageIds], as: NullResult.self)
    }

    func deleteMessagesForAll(accountId: Int, messageIds: [Int]) async throws {
        _ = try await request("delete_messages_for_all", [accountId, messageIds], as: NullResult.self)
    }

    func forwardMessages(accountId: Int, messageIds: [Int], chatId: Int) async throws {
        _ = try await request("forward_messages", [accountId, messageIds, chatId], as: NullResult.self)
    }

    func sendEditRequest(accountId: Int, messageId: Int, newText: String) async throws {
        _ = try await request("send_edit_request", [accountId, messageId, newText], as: NullResult.self)
    }

    func downloadFullMessage(accountId: Int, messageId: Int) async throws {
        _ = try await request("download_full_message", [accountId, messageId], as: NullResult.self)
    }

    func setDraft(accountId: Int, chatId: Int, text: String?, quotedMessageId: Int?) async throws {
        let none: String? = nil
        _ = try await request("misc_set_draft", [accountId, chatId, text, none, none, quotedMessageId, none],
                              as: NullResult.self)
    }

    func getDraft(accountId: Int, chatId: Int) async throws -> ChatMessage? {
        try await request("get_draft", [accountId, chatId], as: ChatMessage?.self)
    }
}
