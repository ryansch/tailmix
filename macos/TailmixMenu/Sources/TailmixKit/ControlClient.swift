import Foundation

/// The daemon state the menu shows, read in one refresh.
public struct Snapshot: Equatable {
    public var status: Status
    public var exitNodes: ExitNodes
    /// nil when the daemon predates operator support.
    public var operators: [String]?

    public init(status: Status, exitNodes: ExitNodes, operators: [String]?) {
        self.status = status
        self.exitNodes = exitNodes
        self.operators = operators
    }
}

/// A client for tailmixd's local control API (see controlapi/client.go).
public struct ControlClient: Sendable {
    public static let defaultSocketDirectory = "/var/run/tailmix"
    public static let socketName = "tailmixd.sock"

    public var transport: UnixHTTPTransport

    public init(socketDirectory: String = ControlClient.defaultSocketDirectory, timeout: TimeInterval = 30) {
        let path = (socketDirectory as NSString).appendingPathComponent(ControlClient.socketName)
        transport = UnixHTTPTransport(socketPath: path, timeout: timeout)
    }

    public func status() throws -> Status {
        try request("GET", "/v1/status")
    }

    public func exitNodes() throws -> ExitNodes {
        try request("GET", "/v1/exit-node")
    }

    public static let operatorsPath = "/v1/operators"

    public func operators() throws -> Operators {
        try request("GET", Self.operatorsPath)
    }

    /// A shell command that, run as root, adds spec to the daemon's operators.
    /// tailmix has no CLI command for it, so this talks to the socket with
    /// curl. Both values are single-quoted for /bin/sh.
    public func addOperatorShellCommand(_ spec: String) throws -> String {
        let body = String(decoding: try Self.addOperatorBody(spec), as: UTF8.self)
        return ["/usr/bin/curl", "--silent", "--show-error", "--fail-with-body",
                "--unix-socket", transport.socketPath,
                "-X", "PATCH", "-H", "Content-Type: application/json", "--data", body,
                "http://local" + Self.operatorsPath]
            .map(Self.shellQuote).joined(separator: " ")
    }

    static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// The JSON body of a PATCH /v1/operators request that adds spec.
    public static func addOperatorBody(_ spec: String) throws -> Data {
        try JSONEncoder().encode(PatchOperatorsRequest(add: [spec]))
    }

    public func snapshot() throws -> Snapshot {
        let status = try status()
        let exitNodes = try exitNodes()
        var operators: [String]?
        do {
            operators = try self.operators().operators
        } catch let error as APIError where error.code == "unsupported" || error.code == "http_404" || error.code == "not_found" {
            operators = nil
        }
        return Snapshot(status: status, exitNodes: exitNodes, operators: operators)
    }

    @discardableResult
    public func setProfileConnected(_ name: String, _ connected: Bool) throws -> Profile {
        try request("POST", Self.profilePath(name) + (connected ? "/enable" : "/disable"))
    }

    /// Records the current default gateway(s) as one of the profile's home networks.
    @discardableResult
    public func markCurrentNetworkHome(_ name: String) throws -> Profile {
        try request("POST", Self.profilePath(name) + "/location/home-networks/current")
    }

    /// Removes the current default gateway(s) from the profile's home networks.
    @discardableResult
    public func forgetCurrentNetwork(_ name: String) throws -> Profile {
        try request("DELETE", Self.profilePath(name) + "/location/home-networks/current")
    }

    /// Forces the profile's routes "on" or "off" regardless of its location.
    @discardableResult
    public func setLocationOverride(_ name: String, routes: String) throws -> Profile {
        let body = try JSONEncoder().encode(SetLocationOverrideRequest(routes: routes))
        return try request("PUT", Self.profilePath(name) + "/location/override", body: body)
    }

    @discardableResult
    public func clearLocationOverride(_ name: String) throws -> Profile {
        try request("DELETE", Self.profilePath(name) + "/location/override")
    }

    @discardableResult
    public func setExitNode(profileName: String, nodeID: String) throws -> ExitNodes {
        let body = try JSONEncoder().encode(SetExitNodeRequest(profileName: profileName, peer: nodeID))
        return try request("PUT", "/v1/exit-node", body: body)
    }

    @discardableResult
    public func clearExitNode() throws -> ExitNodes {
        try request("DELETE", "/v1/exit-node")
    }

    /// Escapes a profile name like Go's url.PathEscape.
    static func profilePath(_ name: String) -> String {
        var allowed = CharacterSet.alphanumerics.intersection(CharacterSet(charactersIn: Unicode.Scalar(0)...Unicode.Scalar(127)))
        allowed.insert(charactersIn: "-._~")
        return "/v1/profiles/by-name/" + (name.addingPercentEncoding(withAllowedCharacters: allowed) ?? name)
    }

    private func request<T: Decodable>(_ method: String, _ path: String, body: Data? = nil) throws -> T {
        let response = try transport.send(method: method, path: path, body: body)
        guard (200..<300).contains(response.status) else {
            if let apiError = try? JSONDecoder().decode(APIError.self, from: response.body), !apiError.code.isEmpty {
                throw apiError
            }
            throw APIError(code: "http_\(response.status)", message: "tailmix daemon returned HTTP \(response.status)")
        }
        do {
            return try JSONDecoder().decode(T.self, from: response.body)
        } catch {
            throw TransportError("decode tailmix daemon response: \(error)")
        }
    }
}
