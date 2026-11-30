import CDeltaChat
import Foundation

public enum CoreError: Error, Sendable, LocalizedError {
    case openAccounts, openRPC, responseChannelClosed, invalidResponse
    case rpc(code: Int, message: String)

    public var errorDescription: String? {
        switch self {
        case .openAccounts: "Could not open the accounts directory."
        case .openRPC: "Could not open the core RPC session."
        case .responseChannelClosed: "The core response channel closed."
        case .invalidResponse: "The core returned an invalid response."
        case let .rpc(_, message): message
        }
    }
}

public protocol CoreClient: Sendable {
    func request<R: Decodable & Sendable>(_ method: String, _ params: [any Encodable & Sendable],
                                          as: R.Type) async throws -> R
}

private struct Request: Encodable {
    let id: Int
    let method: String
    let params: [any Encodable & Sendable]

    enum CodingKeys: CodingKey { case jsonrpc, id, method, params }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode("2.0", forKey: .jsonrpc)
        try fields.encode(id, forKey: .id)
        try fields.encode(method, forKey: .method)
        var arguments = fields.nestedUnkeyedContainer(forKey: .params)
        for param in params { try arguments.encode(param) }
    }
}

private struct ResponseID: Decodable { let id: Int }
private struct Response<R: Decodable>: Decodable {
    let result: R

    enum Keys: CodingKey { case result, error }
    struct Failure: Decodable {
        let code: Int
        let message: String
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: Keys.self)
        if let failure = try fields.decodeIfPresent(Failure.self, forKey: .error) {
            throw CoreError.rpc(code: failure.code, message: failure.message)
        }
        result = try fields.decode(R.self, forKey: .result)
    }
}

public actor RPCClient: CoreClient {
    private let handle: ProcessHandle
    private var nextID = 0
    private var pending: [Int: CheckedContinuation<Data, any Error>] = [:]
    private var failure: CoreError?
    var pendingCount: Int { pending.count }

    init(handle: ProcessHandle) {
        self.handle = handle
        let (responses, channel) = AsyncStream<Data>.makeStream()
        Thread.detachNewThread {
            Thread.current.name = "Chatmail RPC reader"
            while let pointer = dc_jsonrpc_next_response(handle.pointer) {
                let data = Data(bytes: pointer, count: strlen(pointer))
                dc_str_unref(pointer)
                if case .terminated = channel.yield(data) { break }
            }
            channel.finish()
        }
        Task { await route(responses) }
    }

    private func route(_ responses: AsyncStream<Data>) async {
        for await data in responses {
            guard let id = try? JSONDecoder().decode(ResponseID.self, from: data).id else {
                fail(.invalidResponse)
                return
            }
            pending.removeValue(forKey: id)?.resume(returning: data)
        }
        fail(.responseChannelClosed)
    }

    public func request<R: Decodable & Sendable>(_ method: String, _ params: [any Encodable & Sendable],
                                                 as: R.Type) async throws -> R {
        try Task.checkCancellation()
        if let failure { throw failure }
        nextID += 1
        let id = nextID
        let bytes = try JSONEncoder().encode(Request(id: id, method: method, params: params))
        let json = String(decoding: bytes, as: UTF8.self)
        let response = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, any Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                } else if let failure {
                    continuation.resume(throwing: failure)
                } else {
                    pending[id] = continuation
                    dc_jsonrpc_request(handle.pointer, json)
                }
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
        try Task.checkCancellation()
        return try JSONDecoder().decode(Response<R>.self, from: response).result
    }

    private func cancel(_ id: Int) {
        pending.removeValue(forKey: id)?.resume(throwing: CancellationError())
    }

    private func fail(_ error: CoreError) {
        failure = error
        let calls = pending.values
        pending.removeAll()
        for call in calls { call.resume(throwing: error) }
    }
}
