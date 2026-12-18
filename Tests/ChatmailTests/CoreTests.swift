import Foundation
import Testing
@testable import Chatmail

private func openTemporarySession() throws -> CoreSession {
    let path = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    return try CoreSession(directory: path)
}

private func waitUntil(_ condition: @Sendable () async throws -> Bool) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now + .seconds(10)
    while try await !condition() {
        guard clock.now < deadline else { throw TestFailure.timeout }
        try await Task.sleep(for: .milliseconds(10))
    }
}

private enum TestFailure: Error { case timeout }

@MainActor
@Test func offlineAccountsAndDeviceMessage() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let session = try CoreSession(directory: directory)
    let reopened = try CoreSession(directory: URL(filePath: directory.path, directoryHint: .isDirectory))
    #expect(reopened.client === session.client)
    #expect(reopened.events === session.events)
    let client = session.client
    let first = try await client.addAccount()
    let other = try await client.addAccount()
    try await client.selectAccount(accountId: first)
    #expect(try await client.getSelectedAccountId() == first)
    #expect(try await client.getAllAccountIds() == [first, other])
    #expect(try await !client.isConfigured(accountId: first))
    #expect(try await client.getAccountInfo(accountId: other).kind == "Unconfigured")

    var changes: [CoreEvent] = []
    let token = session.events.register { event in
        if event.contextId == first && [.msgsChanged, .incomingMsg].contains(event.kind) {
            changes.append(event)
        }
    }
    defer { session.events.unregister(token) }
    session.events.start()
    session.events.start()
    let label = UUID().uuidString
    let text = "Offline " + label.prefix(8)
    let id = try #require(await client.addDeviceMessage(accountId: first, label: label, text: text))
    let message = try await client.getMessage(accountId: first, messageId: id)
    let clock = ContinuousClock()
    let deadline = clock.now + .seconds(10)
    while !changes.contains(where: { $0.msgId == id && $0.chatId == message.chatId }) {
        guard clock.now < deadline else { throw TestFailure.timeout }
        try await Task.sleep(for: .milliseconds(10))
    }
    let ids = try await client.getMessageIds(accountId: first, chatId: message.chatId)
    #expect(ids.contains(id))
    let messages = try await client.getMessages(accountId: first, messageIds: [id, 999999])
    guard case .message(let loaded) = messages[id] else {
        Issue.record("Missing device message"); return
    }
    #expect(loaded.text == text)
    #expect(!loaded.isOutgoing)
    guard case .error = messages[999999] else { Issue.record("Expected per-message error"); return }
    let chats = try await client.getChatlistEntries(accountId: first)
    #expect(chats.contains(message.chatId))
    let items = try await client.getChatlistItemsByEntries(accountId: first, entries: chats)
    guard case .chat(let row) = items[message.chatId] else { Issue.record("Missing device chat"); return }
    #expect(row.isDeviceTalk && row.summaryText2 == text)
    #expect(try await client.getFullChatById(accountId: first, chatId: message.chatId).isDeviceChat)
    #expect(try await client.getBasicChatInfo(accountId: first, chatId: message.chatId).isDeviceChat)
    #expect(try await client.getChatlistEntries(accountId: other).isEmpty)
    #expect(try await client.getContact(accountId: first, contactId: loaded.fromId).id == loaded.fromId)
    try await client.markseenMsgs(accountId: first, messageIds: [id])
    try await client.marknoticedChat(accountId: first, chatId: loaded.chatId)
    #expect(try await client.getFreshMsgCnt(accountId: first, chatId: loaded.chatId) == 0)
    try await client.removeAccount(accountId: other)
    #expect(try await client.getAllAccountIds() == [first])
}

@Test func concurrentRequestsAndCancelledPoll() async throws {
    let client = try openTemporarySession().client
    let originalAccount = try await client.addAccount()
    var values: [String: String?] = [:]
    for n in 0..<16 { values["ui.concurrent-\(n)"] = "value-\(n)" }
    try await client.batchSetConfig(accountId: originalAccount, config: values)
    // Drain any startup events until the core is idle. This task will then be
    // suspended inside a real FFI call, unlike a pre-cancelled task.
    let poll = Task {
        while true {
            let _: EventBatch = try await client.request("get_next_event_batch", [], as: EventBatch.self)
        }
    }
    defer { poll.cancel() }
    try await waitUntil { await client.pendingCount == 1 }

    try await withThrowingTaskGroup(of: Void.self) { group in
        for n in 0..<16 {
            group.addTask {
                let value = try await client.getConfig(accountId: originalAccount, key: "ui.concurrent-\(n)")
                #expect(value == "value-\(n)")
                #expect(try await client.getSelectedAccountId() == originalAccount)
            }
        }
        try await group.waitForAll()
    }
    #expect(await client.pendingCount == 1)
    poll.cancel()
    await #expect(throws: CancellationError.self) { try await poll.value }
    #expect(await client.pendingCount == 0)
    // Wakes Rust's still-outstanding poll. Its late reply has no continuation.
    let account = try await client.addAccount()
    #expect(try await client.getSelectedAccountId() == account)
}

@Test func eventDecodingPreservesOrderAndClosure() throws {
    let json = #"""
    [
      {"contextId":2,"event":{"kind":"MsgsChanged","msgId":9,"chatId":4}},
      null,
      {"event":{"kind":"AccountsChanged"}},
      {"contextId":1,"event":{"kind":"MsgsChanged","chatId":"bad"}},
      {"contextId":2,"event":{"kind":"FutureEvent","n":"future"}},
      {"contextId":0,"event":{"kind":"EventChannelOverflow","n":32}},
      {"contextId":1,"event":{"kind":"AccountsChanged"}},
      {"contextId":1,"event":{"kind":"Warning","msg":"IMAP failed"}},
      {"contextId":1,"event":{"kind":"ImexProgress","progress":420}}
    ]
    """#
    let decoder = JSONDecoder()
    let batch = try decoder.decode(EventBatch.self, from: Data(json.utf8))
    #expect(
        batch.events.map(\.kind) == [.msgsChanged, .unknown("FutureEvent"), .overflow, .accountsChanged, .warning, .imexProgress])
    #expect(batch.events.map(\.contextId) == [2, 2, 0, 1, 1, 1])
    #expect(batch.events[5].progress == 420)
    #expect(batch.events[0].progress == nil)
    #expect(batch.events[4].message == "IMAP failed")
    #expect(batch.events[0].message == nil)
    #expect(batch.events[2].skipped == 32)
    #expect(!batch.isClosed)
    #expect(try decoder.decode(EventBatch.self, from: Data("[]".utf8)).isClosed)
    #expect(try !decoder.decode(EventBatch.self, from: Data("[null]".utf8)).isClosed)
}

@Test func callEventsCarryTheirPayload() throws {
    let json = #"""
    [
      {"contextId":1,"event":{"kind":"IncomingCall","msg_id":7,"chat_id":3,"place_call_info":"v=0 offer","has_video":true}},
      {"contextId":1,"event":{"kind":"IncomingCallAccepted","msg_id":7,"chat_id":3,"from_this_device":false}},
      {"contextId":1,"event":{"kind":"OutgoingCallAccepted","msg_id":8,"chat_id":3,"accept_call_info":"v=0 answer"}},
      {"contextId":1,"event":{"kind":"CallEnded","msg_id":8,"chat_id":3}}
    ]
    """#
    let events = try JSONDecoder().decode(EventBatch.self, from: Data(json.utf8)).events
    #expect(events.map(\.kind) == [.incomingCall, .incomingCallAccepted, .outgoingCallAccepted, .callEnded])
    #expect(events.map(\.msgId) == [7, 7, 8, 8])
    #expect(events.map(\.callInfo) == ["v=0 offer", nil, "v=0 answer", nil])
    #expect(events[0].hasVideo == true)
    #expect(events[1].fromThisDevice == false)
}

@Test func previewConversation() async throws {
    let client = MockRPCClient()
    let account = try #require(await client.getSelectedAccountId())
    let ids = try await client.getChatlistEntries(accountId: account)
    let chat = try #require(ids.first)
    let messageIds = try await client.getMessageIds(accountId: account, chatId: chat)
    let id = try #require(messageIds.first)
    let messages = try await client.getMessages(accountId: account, messageIds: messageIds)
    guard case .message(let message) = messages[id] else { Issue.record("Missing preview message"); return }
    #expect(message.text == "See you tomorrow")
    #expect(message.sender.displayName == "Laia")
}

private actor ScriptedEvents: CoreClient {
    var polls = 0

    func request<R: Decodable & Sendable>(_ method: String, _ params: [any Encodable & Sendable],
                                         as: R.Type) async throws -> R {
        #expect(method == "get_next_event_batch")
        polls += 1
        let json: String
        switch polls {
        case 1: json = "[null]"
        case 2:
            json = #"""
            [{"contextId":1,"event":{"kind":"Future"}},{"contextId":0,"event":{"kind":"EventChannelOverflow","n":3}}]
            """#
        case 3: json = "[]"
        default: throw CoreError.invalidResponse
        }
        return try JSONDecoder().decode(R.self, from: Data(json.utf8))
    }
}

@MainActor
@Test func dispatcherDeliversInOrderToEveryStore() async throws {
    let script = ScriptedEvents()
    let dispatcher = EventDispatcher(client: script)
    var first: [CoreEvent.Kind] = []
    var second: [CoreEvent.Kind] = []
    dispatcher.register { first.append($0.kind) }
    dispatcher.register { second.append($0.kind) }
    dispatcher.start()
    dispatcher.start()
    try await waitUntil { await script.polls >= 3 }
    #expect(first == [.unknown("Future"), .overflow])
    #expect(second == first)
    #expect(await script.polls == 3)
}

@Test func liveLocationRoundTrip() async throws {
    let session = try openTemporarySession()
    let client = session.client
    let account = try await client.addAccount()
    let contact = try await client.request("create_contact", [account, "ana@example.invalid", "Ana"], as: Int.self)
    let chat = try await client.request("create_chat_by_contact_id", [account, contact], as: Int.self)
    #expect(try await !client.isSendingLocations(accountId: account))
    #expect(try await !client.setLocation(latitude: 41.3874, longitude: 2.1686, accuracy: 5))

    try await client.sendLocationsToChat(accountId: account, chatId: chat, seconds: 60)
    #expect(try await client.isSendingLocationsToChat(accountId: account, chatId: chat))
    #expect(try await client.setLocation(latitude: 41.3874, longitude: 2.1686, accuracy: 5))
    let points = try await client.getLocations(accountId: account, chatId: chat, contactId: nil)
    #expect(points.map(\.contactId) == [1])
    #expect(points.first?.latitude == 41.3874 && points.first?.isIndependent == false)

    try await client.stopSendingLocations()
    #expect(try await !client.isSendingLocationsToChat(accountId: account, chatId: chat))
}

@Test func locationChangedEventDecodes() throws {
    let json = #"[{"contextId":2,"event":{"kind":"LocationChanged","contactId":5}}]"#
    let events = try JSONDecoder().decode(EventBatch.self, from: Data(json.utf8)).events
    #expect(events.map(\.kind) == [.locationChanged])
    #expect(events.first?.contextId == 2)
}

@Test func incomingWebxdcNotifyEventDecodes() throws {
    let json = """
        [
          {"contextId":3,"event":{"kind":"IncomingWebxdcNotify","chatId":10,"contactId":7,"msgId":42,"text":"Added bread","href":"#item-42"}},
          {"contextId":3,"event":{"kind":"IncomingWebxdcNotify","chatId":10,"contactId":7,"msgId":43,"text":"Updated","href":null}}
        ]
        """
    let events = try JSONDecoder().decode(EventBatch.self, from: Data(json.utf8)).events
    #expect(events.count == 2)
    #expect(events[0].kind == .incomingWebxdcNotify)
    #expect(events[0].contextId == 3)
    #expect(events[0].chatId == 10)
    #expect(events[0].msgId == 42)
    #expect(events[0].text == "Added bread")
    #expect(events[0].href == "#item-42")
    #expect(events[1].kind == .incomingWebxdcNotify)
    #expect(events[1].msgId == 43)
    #expect(events[1].text == "Updated")
    #expect(events[1].href == nil)
}

@Test func webxdcRealtimeEventsDecode() throws {
    let json = """
        [
          {"contextId":4,"event":{"kind":"WebxdcRealtimeData","msgId":99,"data":[72,105]}},
          {"contextId":4,"event":{"kind":"WebxdcRealtimeAdvertisementReceived","msgId":99}}
        ]
        """
    let events = try JSONDecoder().decode(EventBatch.self, from: Data(json.utf8)).events
    #expect(events.count == 2)
    #expect(events[0].kind == .webxdcRealtimeData)
    #expect(events[0].contextId == 4)
    #expect(events[0].msgId == 99)
    #expect(events[0].realtimeData == Data("Hi".utf8))
    #expect(events[1].kind == .webxdcRealtimeAdvertisementReceived)
    #expect(events[1].msgId == 99)
    #expect(events[1].realtimeData == nil)
}
