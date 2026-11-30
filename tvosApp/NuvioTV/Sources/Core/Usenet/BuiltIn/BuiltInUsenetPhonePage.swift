import Darwin
import Foundation
import Network
import Security
import UIKit

// Fork addition (Chav1a/NuvioTVOS): serves official NuvioTV's phone page for indexers and sorting
// (BuiltInUsenetPhonePageHTML) and its API (BuiltInUsenetPhoneAPI) on the home network while the
// Built-in Usenet sheet is open, as official UsenetSourcesConfigServer.kt does. The page holds no
// data; every API request needs the key from the QR code's link. It never sends API keys back.

final class BuiltInUsenetPhonePage: @unchecked Sendable {
    enum State: Equatable, Sendable { case stopped, starting, ready(URL), failed }

    static let preferredPort: UInt16 = 47813
    private static let bodyLimit = 64 * 1024
    private static let lifetime: TimeInterval = 30 * 60

    private let queue = DispatchQueue(label: "nuvio.fork.builtin-usenet-page")
    private var listener: NWListener?
    private var key = ""
    /// The profile the page was started for, bound for its whole session.
    private var backend: BuiltInUsenetPhoneBackend?
    private var expiry: DispatchWorkItem?
    private var changed: (@Sendable (State) -> Void)?
    /// Requests with a wrong key; past [maxBadRequests] the page stops (no guessing the key).
    private var badRequests = 0
    private static let maxBadRequests = 20
    /// Fork (FlowNet): the account context the page was started in (`FlowNetAccountContext`). Once
    /// the profile or the account changes, the page stops: the same profile id may now belong to
    /// another profile or account.
    private var contextGeneration: UInt64 = 0
    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        // Leaving the app, or another account or profile, ends the session at once.
        for name in [UIApplication.didEnterBackgroundNotification, FlowNetAccountContext.changedNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                self?.stop()
            })
        }
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// A new key each start: 16 characters from the system's secure generator (about 79 bits),
    /// from an alphabet that can't be mistaken when typed. Never stored.
    static func makeKey() -> String? {
        let alphabet = Array("abcdefghjkmnpqrstuvwxyz23456789")
        var bytes = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return nil }
        // 248 is the largest multiple of 31 below 256: rejecting bytes above it keeps every symbol equally likely.
        var key = ""
        var pool = bytes
        while key.count < 16 {
            if pool.isEmpty {
                pool = [UInt8](repeating: 0, count: 16)
                guard SecRandomCopyBytes(kSecRandomDefault, pool.count, &pool) == errSecSuccess else { return nil }
            }
            let byte = pool.removeLast()
            if byte < 248 { key.append(alphabet[Int(byte) % alphabet.count]) }
        }
        return key
    }

    /// [profileScope] is captured by the caller when the configuration screen opens the page.
    func start(profileScope: String, changed: @escaping @Sendable (State) -> Void) {
        queue.async {
            self.stopOnQueue()
            self.changed = changed
            self.badRequests = 0
            guard let key = Self.makeKey() else { return changed(.failed) }
            self.key = key
            self.backend = .live(profileScope: profileScope)
            self.contextGeneration = FlowNetAccountContext.generation
            changed(.starting)
            guard let host = Self.localIPv4Address() else { return changed(.failed) }
            let parameters = NWParameters.tcp
            parameters.allowLocalEndpointReuse = true
            let listener = (try? NWListener(using: parameters, on: NWEndpoint.Port(rawValue: Self.preferredPort)!))
                ?? (try? NWListener(using: parameters))
            guard let listener else { return changed(.failed) }
            listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    let port = listener.port?.rawValue ?? Self.preferredPort
                    if let url = URL(string: "http://\(host):\(port)/?t=\(self.key)") { changed(.ready(url)) }
                case .failed, .cancelled:
                    changed(.failed)
                default: break
                }
            }
            self.listener = listener
            listener.start(queue: self.queue)
            let expiry = DispatchWorkItem { [weak self] in self?.stopOnQueue(); changed(.stopped) }
            self.expiry = expiry
            self.queue.asyncAfter(deadline: .now() + Self.lifetime, execute: expiry)
        }
    }

    func stop() {
        queue.async {
            let changed = self.changed
            self.stopOnQueue()
            changed?(.stopped)
        }
    }

    private func stopOnQueue() {
        key = ""
        backend = nil
        expiry?.cancel()
        expiry = nil
        listener?.newConnectionHandler = nil
        listener?.stateUpdateHandler = nil
        listener?.cancel()
        listener = nil
        changed = nil
    }

    // MARK: HTTP

    private func accept(_ connection: NWConnection) {
        // Fork (FlowNet): only the home network. Another address never gets a reply.
        guard case let .hostPort(host, _) = connection.endpoint, Self.isLocalNetworkPeer(host) else {
            return connection.cancel()
        }
        connection.start(queue: queue)
        receive(connection, buffer: Data())
        queue.asyncAfter(deadline: .now() + 20) { connection.cancel() }
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, complete, error in
            guard let self else { return connection.cancel() }
            var buffer = buffer
            if let data { buffer.append(data) }
            guard buffer.count <= Self.bodyLimit + 16_384 else {
                return self.send(connection, 413, "text/plain", Data("Too large".utf8))
            }
            if let request = Self.parse(buffer) {
                Task {
                    let (status, type, body) = await self.respond(request)
                    self.queue.async { self.send(connection, status, type, body) }
                }
            } else if complete || error != nil {
                connection.cancel()
            } else {
                self.receive(connection, buffer: buffer)
            }
        }
    }

    struct Request {
        let method: String
        /// Without the query.
        let path: String
        /// Lowercased names.
        let headers: [String: String]
        let body: Data
    }

    static func parse(_ data: Data) -> Request? {
        guard let end = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let head = String(decoding: data[..<end.lowerBound], as: UTF8.self)
        let lines = head.components(separatedBy: "\r\n")
        let parts = (lines.first ?? "").split(separator: " ")
        guard parts.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1)
            guard pair.count == 2 else { continue }
            headers[pair[0].trimmingCharacters(in: .whitespaces).lowercased()] = pair[1].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "") ?? 0
        let path = String(parts[1].split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first ?? "")
        guard length <= bodyLimit else { return Request(method: "TOO_LARGE", path: path, headers: headers, body: Data()) }
        let body = data[end.upperBound...]
        guard body.count >= length else { return nil }
        return Request(method: String(parts[0]), path: path, headers: headers, body: Data(body.prefix(length)))
    }

    private func send(_ connection: NWConnection, _ status: Int, _ type: String, _ body: Data) {
        let reasons = [200: "OK", 400: "Bad Request", 403: "Forbidden", 404: "Not Found", 409: "Conflict", 413: "Payload Too Large"]
        var head = "HTTP/1.1 \(status) \(reasons[status] ?? "Error")\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\n"
        head += "Cache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in connection.cancel() })
    }

    /// Whether [given] is the running page's key, compared in constant time. Wrong keys are counted,
    /// and the page stops after too many.
    private func authorized(_ given: String?) -> BuiltInUsenetPhoneBackend? {
        queue.sync {
            guard !key.isEmpty, let backend else { return nil }
            guard contextGeneration == FlowNetAccountContext.generation else {
                let changed = self.changed
                stopOnQueue()
                changed?(.stopped)
                return nil
            }
            if let given, Self.constantTimeEqual(given, key) { return backend }
            badRequests += 1
            if badRequests > Self.maxBadRequests {
                let changed = self.changed
                stopOnQueue()
                changed?(.stopped)
            }
            return nil
        }
    }

    /// Fork (FlowNet): whether a peer is on the home network: a private IPv4 address (10/8,
    /// 172.16/12, 192.168/16), link-local (169.254/16, fe80::/10), shared address space (100.64/10),
    /// an IPv6 unique local address (fc00::/7), or loopback. Anything else is refused.
    static func isLocalNetworkPeer(_ host: NWEndpoint.Host) -> Bool {
        switch host {
        case .ipv4(let address):
            return isLocalIPv4(Array(address.rawValue))
        case .ipv6(let address):
            if let mapped = address.asIPv4 { return isLocalIPv4(Array(mapped.rawValue)) }
            let bytes = Array(address.rawValue)
            guard bytes.count == 16 else { return false }
            if address.isLoopback { return true }
            if bytes[0] == 0xFE && (bytes[1] & 0xC0) == 0x80 { return true }  // fe80::/10
            return (bytes[0] & 0xFE) == 0xFC                                   // fc00::/7
        default:
            return false
        }
    }

    private static func isLocalIPv4(_ bytes: [UInt8]) -> Bool {
        guard bytes.count == 4 else { return false }
        switch (bytes[0], bytes[1]) {
        case (10, _), (127, _), (192, 168), (169, 254): return true
        case (172, 16...31): return true
        case (100, 64...127): return true
        default: return false
        }
    }

    static func constantTimeEqual(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        guard x.count == y.count else { return false }
        var difference: UInt8 = 0
        for index in x.indices { difference |= x[index] ^ y[index] }
        return difference == 0
    }

    /// The page (it holds no data, as on Android: it reads the key from the QR code's link) and the
    /// API, which needs the key in every request's `x-setup-token` header.
    private func respond(_ request: Request) async -> (Int, String, Data) {
        guard request.method != "TOO_LARGE" else { return (413, "text/plain", Data("Too large".utf8)) }
        if request.method == "GET" && request.path == "/" {
            return (200, "text/html; charset=utf-8", Data(BuiltInUsenetPhonePageHTML.page.utf8))
        }
        guard request.path.hasPrefix("/api/") else { return (404, "text/plain", Data("Not found".utf8)) }
        guard let backend = authorized(request.headers["x-setup-token"]) else {
            let reply = BuiltInUsenetPhoneAPI.failure(403, BuiltInUsenetPhoneAPI.linkExpired)
            return (reply.status, "application/json; charset=utf-8", reply.body)
        }
        let reply = await BuiltInUsenetPhoneAPI.handle(method: request.method, path: request.path, body: request.body, backend: backend)
        return (reply.status, reply.status == 404 ? "text/plain" : "application/json; charset=utf-8", reply.body)
    }

    private static func localIPv4Address() -> String? {
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0 else { return nil }
        defer { freeifaddrs(interfaces) }
        var next = interfaces
        while let item = next {
            defer { next = item.pointee.ifa_next }
            let info = item.pointee
            guard let address = info.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  info.ifa_flags & UInt32(IFF_UP) != 0, info.ifa_flags & UInt32(IFF_LOOPBACK) == 0,
                  String(cString: info.ifa_name).hasPrefix("en") else { continue }
            let result: String? = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { pointer in
                var ip = pointer.pointee.sin_addr
                var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                guard inet_ntop(AF_INET, &ip, &buffer, socklen_t(buffer.count)) != nil else { return nil }
                return String(cString: buffer)
            }
            if let result { return result }
        }
        return nil
    }
}
